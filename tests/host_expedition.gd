extends SceneTree
## Main scene, real desk buttons, real arena tick frames and real disk.
const Main := preload("res://main.tscn")
const C := preload("res://core/combat/fixture_combat.gd")
var host
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(v: bool, label: String) -> bool:
	checks += 1
	if not v:
		failures += 1
		printerr("FAIL host: ",label)
	return v

func press(id: String) -> void:
	var b: Button = host.desk._buttons.get(id)
	if check(b != null and not b.disabled, "button "+id):
		b.pressed.emit()

func spawn_at(dir: String):
	var node = Main.instantiate()
	node.data_dir_override = dir
	root.add_child(node)
	return node

func key(duel, code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	duel.route_event(event)

func fight_desk(expected: String) -> bool:
	var observed := {"shift":false,"lunge_warning":false,"lunge_active":false,"early":false}
	press("fight")
	var duel = host.active_duel
	if not check(is_instance_valid(duel) and host.session.view().encounter==expected, "host selected actual "+expected):
		return false
	duel.set_physics_process(false)
	await process_frame
	await process_frame
	var ticks := 0
	while is_instance_valid(host.active_duel) and ticks < 700:
		var s: Dictionary = duel.snapshot
		var z := C.hazard(s)
		var guard: bool = s.phase=="warning" and s.tick+1 == z.from_tick
		key(duel,KEY_Q,guard)
		var tap: bool = s.tick+1 < s.riposte_until and (expected!="quarry_boss" or s.phase!="active")
		var mouse := InputEventMouseButton.new()
		mouse.button_index=MOUSE_BUTTON_LEFT
		mouse.pressed=tap
		mouse.position=duel.arena.get_global_transform_with_canvas() * duel.arena.screen_point(Vector2(s.enemy_x,s.enemy_y))
		duel.route_event(mouse)
		if expected=="quarry_boss":
			if s.phase=="relocate":
				observed.shift=duel.title_label.text.ends_with("II") and duel.state_label.text.begins_with("СМЕНА ФАЗЫ") and z.is_empty()
			if z.get("behavior")=="lunge":
				var line: Array = duel.arena._lunge_marker(z)
				var paint: Array = duel.arena.art_commands()
				var arrow_visible: bool = not line.is_empty() and paint.has(line[-1])
				if s.phase=="warning":
					observed.lunge_warning=observed.lunge_warning or (arrow_visible and duel.state_label.text.contains("выпад"))
					observed.early=observed.early or (z.from_tick - s.tick == 28 and duel.enemy_hp.max_value == 30)
				elif s.phase=="active":
					observed.lunge_active=observed.lunge_active or arrow_visible
		duel.advance_seconds(1.0/C.HZ)
		ticks+=1
	if expected=="quarry_boss":
		check(observed.shift and observed.lunge_warning and observed.early and observed.lunge_active,"boss HUD, flank transition, 28 tick warning and rendered lunge arrow: "+str(observed))
	return check(ticks<700 and host.last_submission.get("ok",false) and host.session.view().last_battle=="victory","coordinator accepted only real winning replay: "+expected)

func boss_route() -> void:
	press("camp")
	press("origin_counter")
	press("launch")
	var s: Dictionary = host.session.view()
	if not check(s.phase=="choose" and s.loadout.rating==0,"second run is zero-kit"):
		return
	press("room_"+s.choices[0].id)
	if not await fight_desk("fixture"): return
	press("room_beacon")
	s=host.session.view()
	press("item_"+s.offers[0].instance_id)
	press("accept")
	press("room_gate")
	if not await fight_desk("quarry_elite"): return
	press("room_breach")
	if not await fight_desk("quarry_boss"): return
	s=host.session.view()
	check(host.desk.visible and s.phase=="finished" and s.outcome=="boss_victory" and s.contract_wins.get(s.run_id)=="close_sluice","actual host route persisted true boss victory")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty():
		printerr("Pass private empty directory after --")
		quit(2)
		return
	root.size = Vector2i(960,640)
	host = spawn_at(args[0])
	await process_frame
	if not check(is_instance_valid(host.desk) and host.session.view().ok,"main opens desk"):
		quit(1)
		return
	press("origin_counter")
	press("launch")
	var s: Dictionary = host.session.view()
	if not check(s.phase == "choose" and s.loadout.rating == 0,"start a zero-kit run"):
		quit(1)
		return
	press("room_"+s.choices[0].id)
	press("fight")
	if not check(is_instance_valid(host.active_duel) and not host.desk.visible,"desk opens real duel"):
		quit(1)
		return
	var first_duel = host.active_duel
	first_duel.set_physics_process(false)
	# Hub navigation can map B to ui_cancel; the arena still owns its dash.
	var controller_b := InputEventJoypadButton.new()
	controller_b.button_index = JOY_BUTTON_B
	var had_mapping := InputMap.action_has_event("ui_cancel",controller_b)
	if not had_mapping:
		InputMap.action_add_event("ui_cancel",controller_b)
	controller_b.pressed = true
	root.push_input(controller_b,true)
	var survives: bool = is_instance_valid(host.active_duel) and host.active_duel == first_duel
	check(survives,"arena B must not cancel even when globally mapped")
	if survives:
		first_duel.advance_seconds(1.0/60.0)
		check((int(first_duel.last_frame.get("action_bits",0)) & C.DASH) != 0,"arena B actually submitted dash")
	controller_b.pressed = false
	root.push_input(controller_b,true)
	if not had_mapping:
		InputMap.action_erase_event("ui_cancel",controller_b)
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_BACK
	back.pressed = true
	var history: Dictionary = first_duel.snapshot.duplicate(true)
	root.push_input(back,true)
	check(host._paused and host.active_duel == first_duel and not first_duel.is_physics_processing(),"Back pauses the same arena")
	check(host.session.view().phase == "battle" and not host.desk.visible and first_duel.snapshot == history,"pause does not settle or reset battle")
	var resume := InputEventKey.new()
	resume.keycode=KEY_ESCAPE
	resume.physical_keycode=KEY_ESCAPE
	resume.pressed=true
	root.push_input(resume,true)
	var duel = host.active_duel
	if not check(is_instance_valid(duel) and duel == first_duel and not host._paused and duel.snapshot == history,
			"Escape restores the exact same challenge, tick and health"):
		quit(1)
		return
	duel.set_physics_process(false)
	var aim := InputEventMouseMotion.new()
	aim.position = duel.arena.get_global_rect().get_center()+Vector2(76,0)
	duel.route_event(aim)
	var count := 0
	while is_instance_valid(host.active_duel) and count < 400:
		var state: Dictionary = duel.snapshot
		var until := int(state.warn_tick)+C.TELEGRAPH
		var riposte: bool = state.tick < state.riposte_until
		key(duel,KEY_Q,state.phase=="warning" and state.tick+1 == until)
		var light := InputEventMouseButton.new()
		light.button_index = MOUSE_BUTTON_LEFT
		light.pressed = riposte
		light.position = aim.position
		duel.route_event(light)
		duel.advance_seconds(1.0/60.0)
		count += 1
	s = host.session.view()
	if not check(not is_instance_valid(host.active_duel) and host.desk.visible and host.last_submission.get("ok",false) and s.last_battle=="victory","accepted terminal replay from actual duel"):
		printerr("ticks=",count," view=",s," result=",host.last_submission)
		quit(1)
		return
	press("room_beacon")
	s = host.session.view()
	if not check(s.phase=="offer" and s.offers.size()==2,"earned landmark offers"):
		quit(1)
		return
	var selected: String = s.offers[0].instance_id
	press("item_"+selected)
	press("accept")
	s = host.session.view()
	if not check(s.phase=="choose" and s.owned.has(selected),"secured the chosen loot"):
		quit(1)
		return
	press("room_lift")
	press("accept")
	s = host.session.view()
	if not check(s.phase=="finished" and s.outcome=="evacuated" and s.owned.has(selected),"returned with the selected item"):
		quit(1)
		return
	root.remove_child(host)
	host.free()
	host = spawn_at(args[0])
	await process_frame
	check(is_instance_valid(host.desk) and host.desk.visible and host.session.view()==s,"separate main-scene startup recovers the same expedition")
	await boss_route()
	var finished: Dictionary=host.session.view()
	root.remove_child(host)
	host.free()
	host=spawn_at(args[0])
	await process_frame
	check(finished.outcome=="boss_victory" and host.session.view()==finished,"fresh main scene recovers earned boss completion")
	print("HOST EXPEDITION checks=%d failures=%d ticks=%d" % [checks,failures,count])
	quit(1 if failures else 0)
