extends RefCounted
## Pure presentation. Hand over the reducer's area, not a cosmetic hit radius.
enum Phase { WINDUP, ACTIVE, MEASURE }

const INK := Color("#172125")
const EDGE := Color("#f0c099")
const BONE := Color("#e6ebe2")
const MEASURE := Color("#b2cfce")

static func project(p: Vector2) -> Vector2:
	return Vector2(p.x - p.y, (p.x + p.y) * 0.5)

static func disk(radius: float, n: int = 64) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if radius <= 0 or n < 8:
		return pts
	for i in n:
		pts.append(project(Vector2.RIGHT.rotated(TAU * i / n) * radius))
	return pts

static func sweep(radius: float, heading: float, angle: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if radius <= 0 or angle <= 0 or angle > PI:
		return pts
	pts.append(Vector2.ZERO)
	for i in 33:
		pts.append(project(Vector2.RIGHT.rotated(heading - angle/2.0 + angle*i/32.0) * radius))
	return pts

static func lane(length_world: float, width_world: float, heading: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if minf(length_world, width_world) <= 0:
		return pts
	for point: Vector2 in [Vector2(0,-width_world/2), Vector2(length_world,-width_world/2), Vector2(length_world,width_world/2), Vector2(0,width_world/2)]:
		pts.append(project(point.rotated(heading)))
	return pts

static func line_cmd(pts: PackedVector2Array, color: Color, width: float) -> Dictionary:
	return {"type":"line", "points":pts, "color":color, "width":width}

static func _perimeter_point(loop: PackedVector2Array, dist: float) -> Vector2:
	for i in loop.size()-1:
		var len_px := loop[i].distance_to(loop[i+1])
		if dist <= len_px and len_px > 0.0:
			return loop[i].lerp(loop[i+1], dist / len_px)
		dist -= len_px
	return loop[-1]

static func commands(poly: PackedVector2Array, phase: int) -> Array:
	if poly.size() < 3 or phase not in [Phase.WINDUP, Phase.ACTIVE, Phase.MEASURE]:
		return []
	var loop := poly.duplicate()
	loop.append(loop[0])
	var length_px := 0.0
	for i in poly.size():
		length_px += loop[i].distance_to(loop[i+1])
	if length_px < 1:
		return []
	var outline := MEASURE if phase == Phase.MEASURE else EDGE
	var ops: Array = []
	if phase != Phase.MEASURE:
		var fill := Color("#b365463e") if phase == Phase.WINDUP else Color("#bc744b63")
		ops.append({"type":"fill","points":poly,"color":fill})
	ops.append(line_cmd(loop, INK, 5.0))
	ops.append(line_cmd(loop, outline, 2.0 if phase != Phase.ACTIVE else 3.2))
	if phase == Phase.MEASURE:
		# Four calibration brackets, not a damage stripe. Same extent as both attack phases.
		for i in 4:
			var p := _perimeter_point(loop, length_px*(i+0.125)/4.0)
			ops.append(line_cmd(PackedVector2Array([p-Vector2(3,3),p+Vector2(3,3)]), MEASURE, 1.6))
		return ops
	if phase == Phase.ACTIVE:
		# Fixed stripes clipped mathematically to the convex boundary, NEVER pulse.
		var lo := poly[0].x + poly[0].y
		var hi := lo
		for p in poly:
			lo = minf(lo,p.x+p.y)
			hi = maxf(hi,p.x+p.y)
		for k in range(ceili(lo / 13.0), floori(hi / 13.0)+1):
			var hits := PackedVector2Array()
			for i in poly.size():
				var a := loop[i]
				var b := loop[i+1]
				var da := a.x+a.y-k*13.0
				var db := b.x+b.y-k*13.0
				if (da <= 0 and db > 0) or (db <= 0 and da > 0):
					hits.append(a.lerp(b, da/(da-db)))
			if hits.size() == 2 and hits[0].distance_squared_to(hits[1]) > 1:
				ops.append(line_cmd(hits, Color("#ead1ad9c"), 1.5))
	else:
		# Ivory dashes laid on top of a continuous footprint: small gaps never hide its boundary.
		var count := maxi(3, roundi(length_px / 18.0))
		for i in count:
			var dash := PackedVector2Array()
			for j in 4:
				dash.append(_perimeter_point(loop, length_px * (i+0.42*j/3.0)/count))
			ops.append(line_cmd(dash, BONE, 3.1))
	return ops
