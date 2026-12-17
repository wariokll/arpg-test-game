extends SceneTree
## Integration test: real expedition journal, actual Control input, synthetic devices.
const Co := preload("res://core/expedition/coordinator.gd")
const Combat := preload("res://core/combat/fixture_combat.gd")
const Desk := preload("res://ui/hub/hub.tscn")
var hub
var co := Co.new()
var path := ""
var tickets: Array = []
var checks := 0
var failures := 0

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func frames_for(origin: String, win: bool) -> Array:
	var frames := []
	var state := Combat.initial_state(origin,"fixture")
	while state.outcome == "running":
		var a := 0
		var t: int = state.tick+1
		if win and origin == "trapper" and state.phase == "approach" and state.mine_placed < 0 and state.enemy_x > 500 and t >= state.mine_ready: a = Combat.PLACE
		if win and origin == "counter":
			if state.phase == "warning" and t == state.warn_tick+Combat.TELEGRAPH: a = Combat.GUARD
			elif t < state.riposte_until: a = Combat.LIGHT
		var f := {"tick":t,"actor_id":Combat.PLAYER,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":a}
		frames.append(f)
		state = Combat.step(state,f).state
	return frames

func click(id: String) -> void:
	var b: Button = hub._buttons[id]
	for down in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.pressed = down
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = b.get_global_rect().get_center()
		ev.global_position = ev.position
		root.push_input(ev,true)

func key(code: Key) -> void:
	for down in [true,false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = down
		root.push_input(ev,true)

func pad(code: JoyButton) -> void:
	for down in [true,false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = code
		ev.pressed = down
		root.push_input(ev,true)

func focus_id() -> String:
	var f := root.gui_get_focus_owner()
	return str(f.get_meta("hub_id","")) if f else ""

func digest_dir(dir: String) -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(dir): out[f] = FileAccess.get_sha256(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir): out[d] = digest_dir(dir.path_join(d))
	return out

func fit(dims: Vector2i) -> void:
	root.content_scale_size = Vector2i.ZERO
	root.size = dims
	await process_frame
	await process_frame
	var frame := Rect2(Vector2.ZERO,Vector2(dims))
	expect(root.size == dims, "real viewport " + str(dims))
	for b in hub._order:
		expect(frame.encloses(b.get_global_rect()) and hub._scroll.get_global_rect().encloses(b.get_global_rect()), "visible row "+str(b.get_meta("hub_id"))+" at "+str(dims))
		expect(b.size.y >= 44 and not b.text.is_empty(),"target size and label")
	expect(frame.encloses(hub._layout.get_child(-1).get_global_rect()),"navigation help visible "+str(hub._stage)+" "+str(dims)+" "+str(hub._layout.get_child(-1).get_global_rect()))

func settle() -> void:
	await process_frame
	await process_frame

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# Fresh private directory supplied by the harness (not a real player save).
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty():
		printerr("Pass a fresh empty temporary directory after --")
		quit(2)
		return
	path = args[0]
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/items/catalog_v1.json"))
	var opened := co.open_session(path,raw,"hub_check",[])
	if not opened.get("ok",false):
		printerr(opened)
		quit(1)
		return
	hub = Desk.instantiate()
	root.add_child(hub)
	hub.bind_session(co)
	hub.combat_requested.connect(func(t): tickets.append(t.duplicate(true)))
	for dims in [Vector2i(800,600),Vector2i(960,640)]: await fit(dims)
	var untouched := digest_dir(path)
	expect(focus_id()=="origin_counter","initial focus")
	pad(JOY_BUTTON_DPAD_DOWN)
	expect(focus_id()=="origin_trapper","gamepad D-pad switches focus")
	pad(JOY_BUTTON_A)
	expect(hub._selected=="trapper" and focus_id()=="origin_trapper","gamepad A selects locally")
	await settle()
	click("origin_counter")
	expect(hub._selected=="counter","pointer selects locally")
	key(KEY_DOWN)
	key(KEY_ENTER)
	expect(hub._selected=="trapper" and focus_id()=="origin_trapper","keyboard origin")
	hub.refresh()
	expect(digest_dir(path)==untouched and co.view()==opened,"browsing home never writes")
	await settle()
	click("launch")
	var s := co.view()
	if s.phase!="choose":
		printerr("launch failed: ",s)
		quit(1)
		return
	expect(s.archetype=="trapper" and s.loadout.equipped.is_empty() and s.loadout.rating==0 and s.owned.is_empty(),"safe zero-kit launch")
	expect(s.choices.size()==2 and hub._order.size()==2,"both exits projected")
	var ingress: Dictionary = s.choices[0]
	for n in s.choices:
		expect(hub._buttons["room_"+str(n.id)].text.contains(n.hint),"route hint for "+str(n.id))
	for dims in [Vector2i(800,600),Vector2i(960,640)]: await fit(dims)
	var old: Button = hub._buttons["room_"+str(ingress.id)]
	click("room_"+str(ingress.id))
	old.pressed.emit() # delayed click from previous tree must not dispatch.
	expect(co.view().phase=="battle" and tickets.is_empty(),"enter creates challenge, not a battle outcome")
	await settle()
	click("fight")
	var t: Dictionary = tickets.back()
	expect(t.keys().size()==5 and t.origin=="trapper" and t.encounter=="fixture" and t.challenge==co.view().challenge,"exact arena ticket")
	hub.request_combat()
	expect(tickets.size()==1,"double opening suppressed")
	var forged := t.duplicate()
	forged.challenge="forged"
	expect(not hub.submit_battle_replay(forged,[]).ok,"foreign ticket rejected")
	hub.cancel_combat(t)
	expect(focus_id()=="fight" and co.view().phase=="battle","cancel arena restores focus, no defeat")
	hub.request_combat()
	expect(not hub.submit_battle_replay(t,[]).ok and co.view().phase=="battle","incomplete replay never grants a result")
	hub.request_combat()
	hub.hide()
	expect(hub.submit_battle_replay(t,frames_for("trapper",true)).ok,"actual terminal trap replay accepted")
	hub.show()
	await settle()
	expect(focus_id()=="room_beacon" and co.view().last_battle=="victory", "show restores focus after hidden transition")
	click("room_beacon")
	s=co.view()
	expect(s.phase=="offer" and s.offers.size()==2 and s.owned.is_empty(),"offers are read-only")
	await settle()
	var selected: String=s.offers[1].instance_id
	untouched = digest_dir(path)
	click("item_"+selected)
	expect(focus_id()=="cancel","safe default in confirm")
	pad(JOY_BUTTON_B)
	expect(focus_id()=="item_"+selected and digest_dir(path)==untouched,"back returns to chosen reward without writing")
	await settle()
	click("item_"+selected)
	await settle()
	click("accept")
	s=co.view()
	expect(s.phase=="choose" and s.owned.size()==1 and s.owned.has(selected),"only authority commits chosen reward")
	for dims in [Vector2i(800,600),Vector2i(960,640)]: await fit(dims)
	expect(hub._buttons.has("room_lift") and hub._buttons.has("room_gate") and hub._order.size()==3,"extraction visible alongside risks")
	untouched=digest_dir(path)
	click("room_lift")
	key(KEY_ESCAPE)
	expect(focus_id()=="room_lift" and digest_dir(path)==untouched,"cancel evacuation restores focus and journal")
	await settle()
	click("room_lift")
	await settle()
	click("accept")
	expect(co.view().outcome=="evacuated" and hub._stage=="finished" and focus_id()=="camp","authoritative result & focus")
	await fit(Vector2i(800,600))
	untouched=digest_dir(path)
	click("camp")
	expect(hub._stage=="hub" and digest_dir(path)==untouched,"return to camp is not a second expedition")
	await settle()
	click("origin_counter")
	await settle()
	click("launch")
	s=co.view()
	expect(s.archetype=="counter" and s.loadout.equipped.is_empty() and s.loadout.rating==0 and s.owned.has(selected),"second origin uses no stored gear")
	await settle()
	click("room_"+str(s.choices[0].id))
	hub.request_combat()
	var death_ticket: Dictionary=tickets.back()
	expect(hub.submit_battle_replay(death_ticket,frames_for("counter",false)).ok and co.view().outcome=="dead" and hub._stage=="finished","real defeat shown with secured inventory")
	expect(co.view().owned.has(selected),"secured inventory remains after later loss")
	var reopened := Co.new()
	expect(reopened.open_session(path,raw,"hub_check",[]).get("outcome")=="dead","independent session verified persisted outcome")
	print("HUB ROUTE: ",checks," checks; ",failures," failed")
	quit(1 if failures else 0)
