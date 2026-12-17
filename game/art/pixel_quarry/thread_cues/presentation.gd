extends RefCounted
## Pure presentation study. No skill state, input, cooldown, rule constants or live consumers.
const BASE := "res://art/pixel_quarry/thread_cues/"
const GLYPHS := {
	"planted": preload("res://art/pixel_quarry/thread_cues/planted.png"),
	"ready": preload("res://art/pixel_quarry/thread_cues/ready.png"),
	"arrival": preload("res://art/pixel_quarry/thread_cues/arrival.png"),
	"expired": preload("res://art/pixel_quarry/thread_cues/expired.png"),
	"fray": preload("res://art/pixel_quarry/thread_cues/fray.png"),
	"stitch": preload("res://art/pixel_quarry/thread_cues/stitch.png"),
}
const PIVOT := Vector2(11,12)
const ZOOM := 2.0
const TRAIL_SPAN := 124.0
const TRAIL_CAP := 6
static var _opaque := {}

static func _sprite(key: String, screen: Vector2, pivot: Vector2, col := Color.WHITE) -> Dictionary:
	var tex: Texture2D = GLYPHS[key]
	return {"type":"sprite", "key":key, "pivot":screen,
		"rect":Rect2(screen-pivot*ZOOM,tex.get_size()*ZOOM), "color":col}

## Supply the already projected authoritative landing position, plus the actual departure
## of a confirmed return. Composite below all enemy telegraphs and below actor sprites.
## progress is normalized cosmetic time only. The caller owns event presence/lifetime.
static func commands(stage: String, landing: Vector2, departure: Vector2, reduced: bool,
		progress: float = 0.0, protected_strokes: Array = []) -> Array:
	return _trim_under_strokes(_unclipped(stage,landing,departure,reduced,progress),protected_strokes)

static func _unclipped(stage: String, landing: Vector2, departure: Vector2, reduced: bool,
		progress: float) -> Array:
	if not landing.is_finite() or not departure.is_finite() or not is_finite(progress):
		return []
	match stage:
		"planted", "ready":
			return [_sprite(stage,landing,PIVOT)]
		"expired":
			if progress >= 1.0:
				return []
			return [_sprite("expired" if reduced or progress < 0.55 else "fray",landing,PIVOT)]
		"recalled":
			if progress >= 1.0:
				return []
			var out: Array = []
			var delta := departure-landing
			# Sparse backward stitches are only an echo, never an area, arrow, trajectory guide,
			# destination prediction, or another warning. Not even the stitches in reduced FX.
			var span := minf(delta.length(),TRAIL_SPAN)
			if not reduced and span >= 28.0:
				var away := delta.normalized()
				var count := mini(TRAIL_CAP,floori(span/19.0))
				var opacity := lerpf(0.94,0.40,clampf(progress,0.0,1.0))
				for i in range(1,count+1):
					var base := landing+away*(i*span/float(count+1))
					out.append(_sprite("stitch",base,Vector2(4,4),Color(0.92,1.0,0.98,opacity*(1.0-i*0.043))))
			out.append(_sprite("arrival",landing,PIVOT))
			return out
	return []

## Screen-space source-texel exclusion. Even a translucent enemy hatch retains every
## pixel because no cue is painted beneath its stroke. Pad for whole texels and joints.
static func _trim_under_strokes(ops: Array, strokes: Array) -> Array:
	if ops.is_empty() or strokes.is_empty():
		return ops
	var segments: Array = []
	for stroke: Dictionary in strokes:
		if stroke.get("type")!="line":
			continue
		var points: PackedVector2Array = stroke.points
		var radius: float = stroke.width*0.76 + 2.2
		# The conservative padding accounts for pixel coverage, corners and the full 2×2 texel.
		for i in range(points.size()-1):
			var a := points[i]
			var b := points[i+1]
			segments.append({"a":a,"b":b,"box":Rect2(a.min(b), (b-a).abs()).grow(radius),
				"distance_sq":radius*radius})
	if segments.is_empty():
		return ops
	var result: Array = []
	for original: Dictionary in ops:
		var op := original.duplicate()
		var rect: Rect2 = op.rect
		var nearby: Array = []
		for line: Dictionary in segments:
			if rect.intersects(line.box):
				nearby.append(line)
		var omitted := PackedVector2Array()
		if not nearby.is_empty():
			for texel: Vector2 in _opaque_texels(op.key):
				var mid := rect.position+(texel+Vector2(0.5,0.5))*ZOOM
				for line: Dictionary in nearby:
					if not line.box.has_point(mid):
						continue
					var near := Geometry2D.get_closest_point_to_segment(mid,line.a,line.b)
					if mid.distance_squared_to(near) <= line.distance_sq:
						omitted.append(texel)
						break
		if not omitted.is_empty():
			op["omit"] = omitted
		result.append(op)
	return result

static func _opaque_texels(key: String) -> PackedVector2Array:
	if _opaque.has(key):
		return _opaque[key]
	var im: Image = GLYPHS[key].get_image()
	var coords := PackedVector2Array()
	for y in range(im.get_height()):
		for x in range(im.get_width()):
			if im.get_pixel(x,y).a>0.5:
				coords.append(Vector2(x,y))
	_opaque[key] = coords
	return coords

## CanvasItem helper for an eventual _draw() consumer. No prototype scene is registered.
static func draw_cues(target: CanvasItem, ops: Array) -> void:
	for op: Dictionary in ops:
		var tex: Texture2D = GLYPHS[op.key]
		if not op.has("omit"):
			target.draw_texture_rect(tex,op.rect,false,op.color)
			continue
		var excluded := {}
		for p: Vector2 in op.omit:
			excluded[Vector2i(p)] = true
		# Submit source runs, not a new texture or a recolored telegraph.
		for y in tex.get_height():
			var run := 0
			for x in range(tex.get_width()+1):
				if x==tex.get_width() or excluded.has(Vector2i(x,y)):
					if x>run:
						var from_src := Vector2(run,y)
						var dims := Vector2(x-run,1)
						target.draw_texture_rect_region(tex,Rect2(op.rect.position+from_src*ZOOM,dims*ZOOM),
							Rect2(from_src,dims),op.color)
					run = x+1
