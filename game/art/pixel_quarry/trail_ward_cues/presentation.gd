extends RefCounted
## Isolated art. No Arena, no timers, no preview, no safe-space/target predictor.
const ATLAS := preload("res://art/pixel_quarry/trail_ward_cues/traps-and-wards.png")
const CELL := Vector2i(32,24)
const PITCH := Vector2i(34,26)
const PIVOT := Vector2(16,15)
const SCALE := 2.0
const FACES := [Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,0),Vector2i(1,1),
	Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1)]
const STAGES := ["placed","armed","used","expired"]
const ROLE := {"false_trail":"trapper","ward_post":"counter"}
const FIELD := {"false_trail":"marker","ward_post":"ward"}
static var _pixels: Dictionary = {}

static func _state(kind: String, result: Dictionary) -> Dictionary:
	if not ROLE.has(kind) or result.get("ok")!=true or not result.get("state") is Dictionary:
		return {}
	var s: Dictionary = result.state
	if not s.get("boss") is Dictionary or not s.get(FIELD[kind]) is Dictionary:
		return {}
	var b: Dictionary = s.boss
	if b.get("encounter")!="quarry_boss" or b.get("archetype")!=ROLE[kind] or b.get("outcome")!="running" or not b.get("tick") is int:
		return {}
	return s

static func _mark(kind: String, item: Dictionary, stage: String, tick: int) -> Dictionary:
	var at: Variant = item.get("center") if kind=="ward_post" else item.get("at")
	var face: Variant = item.get("facing",Vector2i.ZERO)
	if not at is Vector2i or (kind=="ward_post" and not FACES.has(face)):
		return {}
	return {"kind":kind,"at":at,"face":face,"stage":stage,"tick":tick}

static func describe(kind: String, accepted: Dictionary, prior: Dictionary={}) -> Dictionary:
	var s := _state(kind,accepted)
	if s.is_empty():
		return {}
	var tick: int = s.boss.tick
	var item: Dictionary = s[FIELD[kind]]
	if not item.is_empty():
		if not item.get("arms") is int or not item.get("expires") is int or tick>=item.expires:
			return {}
		return _mark(kind,item,"armed" if tick>=item.arms else "placed",tick)
	var old := _state(kind,prior)
	if old.is_empty() or old.boss.tick+1!=tick:
		return {}
	item=old[FIELD[kind]]
	if item.is_empty() or not accepted.get("effects") is Array:
		return {}
	var effects: Array = accepted.effects
	var expiry := "ward_expired" if kind=="ward_post" else "trail_expired"
	if effects.has(expiry) and item.get("expires")==tick:
		return _mark(kind,item,"expired",tick)
	var effect := "ward_block" if kind=="ward_post" else "trail_redirected"
	if not effects.has(effect) or not accepted.get("events") is Array:
		return {}
	for e: Dictionary in accepted.events:
		if e.get("tick")!=tick:
			continue
		if kind=="ward_post" and e.get("kind")=="ward_block" and e.get("skill_id")=="ward_post":
			return _mark(kind,item,"used",tick)
		if kind=="false_trail" and e.get("kind")=="warning" and e.get("zone") is Dictionary:
			var at: Vector2i = item.get("at",Vector2i.ZERO)
			if e.zone.get("x")==at.x and e.zone.get("y")==at.y:
				return _mark(kind,item,"used",tick)
	return {}

static func source(col: int,row: int) -> Rect2i:
	return Rect2i(Vector2i(col,row)*PITCH+Vector2i.ONE,CELL)

static func _op(col: int,row: int,at: Vector2,color := Color.WHITE) -> Dictionary:
	return {"type":"sprite","src":source(col,row),"rect":Rect2(at-PIVOT*SCALE,Vector2(CELL)*SCALE),
		"pivot":at,"color":color}

## at is the already projected descriptor.at. protected is the original enemy rim, hatches and lunge arrow.
## No cyan circle, shape dimensions, path, pulse or collision meaning comes from this art.
static func commands(kind: String, accepted: Dictionary, prior: Dictionary, at: Vector2, reduced: bool,
		progress: float=0.0, protected: Array=[]) -> Array:
	var mark := describe(kind,accepted,prior)
	if mark.is_empty() or not at.is_finite() or not is_finite(progress):
		return []
	var transient: bool = mark.stage in ["used","expired"]
	if transient and progress>=1.0:
		return []
	var col := STAGES.find(mark.stage)
	var row := FACES.find(mark.face)+1 if kind=="ward_post" else 0
	var ops: Array = [_op(col,row,at)]
	if transient and not reduced and progress<0.58:
		ops.append(_op(int(kind=="ward_post"),9,at,Color(1,1,1,0.76-0.45*clampf(progress,0.0,0.58))))
	return _protect(ops,protected)

static func _solid(src: Rect2i) -> PackedVector2Array:
	if _pixels.has(src):
		return _pixels[src]
	var raster := ATLAS.get_image()
	var points := PackedVector2Array()
	for y in CELL.y:
		for x in CELL.x:
			if raster.get_pixelv(src.position+Vector2i(x,y)).a>0.5:
				points.append(Vector2(x,y))
	_pixels[src]=points
	return points

static func _protect(ops: Array, strokes: Array) -> Array:
	if strokes.is_empty():
		return ops
	var segments := []
	for line: Dictionary in strokes:
		if line.get("type")!="line":
			continue
		var points: PackedVector2Array = line.points
		var pad: float = line.width*0.76+2.2
		for i in range(points.size()-1):
			var a := points[i]
			var b := points[i+1]
			segments.append([a,b,Rect2(a.min(b),(b-a).abs()).grow(pad),pad*pad])
	for op: Dictionary in ops:
		var omit := PackedVector2Array()
		var bounds: Rect2 = op.rect
		var possible: Array = []
		for segment in segments:
			if bounds.intersects(segment[2]):
				possible.append(segment)
		if possible.is_empty():
			continue
		for uv: Vector2 in _solid(op.src):
			var mid := bounds.position+(uv+Vector2(0.5,0.5))*SCALE
			for segment in possible:
				if segment[2].has_point(mid) and mid.distance_squared_to(Geometry2D.get_closest_point_to_segment(mid,segment[0],segment[1]))<=segment[3]:
					omit.append(uv)
					break
		if not omit.is_empty():
			op["omit"]=omit
	return ops

## Future optional CanvasItem::_draw() consumer; the prototype registers no scene.
static func paint(target: CanvasItem, ops: Array) -> void:
	for op: Dictionary in ops:
		var src: Rect2i = op.src
		if not op.has("omit"):
			target.draw_texture_rect_region(ATLAS,op.rect,Rect2(src),op.color)
			continue
		var blocked := {}
		for p: Vector2 in op.omit:
			blocked[Vector2i(p)]=true
		for y in CELL.y:
			var start := 0
			for x in range(CELL.x+1):
				if x==CELL.x or blocked.has(Vector2i(x,y)):
					if x>start:
						var at := Vector2(start,y)
						var span := Vector2(x-start,1)
						target.draw_texture_rect_region(ATLAS,Rect2(op.rect.position+at*SCALE,span*SCALE),
							Rect2(Vector2(src.position)+at,span),op.color)
					start=x+1
