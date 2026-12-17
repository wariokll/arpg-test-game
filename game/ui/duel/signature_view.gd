extends RefCounted
## Pure, read-only presentation adapter; no combat ticks, input, or state writes.
const S := preload("res://core/combat/signature_rules.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const PULSE_TICKS := 8
static var _hulls := {}

## Hulls preserve Core occupancy at every integer world point. Each lobe is
## convex; its integer rows are segments. Keep only the two row endpoints.
## Derive both lobes from the predicate, not a second angle/range definition.
static func fan_hulls(heading: Vector2i, radius: int) -> Array:
	if radius != S.FAN_RANGE or heading == Vector2i.ZERO or absi(heading.x)>1 or absi(heading.y)>1:
		return []
	var axis := Vector2i(1,1) if heading.x != 0 and heading.y != 0 else Vector2i.RIGHT
	if not _hulls.has(axis):
		var rows := [PackedVector2Array(), PackedVector2Array()]
		for x in range(-radius,radius+1):
			var lo := [radius+1,radius+1]
			var hi := [-radius-1,-radius-1]
			for y in range(-radius,radius+1):
				if S.fan_contains(x,y,axis.x,axis.y):
					var side := 0 if x*axis.y-y*axis.x < 0 else 1
					lo[side] = mini(lo[side],y)
					hi[side] = maxi(hi[side],y)
			for side in 2:
				if hi[side] >= lo[side]:
					rows[side].append(Vector2(x,lo[side]))
					if hi[side] != lo[side]:
						rows[side].append(Vector2(x,hi[side]))
		var polys := []
		for row in rows:
			var polygon := Geometry2D.convex_hull(row)
			polygon.resize(polygon.size()-1) # Strip closure for fills.
			polys.append(polygon)
		_hulls[axis] = polys
	# All cardinal headings and all diagonals differ only by quarter turns.
	var result := []
	var turn := axis
	var quarters := 0
	while turn != heading:
		turn = Vector2i(-turn.y,turn.x)
		quarters += 1
	for base: PackedVector2Array in _hulls[axis]:
		var poly := PackedVector2Array()
		for q: Vector2 in base:
			for i in quarters:
				q = Vector2(-q.y,q.x)
			poly.append(q)
		result.append(poly)
	return result

static func mine(snapshot: Dictionary) -> Dictionary:
	if snapshot.is_empty():
		return {}
	var g := C.mine_geometry(snapshot)
	if g.get("shape") != "fan":
		return {}
	var armed: int = g.armed_tick
	var tick: int = snapshot.tick
	return {"zone":g, "first_entry_tick":armed+1, "eligible":tick>armed,
		"warmup_left":maxi(0,armed-tick),
		"progress":clampf(float(tick-snapshot.mine_placed)/maxi(1,armed-snapshot.mine_placed),0,1),
		"hulls":fan_hulls(Vector2i(g.heading_x,g.heading_y),g.radius)}

static func pulse(snapshot: Dictionary, events: Array, frame: Dictionary) -> Dictionary:
	if snapshot.get("active_signature") != S.COUNTER or frame.get("tick") != snapshot.get("tick") or frame.get("action_bits") != C.LIGHT:
		return {}
	var aim := Vector2i(frame.aim_x,frame.aim_y)
	if aim == Vector2i.ZERO:
		return {}
	for e: Dictionary in events:
		if e.tick == snapshot.tick and e.source == C.PLAYER and e.skill_id == "riposte" and e.kind in ["damage","miss"] and S.COUNTER in e.tags:
			return {"tick":e.tick,"at":Vector2(snapshot.x,snapshot.y),"aim":Vector2(aim),"hit":e.kind=="damage"}
	return {}
