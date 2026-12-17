extends "./hub_route.gd"
## Real synthetic pointer/key/pad input. Inspect only the sandbox's own file inventory.
const E:=preload("res://training/early_response/drill.tscn")
const Rules:=preload("res://core/combat/signature_rules.gd")
var d: Control
var requested_close:=false
func mouse(point: Vector2) -> void:
	var ev:=InputEventMouseMotion.new()
	ev.position=d.arena.get_global_transform_with_canvas()*d.arena.screen_point(point)
	ev.global_position=ev.position
	root.push_input(ev,true)
func stick(x: float, y: float)->void:
	for setting in [[JOY_AXIS_RIGHT_X,x],[JOY_AXIS_RIGHT_Y,y]]:
		var ev:=InputEventJoypadMotion.new()
		ev.axis=setting[0];ev.axis_value=setting[1]
		root.push_input(ev,true)
func click_button(b: Button)->void:
	for down in [true,false]:
		var ev:=InputEventMouseButton.new()
		ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down
		ev.position=b.get_global_rect().get_center();ev.global_position=ev.position
		root.push_input(ev,true)
func _run():
	var sandbox:=OS.get_environment("ARPG_PRACTICE_TEST_ROOT").replace("\\","/").trim_suffix("/")
	var current:=ProjectSettings.globalize_path("user://").replace("\\","/").trim_suffix("/")
	if sandbox.is_empty() or not current.to_lower().begins_with(sandbox.to_lower()+"/") or not DirAccess.dir_exists_absolute(current):
		printerr("No explicitly isolated app-user-data directory");quit(2);return
	var before:=digest_dir(current)
	root.content_scale_size=Vector2i.ZERO;root.size=Vector2i(800,600)
	d=E.instantiate();d.close_requested.connect(func(): requested_close=true)
	root.add_child(d);await settle()
	expect(d.stage=="menu" and root.gui_get_focus_owner()==d.start_button,"standalone lesson starts on menu and a safe focus")
	pad(JOY_BUTTON_DPAD_DOWN)
	expect(root.gui_get_focus_owner()==d.exit_button,"exit is reachable without a mouse")
	pad(JOY_BUTTON_DPAD_UP);pad(JOY_BUTTON_A);await settle()
	if d.stage!="guard":
		expect(false,"A opens real exercise");quit(1);return
	var hazard:=Combat.hazard(d.snapshot)
	expect(hazard.get("behavior")=="lunge" and hazard.from_tick==29 and d.snapshot.tick==28,"unmodified Core committed vertical lunge on tick 29")
	expect(d.frames.size()==28 and d.frames.all(func(f):return f.action_bits==0),"preparation steps never send a parry or attack")
	key(KEY_F);await settle()
	expect(d.snapshot.tick==28 and d.parry_event.is_empty() and d.response_event.is_empty(),"attack before guard cannot pretend to parry")
	key(KEY_Q);await settle()
	expect(d.stage=="answer" and d.parry_event.kind=="parry" and d.parry_event.tick==29 and d.window_until==38,"actual guard input and exclusive nine-tick counter window")
	expect(root.gui_get_focus_owner()==d.arena,"the controller's primary action goes to aim and strike")
	expect(d.copy.text.contains("не универсальный тайминг") and d.copy.text.contains("выбираешь сам"),"open state is not a prescribed frame or automatic aiming")
	var history: Dictionary=d.snapshot.duplicate(true)
	key(KEY_F);await settle()
	expect(d.snapshot==history and d.response_event.is_empty() and d.status.text.contains("Сначала"),"no directional input cannot auto-attack")
	await settle()
	expect(d.snapshot==history and d.help.text.contains("только в упражнении"),"time is explicitly paused only for training")
	mouse(d.REFERENCE);key(KEY_F)
	expect(d.response_event.kind=="damage" and d.response_event.tick==30 and d.response_event.amount==6
		and Rules.COUNTER in d.response_event.tags and d.snapshot.enemy_hp==24 and d.result=="импульс попал","early manual pointer hit, real signature damage")
	var at_early: Vector2i=d.observed_target
	expect(at_early==Vector2i(99,-17),"early target on original axis")

	await settle();click_button(d.retry_button);await settle()
	pad(JOY_BUTTON_X)
	pad(JOY_BUTTON_DPAD_DOWN)
	expect(root.gui_get_focus_owner()==d.wait_button,"wait is focusable and visible")
	pad(JOY_BUTTON_A)
	expect(d.stage=="answer" and d.waited==2 and d.response_event.is_empty() and d.snapshot.tick==31
		and d.frames.back().action_bits==0 and d.frames[-2].action_bits==0,"explicit wait sends only two idle frames")
	pad(JOY_BUTTON_DPAD_UP)
	expect(root.gui_get_focus_owner()==d.arena,"pad returns to aiming from wait")
	stick(1.0,0.0);pad(JOY_BUTTON_A)
	expect(d.response_event.kind=="miss" and d.response_event.tick==32 and d.response_event.tick<d.window_until
		and Rules.COUNTER in d.response_event.tags and d.snapshot.enemy_hp==30 and d.result=="потеря оси","late same heading misses a still-open window")
	var at_late: Vector2i=d.observed_target
	expect(at_late==Vector2i(99,79) and at_late.length_squared()<Combat.MELEE_REACH*Combat.MELEE_REACH,
		"shifted target is still close; this is geometry, not an expired window or longer range")
	expect(d.frames.back().aim_x==1 and d.frames.back().aim_y==0 and d.status.text.contains("с исходной оси"),"player sees why unchanged aim lost")

	await settle();click_button(d.retry_button);await settle()
	pad(JOY_BUTTON_X);pad(JOY_BUTTON_RIGHT_SHOULDER);stick(1.0,1.0);pad(JOY_BUTTON_A)
	expect(d.response_event.kind=="damage" and d.response_event.tick==32 and d.observed_target==at_late
		and d.frames.back().aim_y==1 and d.snapshot.enemy_hp==24,"late manually readjusted aim hits at same tick")

	await settle();click_button(d.compare_button);await settle()
	key(KEY_Q);key(KEY_T);mouse(d.REFERENCE);key(KEY_F)
	expect(d.neutral and d.response_event.kind=="damage" and d.response_event.tick==32 and d.observed_target==at_late
		and Rules.COUNTER not in d.response_event.tags and d.result=="обычное попадание","ordinary wide riposte hits where unchanged narrow one missed")
	await settle();click_button(d.retry_button);await settle()
	key(KEY_Q)
	for i in 4:key(KEY_T)
	expect(d.result=="истекло" and d.response_event.is_empty() and d.snapshot.tick+1==d.window_until,"expiry is a separate outcome with no synthetic attack")

	for screen in [Vector2i(800,600),Vector2i(960,640),Vector2i(1440,810)]:
		root.size=screen;await settle()
		var rect:=Rect2(Vector2.ZERO,Vector2(screen))
		expect(rect.encloses(d.status.get_global_rect()) and rect.encloses(d.exit_button.get_global_rect())
			and d.arena.size.y>screen.y*0.60,"clear arena and rediscoverable exit at "+str(screen))
	pad(JOY_BUTTON_BACK);await settle()
	expect(d.stage=="menu" and root.gui_get_focus_owner()==d.start_button and not requested_close,"one Back returns to the local start and restores focus")
	pad(JOY_BUTTON_BACK);await settle()
	expect(requested_close,"second Back requests an ordinary close")
	var after:=digest_dir(current)
	if after!=before: print("engine app-data before: ",before," after: ",after)
	expect(after==before and not DirAccess.dir_exists_absolute("user://expedition_v2"),"no test, gameplay, or preference file is touched")
	d.queue_free();await settle()
	print("EARLY RESPONSE checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
