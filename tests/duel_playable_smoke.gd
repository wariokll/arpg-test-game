extends SceneTree
const C := preload("res://core/combat/fixture_combat.gd")
const Duel := preload("res://ui/duel/duel.tscn")
var checks := 0
var failures := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)

func key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func press(button: JoyButton, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func axis(which: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = which
	ev.axis_value = value
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func pointer(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = at
	ev.global_position = at
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _initialize() -> void:
	call_deferred("_test")

func _view(d: Control, dims: Vector2i) -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = dims
	await process_frame
	await process_frame
	var frame := Rect2(Vector2.ZERO, Vector2(dims))
	check(root.size == dims and frame.encloses(d.arena.get_global_rect()) and d.arena.size.y >= 260,
		"actual arena fits " + str(dims))
	for n in [d.counter_button, d.trapper_button, d.repeat_button, d.state_label, d.instruction,
			d.player_hp, d.enemy_hp]:
		check(n.visible and frame.encloses(n.get_global_rect()), str(dims) + ": control fits viewport")
	var p := Vector2(740, -380)
	var center := Vector2(d.snapshot.x, d.snapshot.y)
	check(d.arena.pointer_world_at(d.arena.project_at(p, center), center).distance_to(p) < 0.01,
		"input/presentation camera invertible at " + str(dims))

func _test() -> void:
	var d: Control = Duel.instantiate()
	root.add_child(d)
	d.set_physics_process(false)
	await _view(d, Vector2i(800, 600))
	# Short keyboard/mouse actions use the same event route as physical input.
	key(KEY_D, true)
	check(d.advance_seconds(1.0 / 120.0) == 0 and d.snapshot.tick == 0, "half-frame waits")
	check(d.advance_seconds(1.0 / 120.0) == 1 and d.last_frame.move_x == 1 and d.snapshot.x == 24,
		"key event yields one quantized command on next tick")
	key(KEY_D, false)
	d.start("counter")
	var guard_events := 0
	var riposte_damage := 0
	var warnings := 0
	var last_warning := -1
	var warning_ticks := 0
	var recover_seen := false
	var paints_ok := true
	while d.snapshot.outcome == "running" and d.snapshot.tick < 250:
		var s: Dictionary = d.snapshot
		var t: int = s.tick + 1
		if s.phase == "warning" and t == s.warn_tick + C.TELEGRAPH:
			key(KEY_Q, true)
			key(KEY_Q, false)
		elif t < s.riposte_until:
			var mouse: Vector2 = d.arena.get_global_transform_with_canvas() * d.arena.screen_point(Vector2(s.enemy_x, s.enemy_y))
			pointer(mouse, true)
			pointer(mouse, false)
		check(d.advance_seconds(1.0 / 60.0) == 1, "one keyboard/mouse input frame per tick")
		var v: Dictionary = d.arena.threat_view()
		if not v.is_empty():
			paints_ok = paints_ok and v.outline.size() == 49 and v.zone == C.hazard(d.snapshot)
		if d.snapshot.phase == "warning":
			warning_ticks += 1
			paints_ok = paints_ok and v.mode == "warning" and v.ticks_remaining > 0 and d.state_label.text.begins_with("ПРЕДУПРЕЖДЕНИЕ")
		if d.snapshot.phase == "active":
			paints_ok = paints_ok and v.mode == "active" and v.ticks_remaining == 0
		if d.snapshot.phase == "recover":
			recover_seen = true
		for e in d.last_events:
			if e.kind == "warning":
				warnings += 1
				last_warning = e.tick
			if e.kind == "active":
				paints_ok = paints_ok and e.tick - last_warning == C.TELEGRAPH and warning_ticks == C.TELEGRAPH
				warning_ticks = 0
			if e.kind == "parry":
				guard_events += 1
			if e.skill_id == "riposte" and e.kind == "damage":
				riposte_damage += e.amount
	check(warnings == 2 and paints_ok and recover_seen, "2 × 18 warning ticks via exact disk, active and recovery")
	check(d.snapshot.outcome == "victory" and guard_events == 2 and riposte_damage == 12
		and d.state_label.text.begins_with("Победа") and d.player_hp.value == 12 and d.enemy_hp.value == 0,
		"keyboard parry + real mouse aim/hit win")
	key(KEY_R, true)
	key(KEY_R, false)
	check(d.snapshot.tick == 0 and d.player_hp.value == 12 and d.enemy_hp.value == 12, "keyboard reset clears battle")
	await _view(d, Vector2i(960, 640))
	var center := Vector2(d.snapshot.x, d.snapshot.y)
	var hp_hit: Vector2 = d.repeat_button.get_global_rect().get_center()
	pointer(hp_hit, true)
	d.advance_seconds(1.0 / 60.0)
	check(d.last_frame.action_bits == 0 and center == Vector2(d.snapshot.x, d.snapshot.y), "menu clicks do not send attacks")
	pointer(hp_hit, false)
	press(JOY_BUTTON_BACK, true)
	press(JOY_BUTTON_BACK, false)
	check(d.snapshot.archetype == "trapper" and d.snapshot.tick == 0, "joypad select origin")
	axis(JOY_AXIS_LEFT_X, 0.1)
	axis(JOY_AXIS_RIGHT_X, -1.0)
	d.advance_seconds(1.0 / 60.0)
	check(d.last_frame.move_x == 0 and d.last_frame.aim_x == -1, "pad deadzone and independent aim")
	axis(JOY_AXIS_LEFT_X, 0.8)
	d.advance_seconds(1.0 / 60.0)
	check(d.last_frame.move_x == 1 and d.snapshot.x == 24 and d.last_frame.aim_x == -1,
		"left stick does not redirect right stick aim")
	press(JOY_BUTTON_START, true)
	press(JOY_BUTTON_START, false)
	axis(JOY_AXIS_RIGHT_X, 1.0)
	var mines := 0
	while d.snapshot.outcome == "running" and d.snapshot.tick < 250:
		if d.snapshot.phase == "approach" and d.snapshot.mine_placed < 0 and d.snapshot.enemy_x > 500 and d.snapshot.tick + 1 >= d.snapshot.mine_ready:
			press(JOY_BUTTON_Y, true)
			press(JOY_BUTTON_Y, false)
		check(d.advance_seconds(1.0 / 60.0) == 1, "one joypad input frame per tick")
		for e in d.last_events:
			if e.skill_id == "mine" and e.kind == "damage" and e.source == C.MINE and "prearmed" in e.tags:
				mines += e.amount
	check(d.snapshot.outcome == "victory" and mines == 12, "joypad placement wins via mines")
	d.start("counter")
	for i in 60:
		d.advance_seconds(1.0 / 60.0)
	var fixed: Dictionary = d.snapshot
	d.start("counter")
	for i in 30:
		d.advance_seconds(1.0 / 30.0)
	check(d.snapshot == fixed, "same reducer state using 30 vs 60 dispatches per second")
	d.start("counter")
	for i in 120:
		d.advance_seconds(1.0 / 120.0)
	check(d.snapshot == fixed, "same reducer state using 120 vs 60 dispatches per second")
	d.start("counter")
	check(d.advance_seconds(1.0) == 8, "one callback bounds work")
	for i in 7:
		d.advance_seconds(0.0)
	check(d.snapshot == fixed, "backlog catch-up does not drop simulation ticks")
	if failures == 0:
		print("DUEL PLAYABLE PASS checks=%d kb_mouse_riposte=%d pad_mine=%d warn_ticks=%d" % [checks, riposte_damage, mines, C.TELEGRAPH])
	quit(0 if failures == 0 else 1)
