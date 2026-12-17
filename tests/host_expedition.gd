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
	print("HOST EXPEDITION checks=%d failures=%d ticks=%d" % [checks,failures,count])
	quit(1 if failures else 0)
