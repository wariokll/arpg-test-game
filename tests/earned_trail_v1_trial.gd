extends "./ward_v1_trial.gd"
const Lens:="72a893af055d46624c808e3dce26decd8bc98a012e7253324f210a38371de114"
const F:=preload("res://art/quarry/footprint.gd")

func press_trail(pad:bool)->void:
	for down:bool in [true,false]:
		var event:InputEvent
		if pad:
			event=InputEventJoypadButton.new()
			event.button_index=JOY_BUTTON_RIGHT_SHOULDER
		else:
			event=InputEventKey.new()
			event.keycode=KEY_G
			event.physical_keycode=KEY_G
		event.pressed=down
		root.push_input(event,true)

func axis(slot:JoyAxis,n:int)->void:
	var event:=InputEventJoypadMotion.new()
	event.axis=slot
	event.axis_value=n
	root.push_input(event,true)

func play_trapper()->bool:
	press("fight")
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel) and duel.snapshot.archetype=="trapper" and duel.snapshot.active_signature=="trap_fan"
		and not duel.snapshot.has("trail_study"),"ordinary geared Trapper approach, no special selector"):return false
	duel.set_physics_process(false)
	await process_frame
	await process_frame
	press_trail(false)
	check(duel.advance_seconds(duel.DT)==1 and duel.last_frame.action_bits==0,"G cannot introduce a special in ordinary room")
	for i in 1500:
		if not is_instance_valid(host.active_duel):break
		var s:Dictionary=duel.snapshot
		var z:=C.hazard(s)
		var dx:int=s.enemy_x-s.x
		var dy:int=s.enemy_y-s.y
		var look:=Vector2i(signi(dx),signi(dy))
		if look==Vector2i.ZERO:look=Vector2i.RIGHT
		var move:=Vector2i.ZERO
		var t:int=s.tick+1
		if s.phase=="warning" and C.contains(z,s.x,s.y) and z.from_tick-t<14:
			move=Vector2i.LEFT if z.shape=="strip" and z.half_x<z.half_y else Vector2i.DOWN
		elif s.phase in ["recover","relocate"] or (s.phase=="approach" and Vector2i(s.x,s.y).length()>420):
			move=Vector2i(-signi(s.x),-signi(s.y))
		axis(JOY_AXIS_LEFT_X,move.x);axis(JOY_AXIS_LEFT_Y,move.y)
		axis(JOY_AXIS_RIGHT_X,look.x);axis(JOY_AXIS_RIGHT_Y,look.y)
		if (s.phase=="warning" and move==Vector2i.ZERO or s.phase=="active") and t>=s.light_ready and s.prev_action==0 and Vector2i(dx,dy).length()<=205:
			for down:bool in [true,false]:
				var e:=InputEventJoypadButton.new()
				e.button_index=JOY_BUTTON_A
				e.pressed=down
				root.push_input(e,true)
		if duel.advance_seconds(duel.DT)!=1:return false
	return check(host.last_submission.get("ok",false) and host.session.view().last_battle=="victory",
		"actual physical Trapper route wins through the unchanged ordinary combat")

func prepare_lens(mode:String)->String:
	# Use the older *valid* name vocabulary on the cold witness. Both
	# readers then reach the incompatible genesis check, not a name guard.
	var path:=fixture_root.path_join("ward_study_trail_prefix" if mode=="early_prefix" else "trail_study_"+mode)
	host=spawn_at(path)
	await process_frame
	if not check(is_instance_valid(host.desk) and host.session.view().owned.is_empty(),"empty fresh trial Host, no item grant"):return ""
	var genesis:Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(path.path_join("genesis")))
	if not check(genesis.data.format==Ward.JOURNAL and genesis.data.items.is_empty(),"explicit private journal version only"):return ""
	var before:Dictionary=host.desk._send({"kind":"launch","run_id":"economy_open_1","seed":59,"archetype":"counter","selection":{},"insured":""})
	if not check(before.ok and before.owned.is_empty(),"lawful unequipped first expedition"):return ""
	press("room_gallery")
	if not await fight_desk("fixture"):return ""
	press("room_beacon")
	var neutral:=""
	for o:Dictionary in host.session.view().offers:
		if o.base_id!="angle_lens":
			neutral=o.instance_id
			break
	if not check(not neutral.is_empty(),"keeps only a non-Lens Beacon item"):return ""
	press("item_"+neutral)
	press("accept")
	press("room_gate")
	if not await fight_desk("quarry_elite"):return ""
	var gate:Dictionary=host.session.view()
	if not check(gate.pending.keys()==[Lens] and not gate.owned.has(Lens) and gate.receipts[0].kind=="found"
		and gate.receipts[0].outcome.pending==Lens and Ward.earned_selection(host.session._state,{"relic_2":Lens},Ward.TRAIL).is_empty(),
		"genuine Gate win with unowned ineligible Angle Lens"):return ""
	press("room_lift")
	check(host.session.view().pending.has(Lens) and not host.session.view().owned.has(Lens),"contingent confirmation is not a grant")
	press("accept")
	var lifted:Dictionary=host.session.view()
	if not check(lifted.outcome=="evacuated" and lifted.owned.get(Lens)==gate.pending[Lens] and lifted.pending.is_empty()
		and lifted.receipts[0].outcome.secured_now==[Lens],"actual externalized Lift records exactly one acquired Lens"):return ""
	var evidence:Dictionary=Ward.earned_selection(host.session._state,{"relic_2":Lens},Ward.TRAIL)
	check(evidence.lift_receipt==lifted.receipts[0].op_id and evidence.source=="pending" and evidence.item==Lens
		and Ward.earned_selection(host.session._state,{"relic_2":Lens},Ward.WARD).is_empty()
		and Ward.earned_selection(host.session._state,{"main_hand":Lens},Ward.TRAIL).is_empty(),
		"exact derived receipt can only bind matching skill and relic slot")
	press("camp")
	press("origin_trapper")
	press("gear")
	press("slot_relic_2")
	press("equip_"+Lens)
	press("gear_back")
	check(host.desk._prepared_gear=={"relic_2":Lens},"exact selected depository item via actual menu")
	press("launch_geared")
	if not check(host.session.view().archetype=="trapper" and host.session.view().loadout.equipped.relic_2.instance_id==Lens,
		"actual authorized geared Trapper launch"):return ""
	press("room_"+str(host.session.view().choices[0].id))
	if not await play_trapper():return ""
	press("room_beacon")
	press("item_"+str(host.session.view().offers[0].instance_id))
	press("accept")
	if host.desk._buttons.has("room_spillway"):
		press("room_spillway")
		if not await play_trapper():return ""
	press("room_breach")
	var ticket:Dictionary=host.session.challenge_ticket()
	if not check(ticket.get(Ward.TICKET_KEY)==Ward.companion(Ward.genesis_binding(genesis.data.profile_id,genesis.digest),evidence,Ward.TRAIL)
			and ticket.origin=="trapper" and ticket.encounter=="quarry_boss" and ticket.node=="breach",
		"real bound Heart ticket pins exact role, slot, receipt, scope and false_trail selector"):return ""
	var immutable:=files(path)
	for patch:Dictionary in [{"skill":Ward.WARD},{"version":"quarry-earned-ward/2"},{"source":"landmark"},{"slot":"relic_1"},{"lift_receipt":"rt_"+"a".repeat(64)}]:
		var forged:=ticket.duplicate(true)
		for key:String in patch:
			if key in ["skill","version"]:forged[Ward.TICKET_KEY][key]=patch[key]
			else:forged[Ward.TICKET_KEY].earned[key]=patch[key]
		check(host.session.resume_battle(forged).get("error")=="wrong_challenge" and files(path)==immutable,
			"existing Authority refuses forged gameplay selector/receipt/slot, no WAL write")
	var mixed:=Ward.bind(ticket)
	var foreign:=frame_for(1,Ward.OPCODE)
	check(not mixed.advance.call(mixed.initial,foreign).ok,"Trail binder explicitly rejects Ward opcode")
	var aimless:=frame_for(1,Ward.TRAIL_OPCODE,0)
	var unknown:=ticket.duplicate(true)
	unknown["trail_study"]=unknown[Ward.TICKET_KEY]
	unknown.erase(Ward.TICKET_KEY)
	var borrowed:Dictionary=mixed.initial.duplicate(true)
	borrowed.erase("trail_study")
	check(not mixed.advance.call(mixed.initial,aimless).ok and not mixed.advance.call(borrowed,frame_for(1)).ok
		and Ward.bind(unknown).is_empty() and files(path)==immutable,
		"no zero-aim placement, dropped skill snapshot or unknown scope downgrade")
	press("fight")
	if not check(is_instance_valid(host.active_duel),"authorized exact ticket opens actual Duel"):return ""
	host.active_duel.set_physics_process(false)
	await process_frame
	await process_frame
	return path

func on_screen(duel:Control,target_x:int)->bool:
	var v:Dictionary=duel.arena.threat_view()
	if v.is_empty() or v.zone.x!=target_x or v.zone.y!=0 or v.mode!="warning":return false
	if v.center.distance_to(duel.arena.screen_point(Vector2(target_x,0)))>0.001:return false
	var path:PackedVector2Array=v.outline.duplicate()
	path.remove_at(path.size()-1)
	var art:Array=duel.arena.art_commands()
	return F.commands(path,F.Phase.WINDUP).slice(1).all(func(op:Dictionary)->bool:return art.has(op))

func visible_trail_status(duel:Control)->String:
	var label:=duel.find_child("EarnedTrailStatus",true,false) as Label
	return label.text if label!=null and label.is_visible_in_tree() else ""

func check_trail_footer(duel:Control,pad:bool,phrase:String)->bool:
	var label:=duel.find_child("EarnedTrailStatus",true,false) as Label
	if not check(label!=null and label.is_visible_in_tree(),"one visible separate status label"):return false
	var help:Rect2=duel.instruction.get_global_rect()
	var rect:Rect2=label.get_global_rect()
	var text:String=duel.instruction.text
	return check(label.text.contains("[RB]" if pad else "[G]") and label.text.contains(phrase)
		and text.contains("левый стик / крестовина" if pad else "WASD / стрелки")
		and text.contains("правый стик" if pad else "мышь")
		and help.end.x<=rect.position.x-11 and root.get_visible_rect().encloses(rect)
		and duel.instruction.get_combined_minimum_size().x<=help.size.x
		and label.get_combined_minimum_size().x<=rect.size.x
		and duel.arena.get_global_rect().end.y<=rect.position.y and rect.size.y==18
		and label.focus_mode==Control.FOCUS_NONE and duel.instruction.focus_mode==Control.FOCUS_NONE,
		"actual controls and accepted skill status fit together without taking focus: "+label.text)

func play_trail_case(mode:String,wait_for_kill:bool=false)->Dictionary:
	var path:=await prepare_lens(mode)
	if path.is_empty():return {}
	var duel:Control=host.active_duel
	var t:Dictionary=host.session.challenge_ticket()
	var early:=mode.begins_with("early")
	var late_pad:=mode=="latepad"
	var late:=mode=="late" or late_pad
	var early_tick:=1 if early else 34
	if not check(tick_to(duel,early_tick-1 if early else early_tick),"real controlled clock reaches intended placement window"):return {}
	if early or late:
		press_trail(early or late_pad)
		if not check(duel.advance_seconds(duel.DT)==1 and duel.last_frame.action_bits==Ward.TRAIL_OPCODE
				and duel.snapshot.trail_study.energy==4 and duel.snapshot.trail_study.marker.at==Vector2i(216,0)
				and duel.arena.art_commands().any(func(op:Dictionary)->bool:return op.type=="live_trail_study_glyph"),
			"visible paid real Trail placement from actual RB/G, no hidden input replay"):return {}
		var read:Dictionary=host.session.resume_battle(t)
		check(read.ok and read.state==duel.snapshot and read.frames[-1]==duel.last_frame
			and FileAccess.get_file_as_bytes(wal(path,t)).size()==46*duel.snapshot.tick,
			"accepted placement shares exact existing V1/WAL reducer and row layout")
		print("EARNED TRAIL MARKER ",JSON.stringify({"mode":mode,"ticket":t,"tick":duel.snapshot.tick,"opcode":duel.last_frame.action_bits,
			"state_sha":Co.A.digest(read.state),"frames_sha":Co.A.digest(read.frames),"hud":duel.instruction.text}))
		if wait_for_kill:return {"ok":true}
		if early:
			check(tick_to(duel,2),"explicit neutral release frame after paid action")
			press_trail(true)
			check(duel.advance_seconds(duel.DT)==1 and duel.last_frame.action_bits==Ward.TRAIL_OPCODE
				and duel.snapshot.trail_study.energy==4 and duel.snapshot.trail_study.marker.arms==7,
				"repeated physical input cannot debit or install a second marker")
	if early:
		if not tick_to(duel,33):return {}
		check(not visible_trail_status(duel).contains("Цель переведена"),"mere marker or repeat press did not promise a redirect")
		check(duel.advance_seconds(2.0*duel.DT)==2 and duel.snapshot.tick==35
			and not duel._accepted_skill_effects.has("trail_redirected")
			and host.session.resume_battle(t).frames.size()==35,"two actual WAL acknowledgements in one render batch")
	await process_frame
	if early:check_trail_footer(duel,true,"Цель переведена")
	if late:check_trail_footer(duel,late_pad,"Взводится; цель закреплена")
	if not early:check(not visible_trail_status(duel).contains("Цель переведена"),"no false redirect on late/no placement")
	var zone:=C.hazard(duel.snapshot)
	check(on_screen(duel,216 if early else 0) and zone.from_tick==52 and zone.until_tick==55 and zone.radius==112,
		"actual visible first zone redirects only before a freshly told warning; unchanged size and timing")
	if not tick_to(duel,52):return {}
	var result:Dictionary={"hp":duel.snapshot.hp,"charge":duel.snapshot.trail_study.energy,"zone":C.hazard(duel.snapshot)}
	check(result.hp==(12 if early else 6) and zone==result.zone
		and (not late or duel.snapshot.trail_study.marker.arms==41),"real contact respects existing announced disk and remaining marker")
	if early:
		check(tick_to(duel,63) and visible_trail_status(duel).contains("Цель переведена")
			and tick_to(duel,64) and not visible_trail_status(duel).contains("Цель переведена"),
			"accepted redirect lasts exactly thirty ticks, not after expiry")
	print("EARNED TRAIL CONTACT ",mode," ",JSON.stringify(result))
	discard_host()
	return result

func cold_trail()->void:
	var path:=fixture_root.path_join("ward_study_trail_prefix")
	host=spawn_at(path)
	await process_frame
	if not check(host.session.view().phase=="battle" and host.session.view().battle_resumable,"old state seen in fresh genuine Host"):return
	var t:Dictionary=host.session.challenge_ticket()
	var restored:Dictionary=host.session.resume_battle(t)
	if not check(restored.ok and restored.frames.size()==1 and restored.frames[0].action_bits==Ward.TRAIL_OPCODE
			and restored.state.trail_study.energy==4 and restored.state.trail_study.marker.at==Vector2i(216,0),
		"exact paid placement recovered from first actual accepted 46B row"):return
	print("EARNED TRAIL RESTORE ",JSON.stringify({"ticket":t,"state_sha":Co.A.digest(restored.state),"frames_sha":Co.A.digest(restored.frames)}))
	press("fight")
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel) and duel.snapshot==restored.state,"same visible projection reached without a new placement"):return
	duel.set_physics_process(false)
	await process_frame
	check(duel.arena.art_commands().any(func(op:Dictionary)->bool:return op.type=="live_trail_study_glyph"),"reopened actual marker visible")
	check(tick_to(duel,34) and on_screen(duel,216) and tick_to(duel,52) and duel.snapshot.hp==12,
		"same first accepted t1 marker changes only the next warning in fresh runtime")
	var before:Dictionary=host.session.view()
	var preserved:Dictionary=before.owned
	var elapsed:=duel.snapshot.tick as int
	while is_instance_valid(host.active_duel) and elapsed<420:
		if duel.advance_seconds(duel.DT)!=1:break
		elapsed+=1
	var settled:Dictionary=host.session.view()
	check(elapsed<420 and not is_instance_valid(host.active_duel) and host.last_submission.get("ok",false)
		and settled.outcome=="dead" and settled.owned.keys()==preserved.keys() and settled.contract_wins.is_empty() and settled.pending.is_empty()
		and settled.receipts[0].kind=="die","actual restored fight settles death once with no new award")
	var events:=files(path)
	var exact=bytes_to_var(FileAccess.get_file_as_bytes(path.path_join("%06d.event"%host.session._route_seq)))
	var retry:Dictionary=host.session.dispatch(exact.data.command)
	check(retry.get("retry",false) and files(path)==events,"lost acknowledgement of actual terminal is an exact no-write retry")
	print("EARNED TRAIL CLOSED ticks=",elapsed," onset=34 outcome=",settled.outcome," rows=",FileAccess.get_file_as_bytes(wal(path,t)).size()/46)
	discard_host()

func _run()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size() not in [2,3] or not argv[0].is_absolute_path() or not DirAccess.dir_exists_absolute(argv[0]):
		quit(2);return
	fixture_root=argv[0]
	var width:=int(argv[2]) if argv.size()==3 else 960
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(width,600 if width==800 else (720 if width==1024 else 640))
	match argv[1]:
		"source":
			var early:=await play_trail_case("early")
			var late:=await play_trail_case("late")
			var none:=await play_trail_case("none")
			check(not early.is_empty() and not late.is_empty() and not none.is_empty() and late.zone==none.zone
				and early.hp==12 and late.hp==6 and none.hp==6 and early.zone.x==216,"exact three visible causal outcomes")
		"latepad":
			var late:=await play_trail_case("latepad")
			check(not late.is_empty() and late.zone.x==0 and late.hp==6,"longest gamepad footer does not cover the arena or rewrite committed warning")
		"prefix":
			var candidate:=await play_trail_case("early_prefix",true)
			if not candidate.get("ok",false) or failures!=0:quit(1);return
			print("EARNED TRAIL READY")
			while true:OS.delay_msec(1000)
		"resume":await cold_trail()
		_:quit(2);return
	print("EARNED TRAIL ",argv[1]," checks=",checks," failures=",failures)
	quit(int(failures!=0))
