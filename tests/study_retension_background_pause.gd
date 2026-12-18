extends "./study_retension_focus_hygiene.gd"
## Same real Camp and private room; hold an actual focus OUT until all probes finish.
func _background(pad:bool,release_outside:bool)->Dictionary:
	if not _open(pad):return {}
	axis(JOY_AXIS_RIGHT_X,1)
	axis(JOY_AXIS_RIGHT_Y,1)
	for t:int in range(1,11):
		if t==1:press_pad(JOY_BUTTON_Y)
		elif t==2:axis(JOY_AXIS_LEFT_X,1)
		elif t==9:
			axis(JOY_AXIS_LEFT_X,0)
			_raw(pad,true)
		var f:=_step(pad)
		if not yes(f.state.combat.tick==t,"room keeps opening ticks"):return {}
		if t==1 and not yes(f.input.action_bits==C.PLACE and f.state.mine.x==91 and f.state.mine.y==91 and f.state.mine.expires_tick==131,"ordinary placement"):return {}
		if t==9 and not yes(f.state.held and f.state.remaining==1,"t9 owns physical hold but cannot spend"):return {}
		if t==10 and not yes(f.input.action_bits==0 and not f.state.held and f.state.combat.x==168,"t10 neutral clears wire latch only"):return {}
	if pad:press_pad(JOY_BUTTON_START)
	else:press_key(KEY_T)
	if not yes(host._room.observation().running,"clock really running before focus loss"):return {}
	var room:Control=host._room
	room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var stopped:Dictionary=room.observation()
	if not yes(not stopped.running and stopped.state.combat.tick==10 and room._special.size()==1,"OUT pauses while retaining gesture"):return {}
	press_pad(JOY_BUTTON_LEFT_SHOULDER)
	press_key(KEY_N)
	press_key(KEY_ENTER)
	print("OUT-ONLY step tick=",room.observation().state.combat.tick," charge=",room.observation().state.remaining)
	if not yes(room.observation()==stopped,"OUT-ONLY ignored step; no simulated tick"):return {}
	press_pad(JOY_BUTTON_START)
	press_key(KEY_T)
	room._back_button.pressed.emit()
	room._play_button.pressed.emit()
	room._step_button.pressed.emit()
	if not yes(room==host._room and room.observation()==stopped,"OUT-ONLY ignores start and direct UI signals"):return {}
	_raw(pad,false,1)
	if not pad:_raw(false,false,0,true)
	_raw(pad,true)
	_raw(not pad,true)
	_raw(not pad,false)
	if not yes(room._special.size()==1,"foreign/duplicate never queues; other background gesture releases inertly"):return {}
	if release_outside:
		_raw(pad,false)
		if not yes(room._special.is_empty() and room.observation()==stopped,"matching OUT release unlatches only"):return {}
		_raw(pad,true)
		if not yes(room._special.size()==1 and not room._queued,"fresh background down is quarantined, not queued"):return {}
	var held_right:=InputEventKey.new()
	held_right.physical_keycode=KEY_D
	held_right.pressed=true
	root.push_input(held_right,true)
	axis(JOY_AXIS_LEFT_X,1)
	axis(JOY_AXIS_RIGHT_Y,-1)
	await physics_frame
	await physics_frame
	if not yes(room.observation()==stopped and room._clock==0.0 and not room._queued,"OUT-ONLY no deferred walk/aim/command/tick"):return {}
	room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	if not yes(not room.observation().running and ("Отпустите C/RB" in room._event_label.text),"IN never auto-runs; hint for held or new background down"):return {}
	_raw(pad,false,1)
	_raw(not pad,false)
	if not pad:_raw(false,false,0,true)
	_raw(pad,true)
	if not yes(not room._queued and "Отпустите C/RB" in room._event_label.text,"duplicate cannot spend or hide hint"):return {}
	var neutral:=_step(pad)
	if not yes(neutral.state.combat.tick==11 and neutral.input.action_bits==0 and neutral.input.move_x==0 and neutral.input.aim_y==0 and neutral.state.combat.x==168 and neutral.state.remaining==1,"t11 stays neutral"):return {}
	held_right.pressed=false
	root.push_input(held_right,true)
	_raw(pad,false)
	if not yes(not ("Отпустите C/RB" in room._event_label.text),"matching release clears hint rather than spending on release"):return {}
	_raw(pad,true)
	var moved:=_step(pad)
	if not yes(moved.state.combat.tick==12 and moved.input.action_bits==Study.RETENSION and moved.state.remaining==0 and moved.state.mine.x==129 and moved.state.mine.y==45 and moved.state.mine.expires_tick==131,"fresh t12 real transfer, still original expiry"):return {}
	var hit:=false
	for t:int in range(13,33):
		if t==13:axis(JOY_AXIS_LEFT_X,-1)
		elif t==20:
			axis(JOY_AXIS_LEFT_X,0)
			_raw(pad,false)
		var f:=_step(pad)
		if t==13 and not yes(f.input.move_x==-1 and f.state.combat.x==144,"ordinary walking resumes exactly"):return {}
		if t==32:hit=_damage(f.events,6) and f.state.combat.enemy_hp==24
	if not yes(hit,"t32 actual damage from resumed gesture") or not await _close(pad):return {}
	return {"neutral":neutral.input,"fresh":moved.input,"outside_release":release_outside,"hit":hit}

func _main()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=1 or not DirAccess.dir_exists_absolute(argv[0]) or not DirAccess.get_files_at(argv[0]).is_empty() or not DirAccess.get_directories_at(argv[0]).is_empty():quit(2);return
	root.gui_disable_input=false
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	if not await _early_and_camp(argv[0].path_join("camp")):quit(1);return
	var cases:={}
	for pad:bool in [false,true]:
		for released:bool in [false,true]:
			var r:=await _background(pad,released)
			if r.is_empty():quit(1);return
			cases[("pad" if pad else "keyboard")+str(released)]=r
	if not _receipt(argv[0],{"cases":cases,"checks":checks,"failed":failed,"camp_tip":accepted.tip,"persisted":false}):quit(1);return
	print("RETENSION BACKGROUND PASS checks=",checks," failures=",failed," ephemeral_arenas=",attempts)
	host.free()
	quit(int(failed!=0))
