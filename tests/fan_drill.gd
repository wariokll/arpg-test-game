extends "./hub_route.gd"
## Playing the scene, using both live device adapters, cannot issue receipts.
const Host:=preload("res://ui/expedition_host/host.gd")
const DrillScene:=preload("res://training/fan_drill/drill.tscn")
var drill: Control
func aim_mouse(direction: Vector2):
	var e:=InputEventMouseMotion.new()
	e.position=drill.arena.get_global_transform_with_canvas()*drill.arena.screen_point(direction)
	e.global_position=e.position
	root.push_input(e,true)
func aim_pad(x: float, y: float):
	for pair in [[JOY_AXIS_RIGHT_X,x],[JOY_AXIS_RIGHT_Y,y]]:
		var e:=InputEventJoypadMotion.new()
		e.axis=pair[0];e.axis_value=pair[1];root.push_input(e,true)
func press_button(b: Button):
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=b.get_global_rect().get_center()
	e.global_position=e.position
	e.pressed=true;root.push_input(e,true)
	e.pressed=false;root.push_input(e,true)
func watch():
	for i in 36:drill.advance_lesson(drill.DT/drill.PLAYBACK+0.00001)
	await settle()
func _run():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):quit(2);return
	root.content_scale_size=Vector2i.ZERO;root.size=Vector2i(800,600)
	var host:=Host.new();host.data_dir_override=args[0];root.add_child(host);await settle()
	hub=host.desk
	var before:=digest_dir(args[0])
	var authority: Dictionary=host.session.view()
	for i in hub._order.size():
		if focus_id()=="fan_practice":break
		pad(JOY_BUTTON_DPAD_DOWN)
	await settle()
	expect(focus_id()=="fan_practice","camp's optional training works by controller focus")
	pad(JOY_BUTTON_A)
	await settle()
	drill=host._practice
	if not is_instance_valid(drill):expect(false,"open training");quit(1);return
	drill.set_physics_process(false)
	expect(not hub.visible and not is_instance_valid(host.active_duel) and host.session.challenge_ticket().is_empty(),"training cannot be a battle ticket")
	expect(drill.stage=="aim" and drill.snapshot.tick==0,"waits for the player")
	key(KEY_E)
	expect(drill.snapshot.tick==0 and drill.result_label.text.contains("Сначала"),"no input aim cannot auto-place")
	aim_mouse(Vector2(-268,0));key(KEY_E)
	expect(drill.observed.placed.heading_x==-1,"actual wrong mouse aim arrives unchanged")
	await watch()
	expect(drill.result=="другое направление" and not drill.next_button.visible,"wrong direction is reported, not silently corrected")
	press_button(drill.retry_button);await settle()
	aim_mouse(drill.AIM_TIP);key(KEY_E)
	expect(drill.snapshot.tick==1 and drill.observed.placed.heading_x==1 and drill.observed.placed.heading_y==0,"actual mouse places toward the lesson arrow")
	await watch()
	expect(drill.result=="пустой центр" and drill.observed.center>drill.observed.armed and drill.snapshot.enemy_hp==12 and drill.last_event.is_empty(),"armed mine truly misses the center")
	expect(drill.next_button.visible and drill.result_label.text.contains("между"),"clear reason plus advance")

	press_button(drill.next_button);await settle()
	aim_pad(1.0,0.0);pad(JOY_BUTTON_Y)
	expect(drill.observed.placed.heading_x==1 and drill.observed.placed.heading_y==0,"the player's actual right stick sets the second aim")
	await watch()
	expect(drill.result=="боковое попадание" and drill.last_event.source==Combat.MINE and drill.last_event.amount==6
		and drill.last_event.tick>drill.observed.armed and drill.snapshot.enemy_hp==6,"real later side contact produces mission-free mine damage")
	expect(drill.result_label.text.contains("выманивай") and not drill.result_label.text.contains("урон повышен"),"explains what to do, not a fictional bonus")

	press_button(drill.early_button);await settle()
	aim_pad(1.0,0.0);pad(JOY_BUTTON_Y)
	await watch()
	expect(drill.result=="слишком рано" and drill.observed.early<=drill.observed.armed and not drill.observed.has("center")
		and drill.last_event.is_empty() and drill.snapshot.enemy_hp==12,"real side overlap while unarmed remains a miss")
	expect(drill.result_label.text.contains("до взвода"),"timing failure is distinguished from the center gap")
	for size in [Vector2i(800,600),Vector2i(960,640),Vector2i(1440,810)]:
		root.size=size;await settle()
		var rect:=Rect2(Vector2.ZERO,Vector2(size))
		expect(rect.encloses(drill.arena.get_global_rect()) and drill.arena.size.y>size.y*0.55,"battlefield is usable at "+str(size))
		expect(rect.encloses(drill.result_label.get_global_rect()) and rect.encloses(drill.exit_button.get_global_rect()),"result and exit are not clipped at "+str(size))
	pad(JOY_BUTTON_BACK);await settle()
	expect(not is_instance_valid(host._practice) and hub.visible and host.session.view()==authority and host.session.challenge_ticket().is_empty(),"Back returns directly to unchanged camp authority")
	expect(focus_id()=="fan_practice" and digest_dir(args[0])==before,"same focus and every campaign file byte-for-byte")
	drill=DrillScene.instantiate();root.add_child(drill);await settle()
	expect(drill.lesson=="center" and drill.snapshot.tick==0,"standalone entry works without a host")
	drill.queue_free();host.queue_free();await settle()
	print("FAN DRILL checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
