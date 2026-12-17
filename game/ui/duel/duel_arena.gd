extends Control
## Read-only presentation. The combat camera and input inverse stay in world units.
const C := preload("res://core/combat/fixture_combat.gd")
const F := preload("res://art/quarry/footprint.gd")
const INK := Color("#19262b")
const TEXT := Color("#f0eee3")
const WARD := Color("#75ddc7")
const THREAT := Color("#ff9c8b") # HUD fill, not a second hazard palette.
const MINE := Color("#9ab9ba")
const TILE := 256
const ART_ROOT := "res://art/quarry/"
const ASSETS := {
	"hollow": preload("res://art/quarry/hollow.svg"),
	"slab_0": preload("res://art/quarry/slab_0.svg"),
	"slab_1": preload("res://art/quarry/slab_1.svg"),
	"slab_2": preload("res://art/quarry/slab_2.svg"),
	"ward": preload("res://art/quarry/ward.svg"),
	"trapper": preload("res://art/quarry/trapper.svg"),
	"ram": preload("res://art/quarry/ram.svg"),
}

var snapshot := {}
var art_enabled := true # Source-test fallback for comparing the overlay without actor art.

func scale_pixels() -> float:
	return minf(size.x / 3150.0, size.y / 1500.0)

static func _iso(p: Vector2) -> Vector2:
	return Vector2(p.x - p.y, (p.x + p.y) * 0.5)

func project_at(p: Vector2, player: Vector2) -> Vector2:
	return size * Vector2(0.5, 0.53) + (_iso(p) - _iso(player) * 0.84) * scale_pixels()

func pointer_world_at(p: Vector2, player: Vector2) -> Vector2:
	var isop := (p - size * Vector2(0.5, 0.53)) / maxf(scale_pixels(), 0.001) + _iso(player) * 0.84
	return Vector2(isop.y + isop.x * 0.5, isop.y - isop.x * 0.5)

func screen_point(p: Vector2) -> Vector2:
	return project_at(p, Vector2(snapshot.x, snapshot.y))

func threat_view() -> Dictionary:
	if snapshot.is_empty():
		return {}
	var z := C.hazard(snapshot)
	if z.is_empty():
		return {}
	var p := Vector2(z.x, z.y)
	var outline := PackedVector2Array()
	if z.shape == "disk":
		# Preserve the existing training outline, refine the ellipse for the elite.
		outline = _disk(p, z.radius, 128 if snapshot.has("encounter") else 48)
	elif z.shape == "strip":
		var tx := Vector2(z.half_x, 0)
		var ty := Vector2(0, z.half_y)
		for corner in [p-tx-ty, p+tx-ty, p+tx+ty, p-tx+ty, p-tx-ty]:
			outline.append(screen_point(corner))
	else:
		return {}
	return {"zone": z, "center": screen_point(p), "outline": outline,
		"mode": snapshot.phase, "ticks_remaining": maxi(0, z.from_tick - snapshot.tick)}

func _disk(at: Vector2, radius: float, sides: int = 48) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(sides + 1):
		var rad := TAU * float(i % sides) / sides
		pts.append(screen_point(at + Vector2(cos(rad), sin(rad)) * radius))
	return pts

func _sprite(key: String, point: Vector2, pivot: Vector2, magnification: float, col := Color.WHITE) -> Dictionary:
	return {"type":"sprite", "key":key, "rect":Rect2(point-pivot*magnification,ASSETS[key].get_size()*magnification),
		"pivot":point, "color":col}

func _fill(pts: PackedVector2Array, col: Color) -> Dictionary:
	return {"type":"fill", "points":pts, "color":col}

func _field_ops() -> Array:
	var edge := C.LIMIT
	var field := PackedVector2Array([screen_point(Vector2(-edge,-edge)), screen_point(Vector2(edge,-edge)),
		screen_point(Vector2(edge,edge)), screen_point(Vector2(-edge,edge)), screen_point(Vector2(-edge,-edge))])
	var ops: Array = [_fill(field, Color("#26373d"))]
	if art_enabled:
		var mag := TILE*scale_pixels()/60.0
		var clip := Rect2(Vector2.ZERO, size)
		# Cull in world axes before constructing sprite rectangles. The margin includes
		# the farthest lower slab edge; the canvas clips the remaining partial tiles.
		var low := Vector2(INF,INF)
		var high := Vector2(-INF,-INF)
		var player := Vector2(snapshot.x,snapshot.y)
		for p: Vector2 in [Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]:
			var world := pointer_world_at(p,player)
			low = low.min(world)
			high = high.max(world)
		for gx in range(maxi(-edge/TILE,floori(low.x/TILE)-1), mini(edge/TILE,ceili(high.x/TILE)+1)):
			for gy in range(maxi(-edge/TILE,floori(low.y/TILE)-1), mini(edge/TILE,ceili(high.y/TILE)+1)):
				var variant := posmod(gx + 2 * gy + gx * gy + floori((gx * gx + gy * gy)/5.0),3)
				var light := 0.87 + posmod(gx*17+gy*61+gx*gy*19,9)*0.012
				var tile := _sprite("slab_%d" % variant,screen_point(Vector2(gx*TILE+TILE/2,gy*TILE+TILE/2)),
					Vector2(60,30),mag,Color(light,light,light))
				if clip.intersects(tile.rect):
					ops.append(tile)
		# Dark strata from the abandoned channels; these lines are not obstacles.
		for bend: Array in [[Vector2(-2048,-480),Vector2(-1165,-510),Vector2(-640,-460),Vector2(285,-480),Vector2(1040,-425),Vector2(2048,-440)],
			[Vector2(-520,-2048),Vector2(-518,-1190),Vector2(-488,-762),Vector2(-481,-560),Vector2(-505,340),Vector2(-460,1130),Vector2(-466,2048)]]:
			var seam := PackedVector2Array()
			for p: Vector2 in bend:
				seam.append(screen_point(p))
			ops.append(F.line_cmd(seam,Color("#213138"),5.5))
			ops.append(F.line_cmd(seam,Color("#3b5054"),1.3))
	ops.append(F.line_cmd(field,Color("#101d24"),6.0))
	ops.append(F.line_cmd(field,Color("#78918e"),2.3))
	return ops

func _mine_ops() -> Array:
	if snapshot.mine_placed < 0:
		return []
	var at := Vector2(snapshot.mine_x, snapshot.mine_y)
	var p := screen_point(at)
	var device := PackedVector2Array([p+Vector2(0,-6),p+Vector2(10,0),p+Vector2(0,6),p+Vector2(-10,0),p+Vector2(0,-6)])
	var armed: bool = snapshot.tick >= snapshot.mine_placed + C.MINE_ARM
	# Warm outlines are reserved for the enemy; stationary ground hardware has a cold double diamond.
	var ops: Array = [F.line_cmd(_disk(at,C.MINE_RADIUS),Color(MINE,0.60),1.5),
		_fill(device, Color("#233841")),
		F.line_cmd(device,MINE,1.6)]
	if armed:
		ops.append(_fill(PackedVector2Array([p+Vector2(0,-3),p+Vector2(4,0),p+Vector2(0,3),p+Vector2(-4,0)]),MINE))
	else:
		ops.append(F.line_cmd(PackedVector2Array([p-Vector2(4,0),p+Vector2(4,0)]),MINE,1.6))
	return ops

func _actor_ops(p: Vector2, enemy: bool) -> Array:
	var ops: Array = []
	if not enemy and (snapshot.tick < snapshot.riposte_until or snapshot.tick < snapshot.guard_until):
		var ring := PackedVector2Array()
		for i in range(25):
			var direction := Vector2.RIGHT.rotated(i*TAU/24.0)
			ring.append(p+direction*Vector2(16,8))
		ops.append(F.line_cmd(ring,WARD,2.0))
	var key := "ram" if enemy else ("ward" if snapshot.archetype == "counter" else "trapper")
	var alive: bool = snapshot.enemy_hp > 0 if enemy else snapshot.hp > 0
	var col := Color.WHITE if alive else Color(0.64,0.69,0.71,0.62)
	if art_enabled:
		var mag := clampf(scale_pixels()/0.286,0.82,1.18)
		ops.append(_sprite(key,p,Vector2(50,99),mag*(0.61 if enemy else 0.65),col))
	else:
		var mark := PackedVector2Array([p+Vector2(0,-10),p+Vector2(8,0),p+Vector2(0,8),p+Vector2(-8,0)])
		ops.append(_fill(mark,TEXT if enemy else WARD))
	# A small foot reference is distinct from the actual hit area.
	ops.append(F.line_cmd(PackedVector2Array([p-Vector2(3,0),p+Vector2(3,0)]),Color(TEXT,0.75*col.a),1.6))
	return ops

func _lunge_marker(zone: Dictionary) -> Array:
	if zone.get("behavior") != "lunge":
		return []
	var center := Vector2(zone.x,zone.y)
	var heading := Vector2(zone.heading_x,zone.heading_y)
	var perpendicular := Vector2(-heading.y, heading.x)
	var half_length: float = zone.half_x if zone.heading_x != 0 else zone.half_y
	var half_width: float = zone.half_y if zone.heading_x != 0 else zone.half_x
	var tip := center + heading * half_length * 0.62
	var tail := center - heading * half_length * 0.62
	var base := tip - heading * half_length * 0.24
	var arrow := PackedVector2Array([screen_point(base + perpendicular * half_width * 0.28),
		screen_point(tip), screen_point(base - perpendicular * half_width * 0.28)])
	var stem := PackedVector2Array([screen_point(tail),screen_point(tip)])
	return [F.line_cmd(stem,INK,5.0),F.line_cmd(arrow,INK,5.0),
		F.line_cmd(stem,F.BONE,2.3),F.line_cmd(arrow,F.BONE,2.3)]

func art_commands() -> Array:
	var ops: Array = []
	if art_enabled:
		ops.append({"type":"sprite","key":"hollow","rect":Rect2(Vector2.ZERO,size),"color":Color.WHITE})
	else:
		ops.append(_fill(PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]),INK))
	if snapshot.is_empty() or size.x <= 0 or size.y <= 0:
		return ops
	ops.append_array(_field_ops())
	ops.append_array(_mine_ops())
	var danger := threat_view()
	var signal_ops: Array = []
	if not danger.is_empty():
		var points: PackedVector2Array = danger.outline.duplicate()
		points.remove_at(points.size()-1) # F adds closure; the exact projection supplies the corners.
		signal_ops = F.commands(points,F.Phase.WINDUP if danger.mode=="warning" else F.Phase.ACTIVE)
		if not signal_ops.is_empty():
			ops.append(signal_ops[0])
			if danger.mode=="active":
				ops.append_array(signal_ops.slice(3)) # Hatching stays on the ground.
	var player := screen_point(Vector2(snapshot.x,snapshot.y))
	var enemy := screen_point(Vector2(snapshot.enemy_x,snapshot.enemy_y))
	if player.y <= enemy.y:
		ops.append_array(_actor_ops(player,false))
		ops.append_array(_actor_ops(enemy,true))
	else:
		ops.append_array(_actor_ops(enemy,true))
		ops.append_array(_actor_ops(player,false))
	var above := mini(3,signal_ops.size()) if danger.get("mode")=="active" else signal_ops.size()
	for i in range(1,above):
		ops.append(signal_ops[i])
	if not danger.is_empty():
		ops.append_array(_lunge_marker(danger.zone))
	return ops

func _draw() -> void:
	for op: Dictionary in art_commands():
		match op.type:
			"sprite": draw_texture_rect(ASSETS[op.key],op.rect,false,op.color)
			"fill": draw_colored_polygon(op.points,op.color)
			"line": draw_polyline(op.points,op.color,op.width,true)
