extends Control
## Read-only presentation. Maps the reducer's exact disk through isometry.
const C := preload("res://core/combat/fixture_combat.gd")
const INK := Color("#19262b")
const LINE := Color("#2d4244")
const TEXT := Color("#f0eee3")
const WARD := Color("#75ddc7")
const TRAP := Color("#f4cd80")
const THREAT := Color("#ff9c8b")

var snapshot := {}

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
	return {"zone": z, "center": screen_point(p), "outline": _disk(p, z.radius),
		"mode": snapshot.phase, "ticks_remaining": maxi(0, z.from_tick - snapshot.tick)}

func _disk(at: Vector2, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(49):
		var rad := TAU * float(i % 48) / 48.0
		pts.append(screen_point(at + Vector2(cos(rad), sin(rad)) * radius))
	return pts

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	if snapshot.is_empty():
		return
	var edge := C.LIMIT
	var field := PackedVector2Array([screen_point(Vector2(-edge, -edge)), screen_point(Vector2(edge, -edge)),
		screen_point(Vector2(edge, edge)), screen_point(Vector2(-edge, edge)), screen_point(Vector2(-edge, -edge))])
	draw_colored_polygon(field, Color("#243638"))
	for v in range(-edge, edge + 1, 256):
		draw_line(screen_point(Vector2(v, -edge)), screen_point(Vector2(v, edge)), LINE, 1)
		draw_line(screen_point(Vector2(-edge, v)), screen_point(Vector2(edge, v)), LINE, 1)
	draw_polyline(field, Color("#557271"), 2, true)
	var danger := threat_view()
	if not danger.is_empty():
		var ink := Color("#ffb188") if danger.mode == "warning" else THREAT
		var outline: PackedVector2Array = danger.outline
		var center: Vector2 = danger.center
		draw_colored_polygon(outline, Color(ink, 0.22 if danger.mode == "warning" else 0.68))
		if danger.mode == "warning":
			for i in range(0, outline.size() - 3, 4):
				draw_polyline(PackedVector2Array([outline[i], outline[i + 1], outline[i + 2], outline[i + 3]]), ink, 2.5, true)
			draw_arc(center, 7, 0, TAU, 16, ink, 2.0, true)
			draw_line(center + Vector2(0, -4), center, ink, 2, true)
			draw_line(center, center + Vector2(3, 0), ink, 2, true)
		else:
			draw_polyline(outline, ink, 3.5, true)
			draw_line(center - Vector2(8, 8), center + Vector2(8, 8), TEXT, 3, true)
			draw_line(center + Vector2(8, -8), center - Vector2(8, -8), TEXT, 3, true)
	if snapshot.mine_placed >= 0:
		var at := Vector2(snapshot.mine_x, snapshot.mine_y)
		var p := screen_point(at)
		draw_polyline(_disk(at, C.MINE_RADIUS), Color(TRAP, 0.62), 1.5, true)
		var diamond := PackedVector2Array([p + Vector2(0, -8), p + Vector2(9, 0), p + Vector2(0, 7), p + Vector2(-9, 0), p + Vector2(0, -8)])
		if snapshot.tick >= snapshot.mine_placed + C.MINE_ARM:
			draw_colored_polygon(diamond, TRAP)
		draw_polyline(diamond, TRAP, 2.0, true)
	var player := screen_point(Vector2(snapshot.x, snapshot.y))
	var enemy := screen_point(Vector2(snapshot.enemy_x, snapshot.enemy_y))
	if player.y <= enemy.y:
		_player(player)
		_enemy(enemy)
	else:
		_enemy(enemy)
		_player(player)

func _player(p: Vector2) -> void:
	var col := WARD if snapshot.archetype == "counter" else TRAP
	draw_circle(p, 9.0, Color("#142123"), true, -1, true)
	draw_circle(p, 8.0, col, true, -1, true)
	draw_line(p - Vector2(4, 0), p + Vector2(4, 0), INK, 2, true)
	draw_line(p - Vector2(0, 4), p + Vector2(0, 4), INK, 2, true)
	if snapshot.tick < snapshot.riposte_until or snapshot.tick < snapshot.guard_until:
		draw_arc(p, 13, 0, TAU, 22, col, 2, true)

func _enemy(p: Vector2) -> void:
	var pts := PackedVector2Array([p + Vector2(0, -13), p + Vector2(9, 6), p + Vector2(-9, 6), p + Vector2(0, -13)])
	draw_colored_polygon(pts, THREAT if snapshot.enemy_hp > 0 else LINE)
	draw_polyline(pts, TEXT, 1.5, true)
