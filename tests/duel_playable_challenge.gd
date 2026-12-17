extends SceneTree
const C := preload("res://core/combat/fixture_combat.gd")
const Scene := preload("res://ui/duel/duel.tscn")
const F := preload("res://art/quarry/footprint.gd")
const DIGEST := "42633163a3bb47a6ab832ace40ee5086bdf577fadb349cb9a8f5724908c70041"
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func ticket(origin: String, encounter: String) -> Dictionary:
	return {"run_id":"quarry-first", "node":"room_fight", "challenge":DIGEST,
		"origin": origin, "encounter": encounter}

func _initialize() -> void:
	call_deferred("_run")

func send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func keyboard(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	send(e)

func pad_button(k: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = k
	e.pressed = down
	send(e)

func pad_axis(k: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = k
	e.axis_value = value
	send(e)

func click(at: Vector2) -> void:
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.global_position = at
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		send(e)

func _check_zone(duel: Control, s: Dictionary, v: Dictionary) -> void:
	var bound := C.hazard(s)
	var world_center := Vector2(bound.x, bound.y)
	var poly: PackedVector2Array = v.outline.duplicate()
	check(poly[0].is_equal_approx(poly[-1]) and v.zone == bound, "published region, not cosmetic hitbox")
	poly.remove_at(poly.size() - 1)
	var phase := F.Phase.WINDUP if s.phase == "warning" else F.Phase.ACTIVE
	var fills: Array = F.commands(poly, phase)
	var art: Array = duel.arena.art_commands()
	var found := art.any(func(op): return op == fills[0])
	var key := "guardian" if s.archetype == "counter" else "trapper"
	var has_actor := false
	for op in art:
		if op.get("type") == "sprite" and (op.key == key or op.key.begins_with(key + "_")):
			has_actor = true
			break
	check(found and has_actor and duel.arena.art_enabled, "actual Quarry fill and native pixel actor used")
	var points: Array = []
	if bound.shape == "disk":
		var expected := 128 if s.has("encounter") else 48
		check(poly.size() == expected, "disk projected with intended tessellation")
		points = [Vector2(bound.radius,0), Vector2(0,bound.radius), Vector2(-bound.radius,0), Vector2(0,-bound.radius)]
		for i in 4:
			var k := i * (expected >> 2)
			check(k < poly.size() and poly[k].distance_to(duel.arena.screen_point(world_center + points[i])) < 0.002,
				"projected disk extreme")
	else:
		check(poly.size() == 4, "strip projected with four corners")
		points = [Vector2(-bound.half_x,-bound.half_y), Vector2(bound.half_x,-bound.half_y),
			Vector2(bound.half_x,bound.half_y), Vector2(-bound.half_x,bound.half_y)]
		for i in 4:
			check(poly[i].distance_to(duel.arena.screen_point(world_center + points[i])) < 0.002, "projected strip corner")
	var player := Vector2(s.x, s.y)
	for point: Vector2 in points:
		var exact := world_center + point
		var picked: Vector2 = duel.arena.pointer_world_at(duel.arena.screen_point(exact), player)
		check(picked.distance_to(exact) < 0.002 and C.contains(bound, int(roundf(picked.x)), int(roundf(picked.y))),
			"draw boundary projects/inverts to included world point")
		var outside := exact + Vector2(signf(point.x),signf(point.y))
		var after: Vector2 = duel.arena.pointer_world_at(duel.arena.screen_point(outside), player)
		check(not C.contains(bound, int(roundf(after.x)), int(roundf(after.y))), "1 world unit past boundary misses")

func _trial(origin: String, encounter: String, dims: Vector2i, policy: String, expect_outcome: String) -> void:
	root.size = dims
	var duel: Control = Scene.instantiate()
	var results: Array = []
	duel.challenge_finished.connect(func(r: Dictionary):
		results.append(r)
		# Simulate a host querying the scene again during its signal handler.
		duel.advance_seconds(1.0))
	var issued := ticket(origin, encounter)
	check(duel.begin_challenge(issued), "bind ticket before _ready")
	issued.challenge = "b".repeat(64)
	check(not duel.begin_challenge(issued) and not duel.start("counter"), "no reset or rebound while bound")
	root.add_child(duel)
	duel.set_physics_process(false)
	await process_frame
	await process_frame
	check(duel.snapshot == C.initial_state(origin, encounter) and duel.snapshot.tick == 0 and root.size == dims,
		"normalization alone starts trusted reducer state in requested scene window")
	check(not duel.repeat_button.visible and not duel.counter_button.visible and not duel.trapper_button.visible and
		Rect2(Vector2.ZERO, Vector2(dims)).encloses(duel.arena.get_global_rect()), "no reroll controls; board fits")
	keyboard(KEY_R,true)
	keyboard(KEY_R,false)
	pad_button(JOY_BUTTON_BACK,true)
	pad_button(JOY_BUTTON_BACK,false)
	var painted := {}
	var timings := {}
	var old_frame := {}
	var outcome_ok := true
	var keep_attack := true
	var old_my := 0.0
	var old_mx := 0.0
	while duel.snapshot.outcome == "running" and duel.snapshot.tick < 260:
		var s: Dictionary = duel.snapshot
		var z := C.hazard(s)
		var t: int = s.tick + 1
		var v: Dictionary = duel.arena.threat_view()
		if not z.is_empty():
			var style: String = z.shape + "/" + s.phase
			if not painted.has(style):
				painted[style] = true
				_check_zone(duel, s, v)
			if s.phase == "warning":
				timings[z.shape] = z.from_tick - s.warn_tick
				outcome_ok = outcome_ok and v.ticks_remaining == z.from_tick - s.tick and v.ticks_remaining > 0
			else:
				outcome_ok = outcome_ok and v.ticks_remaining == 0 and s.tick < z.until_tick
		match policy:
			"keyboard_counter":
				if s.phase == "warning" and t == z.from_tick:
					keyboard(KEY_Q,true)
					keyboard(KEY_Q,false)
				elif t < s.riposte_until:
					var mouse: Vector2 = duel.arena.get_global_transform_with_canvas() * duel.arena.screen_point(Vector2(s.enemy_x,s.enemy_y))
					click(mouse)
			"pad_mine":
				var mx := 0.0
				var my := 0.0
				if s.phase == "approach" and s.mine_placed < 0 and s.enemy_x > 500 and t >= s.mine_ready:
					pad_axis(JOY_AXIS_RIGHT_X,1)
					pad_button(JOY_BUTTON_Y,true)
					pad_button(JOY_BUTTON_Y,false)
				if s.phase == "recover":
					mx = -signf(s.x)
					my = -signf(s.y)
				elif not z.is_empty() and C.contains(z,s.x,s.y):
					if z.shape == "strip" and z.half_x < z.half_y:
						mx = -1.0
					else:
						my = 1.0
				if mx != old_mx:
					pad_axis(JOY_AXIS_LEFT_X, mx)
					old_mx = mx
				if my != old_my:
					pad_axis(JOY_AXIS_LEFT_Y, my)
					old_my = my
		var count: int = duel.advance_seconds(1.0/C.HZ)
		if count != 1:
			keep_attack = false
			break
		if t == 1:
			old_frame = duel.last_frame.duplicate()
			duel.last_frame.tick = -86 # Earlier frame log is a detached copy.
	check(keep_attack and outcome_ok and duel.snapshot.outcome == expect_outcome, "real input and exact danger countdown to " + expect_outcome)
	check(timings.get("disk") == 18, "disk announces attack 18 ticks ahead")
	if encounter == "quarry_elite":
		check(timings.get("strip") == 24 and painted.has("strip/warning") and
			(painted.has("strip/active") or expect_outcome == "death"), "24-tick strip before damage; distinct active art when observed before end")
	check(results.size() == 1, "terminal replay exactly once, including re-entry")
	if results.size() == 1:
		var packet: Dictionary = results[0]
		check(packet.size() == 5 and packet.kind == "battle" and packet.run_id == "quarry-first" and packet.node == "room_fight" and
			packet.challenge == DIGEST and packet.frames.size() == duel.snapshot.tick and packet.frames[0] == old_frame,
			"only ticket ids plus actual detached ordered frames, without client result")
		var verified := C.replay(origin, packet.frames, encounter)
		check(verified.ok and verified.state == duel.snapshot, "independent authoritative replay gives same terminal state")
		packet.frames.clear()
		check(duel.snapshot.outcome == expect_outcome, "consumer owns recording copy, not reducer snapshot")
	var tick: int = duel.snapshot.tick
	keyboard(KEY_2,true)
	keyboard(KEY_2,false)
	pad_button(JOY_BUTTON_START,true)
	pad_button(JOY_BUTTON_START,false)
	check(duel.advance_seconds(0.5) == 0 and duel.snapshot.tick == tick and results.size() == 1, "terminal input cannot restart or emit again")
	root.remove_child(duel)
	duel.queue_free()
	await process_frame

func _run() -> void:
	root.content_scale_size = Vector2i.ZERO
	var duel: Control = Scene.instantiate()
	var malformed := ticket("counter", "fixture")
	malformed["victory"] = true
	check(not duel.begin_challenge(malformed), "reject unnormalized challenge")
	malformed.erase("victory")
	malformed.encounter = "arbitrary"
	check(not duel.begin_challenge(malformed), "reject unsupported encounter")
	malformed.encounter = "fixture"
	malformed.challenge = "password"
	check(not duel.begin_challenge(malformed), "reject malformed challenge id")
	duel.free()
	await _trial("counter","quarry_elite",Vector2i(800,600),"keyboard_counter","victory")
	await _trial("trapper","quarry_elite",Vector2i(960,640),"pad_mine","victory")
	await _trial("counter","quarry_elite",Vector2i(960,640),"no_action","death")
	await _trial("counter","fixture",Vector2i(800,600),"no_action","death")
	if failures == 0:
		print("DUEL CHALLENGE PASS checks=", checks)
	quit(0 if failures==0 else 1)
