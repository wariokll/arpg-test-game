extends "./study_retension_private_room.gd"
## Focus notifications and genuine viewport inputs against a real opted-in room.

func _raw(pad:bool,down:bool,device:=0,echo:=false)->void:
	if pad:
		var b:=InputEventJoypadButton.new()
		b.button_index=JOY_BUTTON_RIGHT_SHOULDER
		b.device=device
		b.pressed=down
		root.push_input(b,true)
	else:
		var k:=InputEventKey.new()
		k.physical_keycode=KEY_C
		k.keycode=KEY_C
		k.device=device
		k.pressed=down
		k.echo=echo
		root.push_input(k,true)

func _blur()->void:
	host._room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	host._room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)

func _blur_tape(pad:bool,resume_play:bool,mode:String)->Dictionary:
	if not _open(pad):return {}
	var rows:Array=[]
	var frames:Array=[]
	var duplicate_tick:=11 if mode=="after_t10" else 10
	var fresh_tick:=duplicate_tick+1
	axis(JOY_AXIS_RIGHT_X,1)
	axis(JOY_AXIS_RIGHT_Y,1)
	for t:int in range(1,36):
		if t==1:press_pad(JOY_BUTTON_Y)
		elif t==2:axis(JOY_AXIS_LEFT_X,1)
		elif t==9:
			axis(JOY_AXIS_LEFT_X,0)
			_raw(pad,true) # Physical C/RB stays down across the blur.
			if not yes(host._room._event_label.text.begins_with("Нажатие назначено"),
				"real C/RB sets pending action before any native tick"):return {}
			if mode=="queued":_blur()
		elif t==duplicate_tick:
			if mode!="queued":_blur()
			_raw(pad,false,1) # Same control name on a foreign device.
			_raw(not pad,false) # Other binding does not release this physical identity.
			if not pad:_raw(false,false,0,true) # Keyboard echo cannot release either.
			_raw(pad,true) # Duplicate unmarked down, still no genuine release.
		elif t==fresh_tick:
			_raw(pad,false) # Only matching real release unblocks.
			if resume_play:_raw(pad,true)
		elif t==fresh_tick+1:
			if resume_play:_raw(pad,true) # No repeat after the single accepted native input.
			axis(JOY_AXIS_LEFT_X,-1)
		elif t==fresh_tick+8:
			axis(JOY_AXIS_LEFT_X,0)
			if resume_play:_raw(pad,false)
		var proof:=_step(pad)
		var b:Dictionary=proof.state.combat
		if not yes(b.tick==t,"private clock advances one exact tick through controlled input"):return {}
		if t==9:
			if not yes(proof.state.remaining==1 and proof.state.mine.armed_tick==9 and proof.state.mine.x==91 \
				and proof.state.mine.y==91 and (proof.input.action_bits==0 if mode=="queued" else
				(proof.input.action_bits==Study.RETENSION and proof.study.preview.reason=="mine_not_live")),
				"pending is discarded on blur, or original t9 command genuinely refused while arming"):
				return {}
		elif t==10 and mode=="after_t10":
			if not yes(proof.input.action_bits==0 and not proof.state.held and proof.state.remaining==1,
				"neutral t10 clears the study wire-held latch while the physical control is still down"):
				return {}
		elif t==duplicate_tick:
			print("RETENSION BLUR ",mode," device=", "pad" if pad else "keyboard"," t=",t,
				" bits=",proof.input.action_bits," remaining=",proof.state.remaining," mine=",proof.state.mine.x,",",proof.state.mine.y)
			if not yes(proof.input.action_bits==0 and proof.state.remaining==1 and proof.study.is_empty() \
				and b.x==168 and proof.state.mine.x==91 and proof.state.mine.y==91 and not proof.render.has("movement"),
				"BLUR: foreign up, other binding up, echo and duplicate down cannot schedule, move or spend"):
				return {}
		elif t==fresh_tick:
			if resume_play:
				if not yes(proof.input.action_bits==Study.RETENSION and proof.state.remaining==0 and proof.study.status=="rearmed" \
					and proof.state.mine.x==129 and proof.state.mine.y==45 and proof.state.mine.armed_tick==fresh_tick+8 \
					and proof.state.mine.expires_tick==131,
					"matching release plus fresh real C/RB accepts actual transfer from the original position"):
					return {}
			elif not yes(proof.input.action_bits==0 and proof.state.remaining==1 and proof.state.mine.x==91,
				"ordinary wait control, no latent input after release"):return {}
		elif t==fresh_tick+1 and not yes(proof.input.action_bits==0 and proof.input.move_x==-1 and b.x==144,
			"new hold's duplicate does not suppress actual next walking input or spend"):return {}
		frames.append(proof.input)
		rows.append({"state":proof.state,"events":proof.events,"study":proof.study,"render":proof.render})
	var closed:Dictionary=host._room.observation()
	if not await _close(pad):return {}
	return {"frames":frames,"rows":rows,"end":closed}

func _pair(moved:Dictionary,left:Dictionary,mode:String)->bool:
	if moved.is_empty() or left.is_empty():return false
	var fork:=11 if mode=="after_t10" else 10
	if not yes(R.Typed._typed_equal(moved.rows.slice(0,fork),left.rows.slice(0,fork)),"same real prefix until real promotion"):
		return false
	for i:int in range(35):
		if i!=fork and not yes(moved.frames[i]==left.frames[i],"same frozen input except fresh physical edge"):
			return false
	return yes(_damage(moved.rows[31].events,6) and not _damage(left.rows[31].events,6) \
		and moved.end.state.combat.enemy_hp==24 and left.end.state.combat.enemy_hp==30 \
		and C.hazard(moved.end.state.combat)==C.hazard(left.end.state.combat),
		"matching release exposes a real +6 opportunity rather than a synthetic recharge")

func _main()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size() not in [1,2] or not DirAccess.dir_exists_absolute(argv[0]) or not DirAccess.get_files_at(argv[0]).is_empty() \
		or not DirAccess.get_directories_at(argv[0]).is_empty():quit(2);return
	var modes:Array=["queued","before_t10","after_t10"]
	if argv.size()==2:
		if argv[1] not in modes:quit(2);return
		modes=[argv[1]]
	root.gui_disable_input=false
	root.size=Vector2i(800,600)
	if not await _early_and_camp(argv[0].path_join("camp")):quit(1);return
	var cases:={}
	for pad:bool in [false,true]:
		for mode:String in modes:
			var label_:String=("pad" if pad else "keyboard")+"_"+mode
			var left:=await _blur_tape(pad,false,mode)
			if left.is_empty():quit(1);return
			var moved:=await _blur_tape(pad,true,mode)
			if not _pair(moved,left,mode):quit(1);return
			cases[label_]={"moved":moved,"left":left}
	if not _receipt(argv[0],{"cases":cases,"checks":checks,"failed":failed,"camp_tip":accepted.tip,"persisted":false}):
		quit(1);return
	print("RETENSION FOCUS PASS checks=",checks," failures=",failed," ephemeral_arenas=",attempts)
	host.free()
	quit(int(failed!=0))
