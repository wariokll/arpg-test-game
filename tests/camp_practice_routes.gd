extends "./hub_route.gd"
## Real Host entry point: both lessons share one mount slot and preserve the
## exact camp button, visual preference and byte-identical gameplay record.
const Host:=preload("res://ui/expedition_host/host.gd")
const FAN:="fan_practice"
const GUARD:="early_response_practice"
var host: Node
func focus_using_pad(id: String) -> void:
	for i in hub._order.size()+1:
		if focus_id()==id: break
		pad(JOY_BUTTON_DPAD_DOWN)
	await settle()
	expect(focus_id()==id,"D-pad can focus "+id+" in the real camp")
func hold_practice(origin: String, previous: Control) -> void:
	expect(is_instance_valid(host._practice) and host._practice_source==origin,"only requested lesson mounted")
	expect(not hub.visible and not is_instance_valid(host.active_duel) and host.session.challenge_ticket().is_empty(),"lesson does not create an expedition battle")
	if is_instance_valid(previous):expect(previous!=host._practice,"each entry starts a fresh local attempt")
func unchanged(bytes: Dictionary, state: Dictionary) -> void:
	expect(digest_dir(path)==bytes,"gameplay files remain byte-for-byte")
	expect(host.session.view()==state and host.session.challenge_ticket().is_empty(),"authority and active ticket unchanged")
func returned_to(id: String) -> void:
	expect(not is_instance_valid(host._practice) and hub.visible and host._practice_source.is_empty(),"lesson closed, camp really visible")
	expect(focus_id()==id,"returns focus to exact launch button "+id)
func _run():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):quit(2);return
	path=args[0]
	root.content_scale_size=Vector2i.ZERO;root.size=Vector2i(800,600)
	host=Host.new();host.data_dir_override=path;root.add_child(host);await settle()
	hub=host.desk
	var bytes:=digest_dir(path)
	var state: Dictionary=host.session.view()
	var vp:=Rect2(Vector2.ZERO,Vector2(800,600))
	expect(hub._buttons.has(FAN) and hub._buttons.has(GUARD),"both lessons visible at the actual entry screen")
	var fan_index: int=hub._order.find(hub._buttons[FAN])
	expect(fan_index>=0 and hub._order[fan_index+1]==hub._buttons[GUARD],"lesson buttons are adjacent")
	for id in [FAN,GUARD]:
		var tile: Button=hub._buttons[id]
		expect(vp.encloses(tile.get_global_rect()) and tile.size.y>=44,"800×600 action target and font area fit "+id)
	click("visual_effects");await settle()
	expect(host.visual_effects.reduced,"real camp setting enabled before either lesson")

	await focus_using_pad(FAN);pad(JOY_BUTTON_A);await settle()
	hold_practice(FAN,null)
	var fan: Control=host._practice
	expect(fan.arena._reduced_effects and fan.lesson=="center","fan inherits reduced FX and starts outside any run")
	host._open_practice(GUARD)
	expect(host._practice==fan,"second simultaneously requested scene is rejected")
	host._close_practice(hub)
	expect(host._practice==fan,"other control cannot send a stale close")
	key(KEY_ESCAPE);await settle();returned_to(FAN);unchanged(bytes,state)

	await focus_using_pad(GUARD);pad(JOY_BUTTON_A);await settle()
	hold_practice(GUARD,null)
	var guard: Control=host._practice
	expect(guard.arena._reduced_effects and guard.exit_button.text=="В лагерь","guard inherits reduced FX with an explicit camp return")
	expect(vp.encloses(guard.start_button.get_global_rect()) and vp.encloses(guard.exit_button.get_global_rect()),"guard scene controls fit at 800×600")
	pad(JOY_BUTTON_A);await settle()
	expect(guard.stage=="guard" and guard.snapshot.tick==28,"button reaches the actual early response lesson")
	pad(JOY_BUTTON_X)
	expect(guard.stage=="answer" and guard.parry_event.tick==29,"real manual parry occurs only in the mounted lesson")
	pad(JOY_BUTTON_BACK);await settle();returned_to(GUARD);unchanged(bytes,state)

	click(GUARD);await settle();hold_practice(GUARD,null)
	guard=host._practice
	key(KEY_ENTER);await settle()
	expect(guard.stage=="guard","keyboard starts the pointer-opened lesson")
	key(KEY_ESCAPE);await settle();returned_to(GUARD);unchanged(bytes,state)

	host._open_practice("res://main.tscn")
	expect(not is_instance_valid(host._practice),"unknown lesson ID cannot select a scene or bypass the allowlist")
	click("launch");await settle()
	expect(hub._stage=="choose" and not hub._buttons.has(FAN) and not hub._buttons.has(GUARD),"no drill controls en route")
	host._open_practice(FAN)
	expect(not is_instance_valid(host._practice),"shared route rejects attempts outside the camp")
	var route: Dictionary=host.session.view()
	await settle();click("room_"+str(route.choices[0].id));await settle();click("fight")
	var duel: Control=host.active_duel
	if not is_instance_valid(duel):expect(false,"live battle still opens");quit(1);return
	duel.set_physics_process(false)
	var exact: Dictionary=duel.snapshot.duplicate(true)
	var live_ticket: Dictionary=host.session.challenge_ticket().duplicate(true)
	var live_bytes:=digest_dir(path)
	host._open_practice(GUARD)
	expect(host.active_duel==duel and not is_instance_valid(host._practice) and duel.snapshot==exact
		and host.session.challenge_ticket()==live_ticket and digest_dir(path)==live_bytes,"rejected lesson never changes live battle, ticker, ticket or journal")
	print("CAMP PRACTICE checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
