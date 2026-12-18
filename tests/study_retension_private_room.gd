extends "./study_retension_camp_bridge.gd"
## Real private camp + paused viewport events, no direct study step injection.
const Room:=preload("res://training/expedition_v1_knowledge_actions/micro_room.gd")
const RoomScene:=preload("res://training/expedition_v1_knowledge_actions/micro_room.tscn")
const Study:=preload("res://training/expedition_v1_knowledge_actions/study.gd")
const A:=preload("res://core/expedition/authority.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")
var accepted:Dictionary={}
var saved:Dictionary={}
var path:=""
var attempts:=0

func _early_and_camp(dir:String)->bool:
	path=dir
	if DirAccess.make_dir_absolute(dir)!=OK:return false
	host=Trial.new()
	if not yes(not host.enable_private_retension_room() and host.configure_private_review(dir,"knowledge_lab_room") \
		and host.enable_private_retension_room() and not host.enable_private_retension_room(),
		"explicit prospective local owner and single playable opt-in"):return false
	root.add_child(host)
	await process_frame
	if not yes(not host.enable_private_retension_room() and not host.desk._buttons.has("retension_room"),
		"pre-landmark route and already-mounted opt-in denied"):return false
	if not pick("origin_trapper",true) or not pick("launch",true) or not win_first() or not pick("room_beacon",true):return false
	var kept:Dictionary=host.session.view().offers[0]
	if not pick("item_"+kept.instance_id,true) or not pick("accept",true) or not pick("room_lift",true):return false
	var provisional:=snapshot(dir)
	press_key(KEY_ESCAPE)
	host._open_retension_room({"ok":true,"role":"trapper","returned_by_lift":true})
	if not yes(not is_instance_valid(host._room) and not Gate.inspect(host.session).ok \
		and snapshot(dir)==provisional,"known beacon but unconfirmed lift cannot open practice"):return false
	if not pick("room_lift",true) or not pick("accept",true) or not pick("camp",true) or not pick("retension_review",true):return false
	accepted=Gate.inspect(host.session)
	saved=snapshot(dir)
	return yes(accepted.ok and accepted.role=="trapper" and host.desk._buttons.has("retension_room") \
		and host.session._route_seq==7 and host.session.view().loadout.equipped.is_empty() \
		and "обычном бою она недоступна" in label("RetensionStatus"),
		"reaches real camp without requested material, no rule grant to ordinary route")

func _actual_other_role(dir:String)->bool:
	if DirAccess.make_dir_absolute(dir)!=OK:return false
	host=Trial.new()
	if not host.configure_private_review(dir,"knowledge_lab_room_counter") or not host.enable_private_retension_room():return false
	root.add_child(host)
	await process_frame
	if not pick("origin_counter") or not pick("launch"):return false
	var node:Dictionary=host.session.view().choices[0]
	if not pick("room_"+node.id) or not pick("fight"):return false
	var duel:Control=host.active_duel
	if not is_instance_valid(duel):return false
	duel.set_physics_process(false)
	for _i:int in range(500):
		if not is_instance_valid(host.active_duel):break
		var b:Dictionary=duel.snapshot
		var t:int=b.tick+1
		var z:=C.hazard(b)
		if not z.is_empty() and z.from_tick==t and C.contains(z,b.x,b.y):
			press_pad(JOY_BUTTON_X)
		elif t<b.riposte_until:
			press_pad(JOY_BUTTON_A)
		if duel.advance_seconds(duel.DT)!=1:return false
	if is_instance_valid(host.active_duel) or not host.last_submission.get("ok",false) or not pick("room_beacon"):return false
	var kept:Dictionary=host.session.view().offers[0]
	if not pick("item_"+kept.instance_id) or not pick("accept") or not pick("room_lift") or not pick("accept") \
		or not pick("camp") or not pick("retension_review"):return false
	var proof:=Gate.inspect(host.session)
	var real:=snapshot(dir)
	if not pick("origin_trapper"):return false
	host._open_retension_room(proof)
	if not yes(proof.ok and proof.role=="counter" and not is_instance_valid(host._room) \
		and not host.desk._buttons.has("retension_room") and "предназначена для Ловчего" in label("RetensionStatus") \
		and snapshot(dir)==real,"actual Counter return cannot become Trapper by editing the role selection"):
		return false
	host.free()
	return true

func _require_recheck()->bool:
	var forged:=accepted.duplicate(true)
	forged.tip="f".repeat(64)
	host._open_retension_room(forged)
	if not yes(not is_instance_valid(host._room),"cannot admit a different tip"):return false
	var replaced:=accepted.duplicate(true)
	replaced.role="counter"
	host._open_retension_room(replaced)
	if not yes(not is_instance_valid(host._room),"cannot admit a forged originating role"):return false
	if not pick("origin_counter",true):return false
	host._open_retension_room(accepted)
	if not yes(not is_instance_valid(host._room) and not host.desk._buttons.has("retension_room") \
		and "выбери Ловчего" in label("RetensionControls"),"current selected class must match genuine originating Trapper"):return false
	if not pick("origin_trapper",true):return false
	var stale:Button=host.desk._buttons.retension_room
	var dir:=DirAccess.open(path)
	if dir.make_dir("route.lock")!=OK:return false
	stale.pressed.emit()
	if not yes(not is_instance_valid(host._room) and not host.desk._buttons.has("retension_room"),
		"visible old receipt is not enough while source changes"):return false
	if dir.remove("route.lock")!=OK:return false
	stale.pressed.emit()
	if not yes(not is_instance_valid(host._room) and snapshot(path)==saved,
		"stale epoch still cannot reopen after cooperative lock clears"):return false
	return pick("retension_review",true)

func _room_label(id:String)->String:
	var node:=host._room.find_child(id,true,false) as Label
	return node.text if is_instance_valid(node) and node.is_visible_in_tree() else ""

func _open(pad:bool)->bool:
	if not pick("retension_room",not pad):return false
	var node:Control=host._room
	if not is_instance_valid(node):return false
	attempts+=1
	var seen:Dictionary=node.observation()
	var source:Dictionary=seen.source
	if not yes(not host.desk.is_visible_in_tree() and not is_instance_valid(host.active_duel) \
		and source.camp_tip==accepted.tip and source.role==accepted.role and source.camp_heads==accepted.heads \
		and source.camp_run==accepted.run and source.cohort==Room.COHORT and source.initial_sha==A.digest(seen.state.combat) \
		and seen.state.combat.tick==0 and seen.state.remaining==1 and seen.state.mine.is_empty() and not seen.running \
		and "БЕЗ СНАРЯЖЕНИЯ И СОХРАНЕНИЯ" in _room_label("RetensionRoomScope") and snapshot(path)==saved,
		"same live camp validated against independent exact naked T0 board; practice is fresh, paused and separate"):
		return false
	var forged:Dictionary=seen.duplicate(true)
	forged.state.combat.hp=1
	forged.source.camp_heads=[]
	if not yes(node.observation()==seen and host.desk._launch(true).get("error")=="private_practice_active",
		"no applying detached edit or launching hidden ordinary menu"):
		return false
	return true

func _tap_device(code:JoyButton,dev:int)->void:
	for down:bool in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.pressed=down
		e.button_index=code
		e.device=dev
		root.push_input(e,true)

func _key_echo()->void:
	var e:=InputEventKey.new()
	e.pressed=true
	e.echo=true
	e.keycode=KEY_C
	e.physical_keycode=KEY_C
	root.push_input(e,true)

func _press_c(pad:bool)->void:
	if pad:press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	else:press_key(KEY_C)

func _step(pad:bool)->Dictionary:
	if pad:press_pad(JOY_BUTTON_LEFT_SHOULDER)
	else:press_key(KEY_N)
	return host._room.observation()

func _close(pad:bool)->bool:
	var old:Control=host._room
	if pad:press_pad(JOY_BUTTON_BACK)
	else:press_key(KEY_ESCAPE)
	await process_frame
	return yes(not is_instance_valid(old) and not is_instance_valid(host._room) and not is_instance_valid(host.active_duel) \
		and host.desk.is_visible_in_tree() and root.gui_get_focus_owner()==host.desk._buttons.retension_room \
		and host.session._route_seq==7 and R.Typed._typed_equal(Gate.inspect(host.session),accepted) and snapshot(path)==saved,
		"Back/Esc destroys the practice arena and returns to same focus, camp head and original bytes")

func _damage(e:Array,n:int)->bool:
	return e.any(func(x:Dictionary)->bool:return x.kind=="damage" and x.skill_id=="mine" and x.amount==n)

func _tape(name:String,pad:bool,pull:bool)->Dictionary:
	if not _open(pad):return {}
	var rows:Array=[]
	var frames:Array=[]
	var diagonal:=name=="early"
	for t:int in range(1,36):
		if t==1:
			if diagonal:
				axis(JOY_AXIS_RIGHT_X,1)
				axis(JOY_AXIS_RIGHT_Y,1)
			if pad:press_pad(JOY_BUTTON_Y)
			else:press_key(KEY_E)
		if diagonal:
			if t==2:axis(JOY_AXIS_LEFT_X,1)
			if t==10:
				axis(JOY_AXIS_LEFT_X,0)
				var pre:Dictionary=host._room.observation()
				if not yes(pre.render.destination.from==Vector2i(91,91) and pre.render.destination.to==Vector2i(141,45) \
					and "Назначение: 141, 45" in _room_label("RetensionRoomDecision") \
					and host._room._marker.model.destination==pre.render.destination,"one actual ghost destination is visible before accepting"):
					return {}
				if pull:_press_c(pad)
				else:
					_tap_device(JOY_BUTTON_RIGHT_SHOULDER,1)
					_key_echo()
					_tap_device(JOY_BUTTON_LEFT_SHOULDER,1)
					if not yes(host._room.observation()==pre,
						"foreign pad or repeated key echo changes neither pending action nor clock"):return {}
			if t==11:axis(JOY_AXIS_LEFT_X,-1)
			if t==19:axis(JOY_AXIS_LEFT_X,0)
		elif t==31 and pull:
			_press_c(pad)
		var proof:=_step(pad)
		if not yes(proof.state.combat.tick==t,"manual public-facing viewport input advances exactly one fixed tick"):return {}
		if diagonal and pull and t==10:
			if not yes(proof.input.action_bits==Study.RETENSION and proof.state.combat.x==192 and proof.state.remaining==0 \
				and proof.study.status=="rearmed" and proof.state.mine.x==141 and proof.state.mine.y==45 \
				and proof.render.movement.from==Vector2i(91,91) and proof.render.movement.to==Vector2i(141,45) \
				and not proof.render.has("destination") and "Взвод 18" in _room_label("RetensionRoomMine") \
				and "Исчезнет 131" in _room_label("RetensionRoomMine"),
					"one accepted button gives genuine new mine position, visible movement and unchanged deadline"):return {}
		if diagonal and pull and t==17 and not yes(not proof.render.has("movement") and proof.state.mine.x==141,
			"short movement trail despawns without a second mine"):return {}
		if not diagonal and pull and t==31:
			if not yes(proof.input.action_bits==Study.RETENSION and proof.state.mine.x==64 and proof.state.mine.armed_tick==39 \
				and proof.state.mine.expires_tick==131,"late keyboard transfer actually delays rearm, preserving old expiry"):return {}
		frames.append(proof.input)
		rows.append({"state":proof.state,"events":proof.events,"study":proof.study,"render":proof.render})
	var e:Dictionary=host._room.observation()
	if not await _close(pad):return {}
	return {"frames":frames,"rows":rows,"end":e}

func _causal(early:Dictionary,free:Dictionary,late:Dictionary,leave:Dictionary)->bool:
	if early.is_empty() or free.is_empty() or late.is_empty() or leave.is_empty():return false
	if not yes(R.Typed._typed_equal(early.rows.slice(0,9),free.rows.slice(0,9)) \
		and R.Typed._typed_equal(late.rows.slice(0,30),leave.rows.slice(0,30)),
		"equal actual prefixes before the event-routed C / RB differences"):return false
	for i:int in range(35):
		if i!=9 and not yes(early.frames[i]==free.frames[i],"matched early case except optional tick"):return false
		if i!=30 and not yes(late.frames[i]==leave.frames[i],"matched late case except optional tick"):return false
	return yes(_damage(early.rows[31].events,6) and not _damage(free.rows[31].events,6) \
		and early.end.state.combat.enemy_hp==24 and free.end.state.combat.enemy_hp==30 \
		and C.hazard(early.end.state.combat)==C.hazard(free.end.state.combat) \
		and not _damage(late.rows[31].events,6) and _damage(leave.rows[31].events,6) \
		and late.end.state.combat.enemy_hp==30 and leave.end.state.combat.enemy_hp==24 \
		and "−6" in early.end.feedback and not leave.end.state.combat.is_empty(),
		"actual original Core +6 and reverse −6 with same warning")

func _elapsed()->Dictionary:
	if not _open(false):return {}
	press_key(KEY_T)
	if not yes(host._room.observation().running,"actual keyboard clock toggle"):return {}
	press_pad(JOY_BUTTON_START)
	if not yes(not host._room.observation().running and host._room.observation().state.combat.tick==0,
		"controller pause toggle; no time passed between same-frame events"):return {}
	axis(JOY_AXIS_RIGHT_X,1)
	axis(JOY_AXIS_RIGHT_Y,1)
	press_pad(JOY_BUTTON_Y)
	var out:={}
	for t:int in range(1,133):
		if t in [122,132]:_press_c(t==132)
		var proof:=_step(t%2==0)
		if proof.state.combat.tick!=t:return {}
		if t==121:
			if not yes("Нет окна контакта" in _room_label("RetensionRoomDecision") \
				and proof.render.preview.reason=="no_contact_window" and not proof.render.has("destination"),
				"no-contact shown before a late request, not hidden by a ghost"):return {}
		if t==122:
			if not yes(proof.study.preview.reason=="no_contact_window" and proof.study.status=="unavailable" \
				and proof.state.remaining==1 and proof.state.mine.expires_tick==131 \
				and "Нет окна контакта" in _room_label("RetensionRoomEvent"),"late input refused without spending"):return {}
			out["122"]=proof
		if t==131:
			if not yes(proof.state.mine.is_empty() and "исходный срок" in _room_label("RetensionRoomEvent"),"plain expire visible at known elapsed tick"):return {}
			out["131"]=proof
		if t==132:
			if not yes(proof.study.preview.reason=="mine_not_live" and proof.state.remaining==1 \
				and proof.state.mine.is_empty() and "Нет взведённой мины" in _room_label("RetensionRoomEvent"),
					"elapsed mine cannot be revived by another correct controller input"):return {}
			out["132"]=proof
	if not await _close(false):return {}
	return out

func _hold_boundary()->Dictionary:
	if not _open(false):return {}
	axis(JOY_AXIS_RIGHT_X,1)
	axis(JOY_AXIS_RIGHT_Y,1)
	press_key(KEY_E)
	for t:int in range(1,9):
		if _step(false).state.combat.tick!=t:return {}
	var k:=InputEventKey.new()
	k.physical_keycode=KEY_C
	k.keycode=KEY_C
	k.pressed=true
	root.push_input(k,true)
	var early:=_step(false)
	var held:=_step(false)
	root.push_input(k,true) # Repeated down without release, even without echo flag.
	var duplicate:=_step(false)
	k.pressed=false
	k.ctrl_pressed=true # A release still clears its latch if a modifier changed.
	root.push_input(k,true)
	press_key(KEY_C)
	var after:=_step(false)
	if not yes(early.state.combat.tick==9 and early.input.action_bits==Study.RETENSION and early.state.remaining==1 \
		and early.study.preview.reason=="mine_not_live" and held.state.combat.tick==10 and held.input.action_bits==0 \
		and duplicate.input.action_bits==0 and duplicate.state.remaining==1 and after.input.action_bits==Study.RETENSION \
		and after.study.status=="rearmed" and after.state.remaining==0,
		"held/repeated key never fires on its own after arming; actual release and fresh key does"):
		return {}
	if not await _close(false):return {}
	return {"early":early,"held":held,"duplicated":duplicate,"after":after}

func _receipt(dir:String,rows:Dictionary)->bool:
	var f:=FileAccess.open(dir.path_join("room-proof.json"),FileAccess.WRITE)
	if not f:return false
	f.store_string(JSON.stringify(rows,"",true,true))
	f.close()
	return true

func _main()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty() \
		or not DirAccess.get_directories_at(args[0]).is_empty():quit(2);return
	root.gui_disable_input=false
	root.size=Vector2i(800,600)
	var unmounted:=RoomScene.instantiate()
	root.add_child(unmounted)
	await process_frame
	if not yes(unmounted.observation().is_empty() and not unmounted.prepare_private(null,{},0,true),
		"standalone scene without opted-in private proof cannot be played"):quit(1);return
	unmounted.free()
	if not await _actual_other_role(args[0].path_join("other")):quit(1);return
	if not await _early_and_camp(args[0].path_join("camp")) or not _require_recheck():quit(1);return
	var early:=await _tape("early",true,true)
	var free:=await _tape("early",true,false)
	root.size=Vector2i(960,640)
	var late:=await _tape("late",false,true)
	var leave:=await _tape("late",false,false)
	if not _causal(early,free,late,leave):quit(1);return
	var elapsed:=await _elapsed()
	if elapsed.is_empty():quit(1);return
	var hold:=await _hold_boundary()
	if hold.is_empty():quit(1);return
	var receipt={"checks":checks,"failed":failed,"attempts":attempts,"cohort":Room.COHORT.duplicate(),
		"source":early.end.source,"early":early,"free":free,"late":late,"leave":leave,"elapsed":elapsed,
		"hold":hold,"persisted":false,"default":false,"current_return":accepted}
	if not _receipt(args[0],receipt):quit(1);return
	print("RETENSION ROOM PASS checks=",checks," failures=",failed," ephemeral_arenas=",attempts)
	host.free()
	quit(int(failed!=0))
