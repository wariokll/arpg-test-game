extends "./host_expedition.gd"
const Explicit:=preload("res://training/ward_v1_trial/host.tscn")
const Ward:=preload("res://training/ward_v1_trial/ward_kernel.gd")
const Co:=preload("res://core/expedition/coordinator.gd")
const Items:=preload("res://core/items/item_resource.gd")
const Sig:=preload("res://core/expedition/signature_policy.gd")
var fixture_root:=""
var ordinary_scopes:Dictionary={}

func spawn_at(dir:String):
	var node=Explicit.instantiate()
	node.data_dir_override=dir
	root.add_child(node)
	return node

func press(id:String)->void:
	var button:Button=host.desk._buttons.get(id)
	if not check(is_instance_valid(button) and not button.disabled,"live focusable button "+id):return
	button.grab_focus()
	for held:bool in [true,false]:
		var input:=InputEventJoypadButton.new()
		input.button_index=JOY_BUTTON_A
		input.pressed=held
		root.push_input(input,true)

func discard_host()->void:
	root.remove_child(host)
	host.free()
	host=null

func physical(action:int,pad_mode:bool)->void:
	for down in [true,false]:
		var e:InputEvent
		if pad_mode:
			e=InputEventJoypadButton.new()
			e.button_index=JOY_BUTTON_RIGHT_SHOULDER if action==Ward.OPCODE else JOY_BUTTON_X
		else:
			e=InputEventKey.new()
			e.physical_keycode=KEY_G if action==Ward.OPCODE else KEY_Q
			e.keycode=e.physical_keycode
		e.pressed=down
		root.push_input(e,true)

func tick_to(duel:Control,tick:int)->bool:
	while duel.snapshot.tick<tick:
		if duel.advance_seconds(1.0/C.HZ)!=1:return false
	return duel.snapshot.tick==tick

func begin_test(mode:String,pairing:=false)->String:
	var name:="ward_study_"+mode
	var path:=fixture_root.path_join(name)
	host=spawn_at(path)
	await process_frame
	if not check(is_instance_valid(host.desk) and host.session.view().owned.is_empty(),"explicit Host opens empty real profile "+mode):return ""
	var genesis=bytes_to_var(FileAccess.get_file_as_bytes(path.path_join("genesis")))
	check(genesis.data.format==Ward.JOURNAL and genesis.data.items.is_empty(),"only new scoped genesis, no item gift")
	check(Co.new().open_session(path,Items.copy_v1(),name).error=="genesis_mismatch","normal protocol cannot open opt-in journal with same identity")
	var counterfeit:={"kind":"launch","run_id":"ward_find","seed":0,"archetype":"counter","selection":{},"insured":""}
	counterfeit[Ward.STAMP_KEY]=Ward.stamp()
	check(host.session.dispatch(counterfeit).error=="unexpected_ward_study_stamp","UI cannot supply private capability stamp")
	# Fixed seed is used ONLY here through the real Hub command receipt.
	# Live launch continues drawing its own random seed.
	var neutral:Dictionary=host.desk._send({"kind":"launch","run_id":"quarry-05000000000000000000000000000000","seed":5,
		"archetype":"counter","selection":{},"insured":""})
	if not check(neutral.ok and neutral.loadout.equipped.is_empty() and neutral.owned.is_empty(),"initial unequipped real journey grants no skill"): return ""
	press("room_gallery")
	var no_ward:Dictionary=host.session.challenge_ticket()
	check(not no_ward.has(Ward.TICKET_KEY),"first normal encounter cannot use ward")
	if pairing:
		var raw:=ordinary_control(no_ward)
		check(not host.session.view().battle_resumable and not raw.is_empty(),"ordinary witness prepared with no battle_open")
		var c:Dictionary=terminal(host.session,no_ward,raw)
		if not check(c.ok and c.last_battle=="victory" and not FileAccess.file_exists(wal(path,no_ward)),
			"existing ordinary complete replay still settles without battle_open and earns its real room clear"):return ""
		host.desk.refresh()
	elif not await fight_desk("fixture"):return ""
	press("room_beacon")
	var offers:Dictionary=host.session.view()
	var waypoint:=""
	for item:Dictionary in offers.offers:
		if item.base_id=="wayfarer_token":waypoint=item.instance_id
	if not check(not waypoint.is_empty() and offers.owned.is_empty(),"actual neutral Beacon choice leaves Echo Seal for the Gate"):return ""
	press("item_"+waypoint)
	press("accept")
	press("room_gate")
	if not await fight_desk("quarry_elite"):return ""
	var gate:Dictionary=host.session.view()
	var echo_id:String=gate.receipts[0].outcome.pending
	if not check(echo_id=="0f70792789836f4055a1afc3a316cc371ef927c233ecd8a2d7f64338b5396159"
		and gate.receipts[0].kind=="found" and gate.pending.get(echo_id,{}).get("base_id")=="echo_seal"
		and not gate.owned.has(echo_id) and not host.session._state.has(Ward.EARNED_KEY),"actual pending Gate reward is not owned or a usable skill"):return ""
	press("room_lift")
	press("accept")
	var lifted:Dictionary=host.session.view()
	if not check(lifted.outcome=="evacuated" and lifted.owned.size()==2 and lifted.owned.has(echo_id) and lifted.pending.is_empty()
		and lifted.receipts[0].outcome.secured_now==[echo_id],"actual Lift makes exactly the pending Echo Seal eligible"):return ""
	var unlock:Dictionary=host.session._state[Ward.EARNED_KEY][echo_id].duplicate(true)
	check(unlock.item==echo_id and unlock.source=="pending" and unlock.lift_receipt==lifted.receipts[0].op_id,"Lift receipt matches derived rule evidence, no second grant")
	unlock["slot"]="relic_1"

	press("camp")
	press("gear")
	press("slot_relic_1")
	press("equip_"+echo_id)
	press("gear_back")
	check(host.desk._prepared_gear.get("relic_1")==echo_id,"normal selector equips genuinely owned relic")
	if pairing:
		# Test-only fixed input through the normal Hub send/authority, not a
		# profile grant; both physically equip the same really earned instance.
		host.desk._send({"kind":"launch","run_id":"ward_same_route","seed":0,"archetype":"counter",
			"selection":host.desk._prepared_gear.duplicate(),"insured":""})
	else:press("launch_geared")
	var next:Dictionary=host.session.view()
	if not check(next.phase=="choose" and next.loadout.rule_ids==["counterpulse"] and next.loadout.equipped.relic_1.instance_id==echo_id,
		"regular server stamp still uses exact verified item"):return ""
	var seq:int=host.session._route_seq
	var record=bytes_to_var(FileAccess.get_file_as_bytes(path.path_join("%06d.event"%seq)))
	var app_retry:Dictionary=record.data.command.duplicate(true)
	check(app_retry.get(Ward.STAMP_KEY)==Ward.stamp(),"authorized separate rule stamp was persisted in launch")
	for k in ["boss_rules","threat_stamp",Sig.STAMP_KEY,Ward.STAMP_KEY]:app_retry.erase(k)
	var retried:Dictionary=host.session.dispatch(app_retry)
	check(retried.get("retry",false) and retried.run_id==next.run_id and host.session._route_seq==seq,"exact application launch reuses its scoped intent without another stored event")
	press("room_"+str(next.choices[0].id))
	var ordinary:Dictionary=host.session.challenge_ticket()
	if pairing:ordinary_scopes[name]=[no_ward,ordinary]
	check(not ordinary.has(Ward.TICKET_KEY) and ordinary.combat_rules.ids==["counterpulse"],
		"special is masked in equipped normal room; normal modifier unchanged")
	if not await fight_desk("fixture"):return ""
	press("room_beacon")
	var known:Dictionary=host.session.view()
	press("item_"+str(known.offers[0].instance_id))
	press("accept")
	if host.desk._buttons.has("room_spillway"):
		press("room_spillway")
		if not await fight_desk("fixture"):return ""
	press("room_breach")
	var ticket:Dictionary=host.session.challenge_ticket()
	if not check(ticket.get(Ward.TICKET_KEY)==Ward.companion(Ward.genesis_binding(name,genesis.digest),unlock)
		and ticket.origin=="counter" and ticket.encounter=="quarry_boss",
		"real boss ticket opted in only after equipped route and verified genesis were admitted"):return ""
	var unchanged:=files(path)
	for field:String in ["slot","item","lift_receipt","source_run","source","version"]:
		var forged:=ticket.duplicate(true)
		var proof:Dictionary=forged[Ward.TICKET_KEY]
		match field:
			"slot":proof.earned.slot="main_hand"
			"item":proof.earned.item="a".repeat(64)
			"lift_receipt":proof.earned.lift_receipt="rt_"+"a".repeat(64)
			"source_run":proof.earned.source_run="other_run"
			"source":proof.earned.source="landmark"
			"version":proof.version="wrong/stage"
		check(host.session.resume_battle(forged).get("error")=="wrong_challenge" and files(path)==unchanged,
			"faked claimed item/slot/source receipt or version cannot open the owning WAL: "+field)
	for override:Dictionary in [{"node":"gate"},{"encounter":"quarry_elite"},{"threat":1}]:
		var other:=ticket.duplicate(true)
		other.merge(override,true)
		check(Ward.bind(other).is_empty() and not host.session.resume_battle(other).ok and files(path)==unchanged,
			"dispatcher rejects off-room, off-encounter and off-tier contexts without touching the WAL")
	if pairing:return path
	press("fight")
	if not check(is_instance_valid(host.active_duel),"live Host opens Duel for scoped trial"):return ""
	host.active_duel.set_physics_process(false)
	await process_frame
	await process_frame
	return path

func ward_footer_text(duel:Control)->String:
	var node:=duel.find_child("EarnedWardStatus",true,false) as Label
	return node.text if is_instance_valid(node) else ""

func run_probe(mode:String,keep_prefix:bool=false)->Dictionary:
	var path:=await begin_test(mode)
	if path.is_empty():return {}
	var duel:Control=host.active_duel
	var ticket:Dictionary=host.session.challenge_ticket()
	var prefix:Dictionary=host.session.resume_battle(ticket)
	var state_hash:=Co.A.digest(prefix.state)
	var wrong:Dictionary=ticket.duplicate(true)
	wrong.erase(Ward.TICKET_KEY)
	check(host.session.resume_battle(wrong).error=="wrong_challenge","scope cannot be stripped to legacy after combat opening")
	check(host.session.resume_battle(ticket).ok and prefix.frames.is_empty(),"authorized empty prefix")
	var at:=1 if mode.begins_with("early") else (35 if mode.begins_with("late") else 52)
	check(tick_to(duel,at-1),"real clock reaches chosen physical input")
	var before:Dictionary=host.session.resume_battle(ticket)
	var committed:=C.hazard(duel.snapshot)
	var opcode:=C.GUARD if mode=="guard" else Ward.OPCODE
	physical(opcode,mode.begins_with("early"))
	check(duel.advance_seconds(1.0/C.HZ)==1 and duel.last_frame.action_bits==opcode,"actual keyboard/controller frame carries distinct V1 action")
	var accepted:Dictionary=host.session.resume_battle(ticket)
	if not check(accepted.ok and accepted.state==duel.snapshot and accepted.frames[-1]==duel.last_frame
		and accepted.frames.size()==at and before.frames.size()==at-1 and packed_keys(duel.last_frame)
		and FileAccess.get_file_as_bytes(path.path_join("battle_progress").path_join(ticket.challenge+".frames")).size()==46*at,
		"WAL accepts exact 46-byte rows and same reprojected extension"):return {}
	if mode!="guard":
		check(duel.snapshot.ward_study.energy==4 and not duel.snapshot.ward_study.ward.is_empty()
			and duel.arena.art_commands().any(func(op):return op.type=="live_ward_study_glyph"),
			"one authoritative cost and visible placement at actual slot")
		print("EARNED WARD ACCEPTED ",JSON.stringify({"mode":mode,"owner":ticket[Ward.TICKET_KEY].genesis.profile_id,
			"challenge":ticket.challenge,"earned":ticket[Ward.TICKET_KEY].earned,"tick":duel.snapshot.tick,
			"opcode":duel.last_frame.action_bits,"energy":duel.snapshot.ward_study.energy,"hud":ward_footer_text(duel),
			"glyphs":duel.arena.art_commands().filter(func(op:Dictionary)->bool:return op.type=="live_ward_study_glyph").size(),
			"rows":accepted.frames.size()}))
		if mode.begins_with("late"):
			check(ward_footer_text(duel).contains("поздно для удара") and C.hazard(duel.snapshot)==committed,
				"actual locked late warning is not rewritten")
		elif mode=="early":
			var placed:Dictionary=duel.snapshot.ward_study.duplicate(true)
			check(tick_to(duel,2),"real neutral frame after paid input")
			physical(Ward.OPCODE,true)
			check(duel.advance_seconds(1.0/C.HZ)==1 and duel.last_frame.action_bits==Ward.OPCODE
				and duel.snapshot.ward_study.energy==4 and duel.snapshot.ward_study.ready_at==placed.ready_at
				and duel.snapshot.ward_study.ward==placed.ward and host.session.resume_battle(ticket).frames.size()==3,
				"actual second edge during cooldown is acknowledged but not charged or placed again")

	# Close a partial battle without handing the Host a fabricated success.
	if keep_prefix:
		print("WARD V1 PREFIX ",JSON.stringify({"ticket":ticket,"frames_sha":Co.A.digest(accepted.frames),
			"state_sha":Co.A.digest(accepted.state),"initial_sha":state_hash}, "",true,true))
		return {"ok":true,"path":path,"ticket":ticket,"same":accepted}
	check(tick_to(duel,52),"real disk opens at tick 52")
	var finished:Dictionary=host.session.resume_battle(ticket)
	var answer:Dictionary={"hp":duel.snapshot.hp,"riposte":duel.snapshot.riposte_until,"zone":C.hazard(duel.snapshot),
		"path":path,"ticket":ticket,"same":finished}
	check(finished.ok and host.session.view().phase=="battle" and host.session.view().owned.size()==3
		and host.session.view().contract_wins.is_empty(),"no artificial boss settlement or other reward")
	discard_host()
	return answer

func packed_keys(f:Dictionary)->bool:
	return f.size()==C.FRAME_KEYS.size() and f.has_all(C.FRAME_KEYS)

func resume_process()->void:
	var dir:=fixture_root.path_join("ward_study_late_prefix")
	host=spawn_at(dir)
	await process_frame
	check(host.session.view().phase=="battle" and host.session.view().battle_resumable,"opt-in Host sees same active ticket after process termination")
	var ticket:Dictionary=host.session.challenge_ticket()
	var restored:Dictionary=host.session.resume_battle(ticket)
	if not check(restored.ok and restored.frames.size()==35 and restored.state.ward_study.energy==4
		and restored.state.ward_study.ward.arms==39,"actual disk replays ward, energy and arm window after SIGKILL"):return
	print("WARD V1 RESUME ",JSON.stringify({"ticket":ticket,"frames_sha":Co.A.digest(restored.frames),
		"state_sha":Co.A.digest(restored.state)},"",true,true))
	press("fight")
	var duel:Control=host.active_duel
	check(is_instance_valid(duel) and duel.snapshot==restored.state and ward_footer_text(duel).contains("поздно для удара"),
		"exact reconstructed state is visible and retains the honest late message")
	duel.set_physics_process(false)
	check(duel.advance_seconds(1.0/C.HZ)==1 and host.session.resume_battle(ticket).frames.size()==36,"continued accepted next frame")
	check(host.session.view().phase=="battle" and host.session.view().contract_wins.is_empty(),"readback cannot settle a partial fight")
	var owned:Dictionary=host.session.view().owned
	for i in 220:
		if not is_instance_valid(host.active_duel):break
		if duel.advance_seconds(1.0/C.HZ)!=1:break
	var lost:Dictionary=host.session.view()
	check(not is_instance_valid(host.active_duel) and host.last_submission.get("ok",false)
		and lost.phase=="finished" and lost.outcome=="dead" and lost.contract_wins.is_empty()
		and lost.owned.keys()==owned.keys() and lost.pending.is_empty(),
		"real terminal death after resumed paid Ward replays and settles without granting a reward")
	discard_host()

func terminal(session:RefCounted,ticket:Dictionary,frames:Array)->Dictionary:
	return session.dispatch({"kind":"battle","run_id":ticket.run_id,"node":ticket.node,"challenge":ticket.challenge,"frames":frames})

func wal(profile:String,ticket:Dictionary)->String:
	return profile.path_join("battle_progress").path_join(ticket.challenge+".frames")

func files(path:String,prefix:="")->Dictionary:
	var proof:={}
	for f in DirAccess.get_files_at(path):
		proof[prefix+f]=FileAccess.get_sha256(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		proof.merge(files(path.path_join(d),prefix+d+"/"))
	return proof

func frame_for(tick:int,action:=0,aim:=1)->Dictionary:
	return {"tick":tick,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":aim,"aim_y":0,"action_bits":action}

func ordinary_control(ticket:Dictionary)->Array:
	var s:=Ward.initial(ticket)
	var played:Array=[]
	while s.outcome=="running" and s.tick<200:
		var t:=int(s.tick)+1
		var z:=C.hazard(s)
		var act:=0
		if s.phase=="warning" and z.from_tick==t:act=C.GUARD
		elif s.riposte_until>t:act=C.LIGHT
		var f:=frame_for(t,act)
		var step:=Ward.step(s,f)
		if not step.ok:return []
		played.append(f)
		s=step.state
	return played if s.outcome=="victory" else []

func genuine_death(ticket:Dictionary,mirror_second:=false)->Array:
	var s:=Ward.initial(ticket)
	var played:Array=[]
	while s.outcome=="running" and s.tick<220:
		var t:=int(s.tick)+1
		var f:=frame_for(t,Ward.OPCODE if t==35 else 0,-1 if mirror_second and t==2 else 1)
		var step:=Ward.step(s,f)
		if not step.ok:return []
		played.append(f)
		s=step.state
	return played if s.outcome=="death" else []

func accept_tape(session:RefCounted,ticket:Dictionary,tape:Array)->bool:
	for f:Dictionary in tape:
		if not session.record_battle_frame(f,ticket).ok:return false
	return true

func cross_profile_and_terminal()->void:
	var dir_a:=await begin_test("scope_a",true)
	if dir_a.is_empty():return
	var host_a:Node=host
	root.remove_child(host_a)
	var a:RefCounted=host_a.session
	var ta:Dictionary=a.challenge_ticket()
	var dir_b:=await begin_test("scope_b",true)
	if dir_b.is_empty():
		host_a.free()
		return
	var b:RefCounted=host.session
	var tb:Dictionary=b.challenge_ticket()
	var sa:Dictionary=a.view()
	var sb:Dictionary=b.view()
	check(ta.run_id==tb.run_id and ta.run_id=="ward_same_route" and sa.seed==sb.seed and sa.seed==0
		and sa.loadout==sb.loadout and sa.loadout.equipped.relic_1.base_id=="echo_seal"
		and sa.owned.keys()==sb.owned.keys() and ta.node==tb.node,
		"two independently earned identical loadouts/run/seed really collide in every old scope component")
	check(ta.challenge!=tb.challenge and ta[Ward.TICKET_KEY].genesis!=tb[Ward.TICKET_KEY].genesis
		and ta[Ward.TICKET_KEY].genesis.profile_id=="ward_study_scope_a"
		and tb[Ward.TICKET_KEY].genesis.profile_id=="ward_study_scope_b",
		"verified unique profile genesis fences identical launch intent and real boss tickets")
	check(ordinary_scopes["ward_study_scope_a"]==ordinary_scopes["ward_study_scope_b"],
		"both ordinary tickets (bare and equipped) retain the historical unextended challenge")
	var tape_a:=genuine_death(ta)
	var tape_b:=genuine_death(tb,true)
	if not check(not tape_a.is_empty() and not tape_b.is_empty() and tape_a!=tape_b
		and Co.A._combat(a._state,tape_a)=="death" and Co.A._combat(b._state,tape_a)=="death",
		"caller-only legal tape could genuinely settle without new opened/persisted evidence"):return
	var a_untouched:=files(dir_a)
	var b_untouched:=files(dir_b)
	check(not a.view().battle_resumable and not FileAccess.file_exists(wal(dir_a,ta))
		and terminal(a,ta,tape_a).error=="ward_study_battle_not_open" and files(dir_a)==a_untouched
		and a.view()==sa,"exact own legal terminal before battle_open rejected without writes")
	check(Co.A.reduce(Items.copy_v1(),a._state,{"kind":"battle","run_id":ta.run_id,"node":ta.node,
		"challenge":ta.challenge,"frames":tape_a}).error=="ward_study_battle_not_open",
		"pure route reducer separately refuses unopened Ward terminal")
	check(b.resume_battle(ta).error=="wrong_challenge" and terminal(b,ta,tape_a).error=="wrong_challenge"
		and files(dir_b)==b_untouched and b.view()==sb,"sibling ticket cannot open or settle and creates no rows or route state")
	var changed:=tb.duplicate(true)
	changed[Ward.TICKET_KEY].genesis=ta[Ward.TICKET_KEY].genesis
	check(b.resume_battle(changed).error=="wrong_challenge" and files(dir_b)==b_untouched,
		"same local challenge string with another genesis companion cannot open")
	check(a.resume_battle(ta).ok and b.resume_battle(tb).ok and a.view().battle_resumable and b.view().battle_resumable,
		"exact genuine tickets open independently")
	b_untouched=files(dir_b)
	check(terminal(b,tb,tape_a).error=="battle_progress_mismatch" and files(dir_b)==b_untouched,
		"retagged legal sibling trace cannot settle against empty accepted WAL")
	if not check(accept_tape(a,ta,tape_a) and accept_tape(b,tb,tape_b),"both real V1 tapes accepted row by row independently"):
		host_a.free()
		return
	var a_full:=FileAccess.get_file_as_bytes(wal(dir_a,ta))
	var b_full:=FileAccess.get_file_as_bytes(wal(dir_b,tb))
	check(a_full.size()==46*tape_a.size() and b_full.size()==46*tape_b.size()
		and a_full.slice(0,14)==b_full.slice(0,14) and a_full.slice(14,46)!=b_full.slice(14,46),
		"same 14 byte first input; different scope-derived SHA in the same 46 byte WAL row")
	b_untouched=files(dir_b)
	check(terminal(b,tb,tape_a).error=="battle_progress_mismatch" and files(dir_b)==b_untouched,
		"retagged sibling frames differ from the exact accepted terminal V1 tape")
	var slot:=wal(dir_b,tb)
	var file:=FileAccess.open(slot,FileAccess.WRITE)
	file.store_buffer(a_full)
	file.close()
	var substituted:=files(dir_b)
	check(terminal(b,tb,tape_a).error=="battle_progress_checksum" and files(dir_b)==substituted,
		"swapping even a full valid sibling WAL cannot survive scoped checksum")
	file=FileAccess.open(slot,FileAccess.WRITE)
	file.store_buffer(b_full)
	file.close()
	check(files(dir_b)==b_untouched,"test-only backup restored exact accepted B tape")
	var quarantine:=fixture_root.path_join("quarantine_trial_scope_b")
	if not check(DirAccess.rename_absolute(slot,quarantine)==OK,"test-only move of B WAL"):return
	var missing:=files(dir_b)
	check(terminal(b,tb,tape_b).error=="battle_progress_missing" and files(dir_b)==missing,
		"accepted-open journal with missing complete tape fails without writing a result")
	check(DirAccess.rename_absolute(quarantine,slot)==OK and files(dir_b)==b_untouched
		and b.open_session(dir_b,Items.copy_v1(),"ward_study_scope_b",[],true).ok,
		"restore test-only backup and reopen verified unchanged prefix")
	var lost_a:=terminal(a,ta,tape_a)
	var lost_b:=terminal(b,tb,tape_b)
	check(lost_a.ok and lost_b.ok and lost_a.outcome=="dead" and lost_b.outcome=="dead"
		and lost_a.owned.keys()==sa.owned.keys() and lost_b.owned.keys()==sb.owned.keys(),
		"exact opened matching tapes each settle once; no fabricated reward")
	var final_b:=files(dir_b)
	check(terminal(b,tb,tape_b).get("retry",false) and files(dir_b)==final_b,
		"settlement exact retry does not write or reward again")
	print("WARD GENESIS SEPARATION A=",ta.challenge," B=",tb.challenge," rows=",tape_a.size(),"/",tape_b.size())
	host_a.free()
	discard_host()

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or not DirAccess.dir_exists_absolute(args[0]):quit(2);return
	fixture_root=args[0]
	root.size=Vector2i(960,640)
	if args[1]=="prefix":
		var ready:=await run_probe("late_prefix",true)
		if not ready.get("ok",false) or failures>0:quit(1);return
		print("WARD V1 READY")
		while true:OS.delay_msec(1000)
	elif args[1]=="resume":
		await resume_process()
	elif args[1]=="binding":
		await cross_profile_and_terminal()
	elif args[1]=="source":
		var neutral:=C.initial_state("counter","quarry_boss")
		var opcode:={"tick":1,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":Ward.OPCODE}
		check(not Ward.step(neutral,opcode).ok and neutral==C.initial_state("counter","quarry_boss"),"historical V1 reducer cannot decode the new opcode")
		var early:=await run_probe("early")
		var late:=await run_probe("late")
		var guard:=await run_probe("guard")
		check(not early.is_empty() and not late.is_empty() and not guard.is_empty()
			and early.get("hp")==12 and early.get("riposte")==0 and late.get("hp")==6
			and guard.get("hp")==12 and guard.get("riposte",0)>52 and late.get("zone")==guard.get("zone")
			and guard.get("zone")==early.get("zone"),"same actual boss attack: early ward works but late ward strictly loses to base guard")
	else:quit(2);return
	print("WARD V1 TRIAL ",args[1]," checks=",checks," failures=",failures)
	quit(int(failures>0))
