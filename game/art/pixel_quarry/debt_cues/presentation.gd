extends RefCounted
## Isolated badge design. Calls no reducer and trusts only the caller's accepted frame result.
const ROOT := "res://art/pixel_quarry/debt_cues/"
const TEXTURES := {
	"earned": preload("res://art/pixel_quarry/debt_cues/earned.png"),
	"banked": preload("res://art/pixel_quarry/debt_cues/banked.png"),
	"spent": preload("res://art/pixel_quarry/debt_cues/spent.png"),
	"expired": preload("res://art/pixel_quarry/debt_cues/expired.png"),
	"chips": preload("res://art/pixel_quarry/debt_cues/chips.png"),
}
const PIVOT := Vector2(12,17)
const SCALE := 2.0
static var _pixels := {}

static func _committed(result: Dictionary) -> Dictionary:
	if result.get("ok") != true or not result.get("state") is Dictionary:
		return {}
	var s: Dictionary = result.state
	if not s.get("boss") is Dictionary:
		return {}
	var boss: Dictionary = s.boss
	if boss.get("outcome")!="running" or boss.get("archetype")!="counter" or boss.get("encounter")!="quarry_boss":
		return {}
	for item in [boss.get("tick"),boss.get("riposte_until"),s.get("bank_until"),s.get("earned_until")]:
		if not item is int:
			return {}
	return s

static func stage(result: Dictionary, progress: float = 0.0) -> String:
	var state := _committed(result)
	if state.is_empty() or not is_finite(progress):
		return ""
	var boss: Dictionary = state.boss
	# This is the accepted tick, not the preview/forecast for tick+1.
	if state.bank_until > boss.tick:
		return "banked"
	if state.earned_until > boss.tick and boss.riposte_until > boss.tick:
		return "earned"
	if progress >= 1.0:
		return ""
	var effects: Array = result.get("effects",[])
	if effects.has("debt_spent"):
		return "spent"
	if effects.has("debt_expired"):
		return "expired"
	return ""

static func _sprite(key: String, shield_px: Vector2, color := Color.WHITE) -> Dictionary:
	return {"type":"sprite","key":key,"rect":Rect2(shield_px-PIVOT*SCALE,Vector2(24,24)*SCALE),
		"pivot":shield_px,"color":color}

# The anchor is the caller's screen-space shield attachment, never a radius around the actor.
# Draw below the authored warm boundary/stripes; the optional mask guarantees no cue under them.
static func commands(result: Dictionary, shield_px: Vector2, reduced: bool,
		progress: float = 0.0, protected_strokes: Array = []) -> Array:
	if not shield_px.is_finite():
		return []
	var key := stage(result,progress)
	if key.is_empty():
		return []
	var ops: Array = [_sprite(key,shield_px)]
	if not reduced and progress < 0.50:
		var confirmed_edge := key in ["spent","expired"]
		if key=="earned":
			var tick: int = result.state.boss.tick
			for e: Dictionary in result.get("events",[]):
				if e.get("kind")=="parry" and e.get("skill_id")=="guard" and e.get("tick")==tick:
					confirmed_edge=true
		if confirmed_edge:
			ops.append(_sprite("chips",shield_px,Color(1,1,1,0.75-0.5*clampf(progress,0.0,0.50))))
	return _protect(ops,protected_strokes)

static func _texels(key: String) -> PackedVector2Array:
	if _pixels.has(key):
		return _pixels[key]
	var im: Image = TEXTURES[key].get_image()
	var points := PackedVector2Array()
	for y in 24:
		for x in 24:
			if im.get_pixel(x,y).a>0.5:
				points.append(Vector2(x,y))
	_pixels[key]=points
	return points

static func _protect(ops: Array, lines: Array) -> Array:
	if lines.is_empty():
		return ops
	var segments: Array = []
	for line: Dictionary in lines:
		if line.get("type")!="line":
			continue
		var points: PackedVector2Array = line.points
		var radius: float = line.width*0.76+2.2 # 2×2 art texel, joints, and raster clearance.
		for i in range(points.size()-1):
			var a := points[i]
			var b := points[i+1]
			segments.append([a,b,Rect2(a.min(b),(b-a).abs()).grow(radius),radius*radius])
	for op: Dictionary in ops:
		var omitted := PackedVector2Array()
		var rect: Rect2 = op.rect
		var near: Array = []
		for line: Array in segments:
			if rect.intersects(line[2]):
				near.append(line)
		if near.is_empty():
			continue
		for uv in _texels(op.key):
			var p := rect.position+(uv+Vector2(0.5,0.5))*SCALE
			for line: Array in near:
				if line[2].has_point(p) and p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,line[0],line[1])) <= line[3]:
					omitted.append(uv)
					break
		if not omitted.is_empty():
			op["omit"]=omitted
	return ops

## Optional renderer for a later CanvasItem::_draw(). No scene or live hook here.
static func draw_badges(target: CanvasItem, ops: Array) -> void:
	for op: Dictionary in ops:
		var tex: Texture2D = TEXTURES[op.key]
		if not op.has("omit"):
			target.draw_texture_rect(tex,op.rect,false,op.color)
			continue
		var excluded := {}
		for q: Vector2 in op.omit:
			excluded[Vector2i(q)]=true
		for y in 24:
			var start := 0
			for x in 25:
				if x==24 or excluded.has(Vector2i(x,y)):
					if x>start:
						var at := Vector2(start,y)
						var dimensions := Vector2(x-start,1)
						target.draw_texture_rect_region(tex,Rect2(op.rect.position+at*SCALE,dimensions*SCALE),
							Rect2(at,dimensions),op.color)
					start=x+1
