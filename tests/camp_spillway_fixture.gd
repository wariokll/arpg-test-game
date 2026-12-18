extends "./campaign_launcher.gd"
const ID:="spillway_practice"
const Normal=preload("res://ui/expedition_host/host.gd")
func jp(button:JoyButton,device:int)->void:
	send_pad(button,true,device)
	send_pad(button,false,device)
func click_node(b:Button)->void:
	for down:bool in [true,false]:
		var e:=InputEventMouseButton.new()
		e.pressed=down
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=b.get_global_rect().get_center()
		e.global_position=e.position
		root.push_input(e,true)
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	var home:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if args.size()!=1 or not args[0].is_absolute_path() or not args[0].simplify_path().get_file().begins_with("dot-spill-ordinary.") or not home.get_file().begins_with("campaign-proof.") or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty() or not DirAccess.get_directories_at(args[0]).is_empty():
		quit(2)
		return
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	if not user.begins_with(home+"/"):quit(2);return
	ordinary=user.path_join("expedition_v2")
	campaign_parent=user.path_join(Launch.CAMPAIGN_HOME)
	campaign=campaign_parent.path_join(Launch.CAMPAIGN_ID)
	var ob:=tree(ordinary)
	var saved:=tree(campaign)
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	mount()
	if not check(has_menu(["Обычный профиль","Продолжить экспедицию"]),"real launcher"):quit(1);return
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	await process_frame
	await process_frame
	var desk:Control=host.desk
	var snapshot:Dictionary=host.session.view()
	var active_ticket:Dictionary=host.session.challenge_ticket()
	if not check(is_instance_valid(desk) and snapshot.phase=="finished","real finished campaign"):quit(1);return
	press("camp")
	await process_frame
	await process_frame
	var tile:Button=desk._buttons.get(ID)
	if not check(is_instance_valid(tile) and desk._stage=="hub","opt-in row in 800 camp"):quit(1);return
	tile.grab_focus()
	await process_frame
	check(desk._scroll.get_global_rect().encloses(tile.get_global_rect()),"focus scrolls row fully into view")
	send_pad(JOY_BUTTON_A,true,6)
	check(not is_instance_valid(host._practice),"opening A press cannot start a turn")
	send_pad(JOY_BUTTON_A,false,6)
	await process_frame
	await process_frame
	var q:Control=host._practice
	if not check(is_instance_valid(q) and q._seat==6 and q.paint_state().tick==0 and q.accepted_frames().is_empty(),"released pad6 seats but does not start"):quit(1);return
	q.manual=true
	host._open_practice(ID)
	host._close_practice(desk)
	check(host._practice==q,"duplicate mount and stale close refused")
	jp(JOY_BUTTON_A,0);jp(JOY_BUTTON_BACK,0)
	send_pad(JOY_BUTTON_A,true,6)
	send_key(KEY_ENTER,false)
	send_pad(JOY_BUTTON_A,false,0)
	check(not q.begun,"only matching release may start")
	q.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	q.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	send_pad(JOY_BUTTON_A,false,6)
	check(not q.begun and not q.step(),"start pair invalidated on blur")
	jp(JOY_BUTTON_A,6)
	check(q.begun and q.accepted_frames().is_empty(),"fresh A starts before first tick")
	send_pad(JOY_BUTTON_DPAD_DOWN,true,6)
	var all_frames:=true
	for t:int in range(1,57):
		if t==6:
			send_pad(JOY_BUTTON_DPAD_DOWN,false,6)
			send_pad(JOY_BUTTON_DPAD_RIGHT,true,6)
		if t==53:
			send_pad(JOY_BUTTON_DPAD_RIGHT,false,6)
			send_pad(JOY_BUTTON_DPAD_UP,true,6)
		all_frames=q.step() and all_frames
	send_pad(JOY_BUTTON_DPAD_UP,false,6)
	check(all_frames and q.paint_state().tick==56 and q.paint_state().result=="crossed" and q.paint_state().hp==12,"real seated pad completes safe bank")
	jp(JOY_BUTTON_BACK,6)
	await process_frame
	check(not is_instance_valid(host._practice) and root.gui_get_focus_owner()==tile and tree(campaign)==saved,"pad goes back to same row, no writes")
	root.size=Vector2i(1280,720)
	await process_frame
	desk._scroll.ensure_control_visible(tile)
	await process_frame
	click_node(tile)
	await process_frame
	await process_frame
	q=host._practice
	if not check(is_instance_valid(q) and q._seat==-1 and q.paint_state().tick==0 and root.get_visible_rect().encloses(q._camp_exit.get_global_rect()),"pointer opens fresh room with accessible exit"):quit(1);return
	q.manual=true
	jp(JOY_BUTTON_A,6);jp(JOY_BUTTON_BACK,6)
	check(not q.begun and host._practice==q,"pad unbound on pointer entry")
	keyboard(KEY_ENTER)
	send_key(KEY_D,true)
	all_frames=true
	for t:int in range(1,40):
		if t==24:send_key(KEY_SPACE,true)
		if t==25:send_key(KEY_SPACE,false)
		all_frames=q.step() and all_frames
	send_key(KEY_D,false)
	check(all_frames and q.paint_state().tick==39 and q.paint_state().result=="crossed" and q.paint_state().hp==12,"real keyboard timed dash")
	click_node(q._camp_exit)
	await process_frame
	check(not is_instance_valid(host._practice) and root.gui_get_focus_owner()==tile,"pointer Back returns exact camp row")
	check(host.session.view()==snapshot and host.session.challenge_ticket()==active_ticket and tree(campaign)==saved and tree(ordinary)==ob,"no loot, no persistent changes")
	discard_host()
	mount()
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	await process_frame
	check(is_instance_valid(host.desk) and host.session.view()==snapshot and tree(campaign)==saved,"old saved campaign opens again, byte exact")
	discard_host()
	var n:=Normal.new()
	n.data_dir_override=OS.get_cmdline_user_args()[0]
	root.add_child(n)
	await process_frame
	var n_before:Dictionary=n.session.view()
	var n_bytes:=tree(n.data_dir_override)
	if not is_instance_valid(n.desk):
		for l:Label in n.find_children("*","Label",true,false):printerr(l.text)
		quit(20);return
	var normal_tile:Button=n.desk._buttons.get(ID)
	if not check(normal_tile!=null and n_before.phase=="hub","ordinary clean profile offers voluntary practice"):quit(1);return
	normal_tile.grab_focus()
	keyboard(KEY_ENTER)
	await process_frame
	await process_frame
	var nr:Control=n._practice
	if not check(is_instance_valid(nr) and nr.paint_state().tick==0 and not nr.begun and nr._seat==-1,"opening Enter did not take a turn"):quit(1);return
	keyboard(KEY_ESCAPE)
	await process_frame
	check(not is_instance_valid(n._practice) and root.gui_get_focus_owner()==normal_tile and tree(n.data_dir_override)==n_bytes and n.session.view()==n_before,"ordinary profile and focus unchanged")
	n.free()
	print("CAMP SPILLWAY checks=",checks," failures=",failures)
	quit(int(failures!=0))
