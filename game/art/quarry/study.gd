extends RefCounted
## Visual study, not a game scene. Its placements are in projector coordinates only.
const F := preload("res://art/quarry/footprint.gd")
const ROOT := "res://art/quarry/"
const NAMES := ["slab_0","slab_1","slab_2","ward","trapper","ram","moth","cairn","hollow"]

static func sprite(key: String, origin: Vector2, size: Vector2) -> Dictionary:
	return {"type":"sprite","key":key,"rect":Rect2(origin,size)}

static func actor(key: String, base: Vector2, scale_px: float) -> Dictionary:
	return sprite(key,base-Vector2(50,99)*scale_px,Vector2(100,112)*scale_px)

static func poly(pts: Array, color: String) -> Dictionary:
	return {"type":"fill","points":PackedVector2Array(pts),"color":Color(color)}

static func batch(ops: Array, origin: Vector2, pts: PackedVector2Array, phase: int) -> void:
	for op: Dictionary in F.commands(pts,phase):
		var projected: PackedVector2Array = op.points.duplicate()
		for i in projected.size():
			projected[i] += origin
		op.points = projected
		ops.append(op)

static func scene(size_px: Vector2) -> Array:
	var ops: Array = []
	var c := Vector2(size_px.x * 0.5, size_px.y * 0.5 - 125)
	ops.append(sprite("hollow",Vector2.ZERO,size_px))
	# A ledge hanging over dark rock. The fissure follows the grain, never a gameplay boundary.
	ops.append(poly([c+Vector2(-300,120),c+Vector2(0,263),c+Vector2(300,120),c+Vector2(294,149),c+Vector2(221,196),c+Vector2(197,196),c+Vector2(154,225),c+Vector2(124,231),c+Vector2(14,290),c+Vector2(-9,294),c+Vector2(-69,262),c+Vector2(-110,248),c+Vector2(-139,226),c+Vector2(-162,224),c+Vector2(-219,191),c+Vector2(-232,179),c+Vector2(-292,151)],"#21323a"))
	for x in 5:
		for y in 5:
			var base := c + F.project(Vector2(x,y)*60.0)
			ops.append(sprite("slab_%d" % ((x*4+y*7+x*y)%3),base-Vector2(60,30),Vector2(120,72)))
	var back := c + Vector2(26,38)
	ops.append(sprite("cairn",back-Vector2(41,76)*0.82,Vector2(96,92)*0.82))
	# Four separate contact points, painter-sorted. Keep cold hero rims and warm edges apart.
	var strike := c+Vector2(78,98)
	batch(ops,strike,F.sweep(64,2.1,1.35),F.Phase.WINDUP)
	batch(ops,c+Vector2(-137,140),F.disk(29),F.Phase.ACTIVE)
	batch(ops,c+Vector2(-18,171),F.lane(44,23,0.07),F.Phase.MEASURE)
	ops.append(actor("ram",strike+Vector2(6,0),0.84))
	ops.append(actor("moth",c+Vector2(-150,131),0.76))
	ops.append(actor("ward",c+Vector2(-58,165),0.85))
	ops.append(actor("trapper",c+Vector2(71,195),0.85))
	var front := c+Vector2(-224,143)
	ops.append(sprite("cairn",front-Vector2(46,76)*0.62,Vector2(96,92)*0.62))
	return ops
