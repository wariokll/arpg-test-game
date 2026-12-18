extends "./campaign_launcher.gd"
const ID:="quiet_excavation_practice"
const Normal=preload("res://ui/expedition_host/host.gd")
func jp(button:JoyButton,device:int)->void:
	send_pad(button,true,device)
	send_pad(button,false,device)
func choose(room:Control,k:String,dev:int)->void:
	var v:Dictionary=room.view()
	var index:=-1
	for i:int in range(v.actions.size()):
		if v.actions[i].key==k:index=i
	if index<0:
		check(false,"action present: "+k)
		return
	for i:int in range(posmod(index-v.selection,v.actions.size())):
		if dev<0:keyboard(KEY_DOWN)
		else:jp(JOY_BUTTON_DPAD_DOWN,dev)
	check(room.view().t==v.t and room.view().actions[room.view().selection].key==k,"same tick before action "+k)
	if dev<0:keyboard(KEY_ENTER)
	else:jp(JOY_BUTTON_A,dev)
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
	if args.size()!=1 or not args[0].is_absolute_path() or not args[0].simplify_path().get_file().begins_with("dot-quiet-ordinary.") or not home.get_file().begins_with("campaign-proof.") or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty() or not DirAccess.get_directories_at(args[0]).is_empty():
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
	if not check(is_instance_valid(tile) and desk._stage=="hub" and root.get_visible_rect().encloses(tile.get_global_rect()),"opt-in button in 800 camp"):quit(1);return
	tile.grab_focus()
	send_pad(JOY_BUTTON_A,true,6)
	check(not is_instance_valid(host._practice),"opening A press cannot start a turn")
	send_pad(JOY_BUTTON_A,false,6)
	await process_frame
	await process_frame
	var q:Control=host._practice
	if not check(is_instance_valid(q) and q._seat==6 and q.view().t==0 and q.audit_packet().frames.is_empty(),"released pad6 maps to untouched attempt"):quit(1);return
	host._open_practice(ID)
	host._close_practice(desk)
	check(host._practice==q,"duplicate mount and stale close refused")
	jp(JOY_BUTTON_A,0);jp(JOY_BUTTON_DPAD_DOWN,0);jp(JOY_BUTTON_B,0)
	check(q.view().t==0 and q.view().selection==0 and host._practice==q,"foreign device does not step, select or close")
	for k:String in ["anchor:","drop:","take:cache_crate","return:","walk:exit","exit:cache_crate"]:choose(q,k,6)
	check(q.view().t==6 and q.verified_result().ok and q.view().canvas.hp==12 and not q.view().canvas.gate,"pad route finished locally")
	jp(JOY_BUTTON_B,6)
	await process_frame
	check(not is_instance_valid(host._practice) and root.gui_get_focus_owner()==tile and tree(campaign)==saved,"pad closes to same focus without save writes")
	root.size=Vector2i(1280,720)
	await process_frame
	click_node(tile)
	await process_frame
	await process_frame
	q=host._practice
	if not check(is_instance_valid(q) and q._seat==-1 and q.view().t==0 and root.get_visible_rect().encloses(q._camp_exit.get_global_rect()),"pointer opens a new untouched practice"):quit(1);return
	jp(JOY_BUTTON_A,6);jp(JOY_BUTTON_B,6)
	check(q.view().t==0 and host._practice==q,"pad unbound on pointer entry")
	for k:String in ["wait:","drop:","take:cache_crate","walk:lift_base","lift:","walk:cover_e","walk:cover_w","walk:exit","exit:cache_crate"]:choose(q,k,-1)
	check(q.view().t==9 and q.verified_result().ok and q.view().canvas.hp==12 and q.view().canvas.gate,"keyboard route finished locally")
	click_node(q._camp_exit)
	await process_frame
	check(not is_instance_valid(host._practice) and root.gui_get_focus_owner()==tile,"visible pointer Back returned exact camp focus")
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
	if not check(is_instance_valid(nr) and nr.view().t==0 and nr._seat==-1,"opening Enter did not take a turn"):quit(1);return
	keyboard(KEY_ESCAPE)
	await process_frame
	check(not is_instance_valid(n._practice) and root.gui_get_focus_owner()==normal_tile and tree(n.data_dir_override)==n_bytes and n.session.view()==n_before,"ordinary profile and focus unchanged")
	n.free()
	print("CAMP QUIET checks=",checks," failures=",failures)
	quit(int(failures!=0))
