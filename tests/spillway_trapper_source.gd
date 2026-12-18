extends "./spillway_campaign_ui.gd"
## Separate Linux hosted source lane; no game code, archive copy or profile migration.
const TrapperWaterReplay := preload("res://training/spillway_probe/replay.gd")

func tap_hub(id:String)->bool:
	if not check(viewport_focus(id),"stock focus for "+id):return false
	press_key(KEY_ENTER)
	await wait_ui()
	return true

func naked_trapper_ticket(v:Dictionary, expected:String)->bool:
	var t:Variant=v.get("ticket")
	var loadout:Variant=v.get("loadout")
	return v.get("archetype")=="trapper" and v.get("threat")==0 and v.get("seed")==5 \
		and t is Dictionary and t.size()==5 and t.get("origin")=="trapper" and t.get("encounter")==expected \
		and t.get("run_id")==v.run_id and not t.get("challenge","").is_empty() \
		and loadout is Dictionary and loadout.get("equipped")=={} and loadout.get("rating")==0

func light_frame(s:Dictionary)->Dictionary:
	# The stock fixture control from combat_elite.gd; no role-specific bypass.
	var ax:int=signi(s.enemy_x-s.x)
	var ay:int=signi(s.enemy_y-s.y)
	if ax==0 and ay==0:ax=1
	var x:int=ax if absi(s.enemy_x-s.x)>160 else 0
	var y:int=-signi(s.y)
	if s.phase in ["warning","active"]:
		x=0
		y=int(s.y<s.strike_y+129)
	return {"tick":s.tick+1,"actor_id":C.PLAYER,"move_x":x,"move_y":y,"aim_x":ax,"aim_y":ay,"action_bits":C.LIGHT}

func trapper_ingress()->bool:
	if not check(naked_trapper_ticket(host.session.view(),"fixture") and viewport_focus("fight"),"actual naked T0 Trapper ingress ticket"):return false
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel) and duel.snapshot.archetype=="trapper","stock Fight opens Trapper, not Counter"):return false
	duel.set_physics_process(false)
	await wait_ui()
	var tape:Array=[]
	for i:int in range(209):
		var f:=light_frame(duel.snapshot)
		pad_axis(JOY_AXIS_LEFT_X,f.move_x)
		pad_axis(JOY_AXIS_LEFT_Y,f.move_y)
		pad_axis(JOY_AXIS_RIGHT_X,f.aim_x)
		pad_axis(JOY_AXIS_RIGHT_Y,f.aim_y)
		joy_pair(JOY_BUTTON_A,ECHO_SEAT)
		if not check(duel.advance_seconds(1.0/C.HZ)==1 and host.session._typed_equal(duel.last_frame,f),"accepted real fixture input t%d"%f.tick):return false
		tape.append(f)
		if not is_instance_valid(host.active_duel):break
	var replay:=C.replay("trapper",tape,"fixture")
	var v:Dictionary=host.session.view()
	return check(tape.size()==209 and replay.ok and replay.state.hp==12 and replay.state.outcome=="victory" \
		and v.phase=="choose" and v.last_battle=="victory" and host.last_submission.get("ok",false), \
		"physical fixture tape reaches actual settled victory and independent replay")

func coast_frames()->Array:
	var out:Array=[]
	for i:int in range(1,57):
		var move:=Vector2i.DOWN if i<=5 else (Vector2i.RIGHT if i<=52 else Vector2i.UP)
		out.append({"tick":i,"actor_id":C.PLAYER,"move_x":move.x,"move_y":move.y,"aim_x":move.x,"aim_y":move.y,"action_bits":0})
	return out

func no_legacy_slots(user:String)->bool:
	for path:String in [user.path_join("expedition_v2"),user.path_join(Launcher.CAMPAIGN_HOME)]:
		if DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path):return false
	return true

func record_trapper(slot:String,user:String)->bool:
	if not check(no_legacy_slots(user) and not DirAccess.dir_exists_absolute(slot),"fresh test-owned app data and no legacy profile"):return false
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(option!=null and not is_instance_valid(host.desk),"actual opt-in chooser"):return false
	option.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	var confirm:=row("water_confirm")
	if not check(confirm!=null and not DirAccess.dir_exists_absolute(slot),"no pilot before explicit Create"):return false
	confirm.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	if not check(host.session is Water and host.session.view().phase=="hub","created only the admitted opt-in Water slot"):return false
	if not await tap_hub("origin_trapper") or not await tap_hub("launch"):return false
	var start:Dictionary=host.session.view()
	if not check(start.archetype=="trapper" and start.seed==5 and start.loadout.equipped.is_empty() \
		and start.choices.map(func(v):return v.id)==["floodgate","gallery"],"chosen real Trapper and zero kit in the frozen route"):return false
	if not await tap_hub("room_floodgate") or not await trapper_ingress() or not await tap_hub("room_beacon"):return false
	var v:Dictionary=host.session.view()
	if not check(v.phase=="offer" and v.offers.size()==2,"tracked real beacon options"):return false
	var banked:String=v.offers[0].instance_id
	if not await tap_hub("item_"+banked) or not await tap_hub("accept") or not await tap_hub("room_spillway"):return false
	var co:Water=host.session
	var t:=co.crossing_ticket()
	var before:=manifest(slot)
	var seq:int=co._route_seq
	var expected:=coast_frames()
	if not check(before.ok and co.view().phase==Water.PHASE_WATER and co.challenge_ticket().is_empty() \
		and t.get("origin")=="trapper" and focus_is(Candidate.CROSSING_ROW),"genuine Trapper crossing ticket, no ordinary battle ticket"):return false
	var wrong:=t.duplicate(true)
	wrong.origin="counter"
	var refused:=co.dispatch({"kind":"water_complete","ticket":wrong,"frames":expected})
	if not check(refused.get("error")=="water_wrong_ticket" and manifest(slot)==before and co._route_seq==seq,"foreign origin cannot complete even a good tape"):return false
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	var room:Control=host._crossing
	if not check(entered(room) and room._seat==ECHO_SEAT and room.state.body.archetype=="trapper","actual pad mounts t0 Trapper room"):return false
	room.manual=true
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	joy(JOY_BUTTON_DPAD_DOWN,true,ECHO_SEAT)
	for i:int in range(1,57):
		if i==6:
			joy(JOY_BUTTON_DPAD_DOWN,false,ECHO_SEAT)
			joy(JOY_BUTTON_DPAD_RIGHT,true,ECHO_SEAT)
		if i==53:
			joy(JOY_BUTTON_DPAD_RIGHT,false,ECHO_SEAT)
			joy(JOY_BUTTON_DPAD_UP,true,ECHO_SEAT)
		if not check(room.step(),"actual water viewport input t%d"%i):return false
		if i==25 and not check(room.paint_state().y==120 and room.paint_state().hp==12,"real first active water stays south of the bank edge"):return false
	joy(JOY_BUTTON_DPAD_UP,false,ECHO_SEAT)
	await wait_ui()
	var after:=manifest(slot)
	v=co.view()
	var crossing:=disk_event(slot,seq+1)
	var receipt:Dictionary=v.get("crossing_receipt",{})
	var played:=TrapperWaterReplay.replay("trapper",crossing.get("frames",[]))
	if not check(after.ok and co._route_seq==seq+1 and not is_instance_valid(host._crossing) and focus_is("room_breach") \
		and v.choices.map(func(x):return x.id)==["breach"] and v.owned.size()==1 and v.owned.has(banked) \
		and v.pending.is_empty() and v.receipts.is_empty() and v.contract_wins.is_empty() \
		and crossing.get("kind")=="water_complete" and co._typed_equal(crossing.get("ticket"),t) \
		and co._typed_equal(crossing.get("frames"),expected) and played.ok and played.result=="crossed" \
		and played.tick==56 and played.view.hp==12 and played.view.x==552 and played.view.y==24 \
		and receipt=={"challenge":t.challenge,"ticks":56,"tape_sha":Stock.A.digest(expected),"next":"breach"} \
		and after.rows.size()==before.rows.size()+2 and before.rows.keys().all(func(k):return before.rows[k]==after.rows.get(k)), \
		"one exact physical Trapper t56/HP12 crossing, replays and grants no staged loot"):return false
	if not await tap_hub("room_breach"):return false
	return check(boss_view(co.view()) and focus_is("fight") and not is_instance_valid(host.active_duel) \
		and no_legacy_slots(user),"authentic naked Trapper T0 boss ticket, no combat opened and no legacy profiles")

func boss_view(v:Dictionary)->bool:
	return naked_trapper_ticket(v,"quarry_boss") and v.phase=="battle" and v.node=="breach" \
		and not v.battle_resumable and v.crossing_ticket.is_empty() and v.crossing_receipt.get("ticks")==56 \
		and v.crossing_receipt.get("next")=="breach" and v.crossing_receipt.get("challenge")!=v.ticket.challenge \
		and v.owned.size()==1 and v.pending.is_empty() and v.contract_wins.is_empty()

func cold_trapper(slot:String,user:String)->bool:
	var before:=manifest(slot)
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(before.ok and option!=null and option.text.begins_with("Продолжить") \
		and not is_instance_valid(host.desk) and manifest(slot)==before,"fresh chooser can inspect the completed route without writes"):return false
	option.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	if not check(host.session is Water,"cold opens same isolated authority"):return false
	var co:Water=host.session
	var v:=co.view()
	var enter:=disk_event(slot,co._route_seq)
	var crossed:=disk_event(slot,co._route_seq-1)
	return check(boss_view(v) and focus_is("fight") and not is_instance_valid(host.active_duel) \
		and enter=={"kind":"enter","from":"spillway","to":"breach","run_id":v.run_id} \
		and crossed.get("kind")=="water_complete" and co._typed_equal(crossed.get("frames"),coast_frames()) \
		and crossed.get("ticket",{}).get("origin")=="trapper" \
		and v.crossing_receipt.tape_sha==Stock.A.digest(coast_frames()) \
		and manifest(slot)==before and no_legacy_slots(user),"cold retains exact crossing and T0 ticket, no battle, duplicate reward, or write")

# The ordinary Trapper policy from tests/combat_boss.gd, applied from the
# already-authenticated naked T0 ticket. Never treats planned frames as live input.
func ordinary_mine_frame(s:Dictionary)->Dictionary:
	var ax:int=signi(s.enemy_x-s.x)
	var ay:int=signi(s.enemy_y-s.y)
	if ax==0 and ay==0:ax=1
	var f:Dictionary={"tick":s.tick+1,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":ax,"aim_y":ay,"action_bits":0}
	var z:=C.hazard(s)
	var span:=maxi(absi(s.enemy_x-s.x),absi(s.enemy_y-s.y))
	if s.phase=="approach" and s.mine_placed<0 and span>340 and f.tick>=s.mine_ready:f.action_bits=C.PLACE
	if s.phase in ["recover","relocate"]:
		f.move_x=-signi(s.x)
		f.move_y=-signi(s.y)
	elif not z.is_empty() and C.contains(z,s.x,s.y):
		if z.shape=="strip" and z.half_x<z.half_y:f.move_x=-1
		else:f.move_y=1
	return f

func plan_trapper_boss(initial:Dictionary)->Array:
	var s:=initial.duplicate(true)
	var frames:Array=[]
	while s.outcome=="running" and s.tick<800:
		var frame:=ordinary_mine_frame(s)
		var step:=C.step(s,frame)
		if not step.ok:return []
		frames.append(frame)
		s=step.state
	return frames if s.outcome=="victory" else []

func tr_mount(slot:String,finished:bool)->bool:
	var before:=manifest(slot)
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(before.ok and option!=null and option.text.begins_with("Продолжить") \
		and not is_instance_valid(host.desk) and manifest(slot)==before,"actual cold pilot chooser reads the closed or pending run before selecting"):return false
	option.grab_focus()
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	if not check(host.session is Water and is_instance_valid(host.desk) and host.desk.visible \
		and not is_instance_valid(host.active_duel) and manifest(slot)==before,"cold mount itself opens no arena or durable record"):return false
	return focus_is("camp" if finished else "fight")

func result_trapper(v:Dictionary, expected_item:Dictionary, cmd:Dictionary, water:Dictionary)->bool:
	if not v.get("ok",false) or v.phase!="finished" or v.outcome!="boss_victory" or v.last_battle!="victory" \
		or v.archetype!="trapper" or v.threat!=0 or v.seed!=5 or v.node!="breach" or v.run_id!=cmd.run_id \
		or v.contract_wins!={cmd.run_id:"close_sluice"} or v.battle_resumable or not v.ticket.is_empty() \
		or not v.crossing_ticket.is_empty() or v.crossing_receipt!=water or water.get("ticks")!=56 \
		or water.get("challenge")==cmd.challenge or not v.loadout.equipped.is_empty() or v.loadout.rating!=0 \
		or not v.pending.is_empty() or not v.wear.is_empty() or v.owned.size()!=2 or v.receipts.size()!=2 \
		or expected_item.is_empty() or expected_item.get("drop_id")!="w1_breach":return false
	var found:Dictionary=v.receipts[0]
	var evac:Dictionary=v.receipts[1]
	var id:String=expected_item.instance_id
	var command_sha:=Stock.A.digest(cmd)
	return found.kind=="found" and evac.kind=="evacuate" and found.run_id==v.run_id and evac.run_id==v.run_id \
		and found.op_id=="rt_"+Stock.A.digest([Stock.A.ADAPTER,command_sha,"found"]) \
		and evac.op_id=="rt_"+Stock.A.digest([Stock.A.ADAPTER,command_sha,"evacuate"]) \
		and found.outcome.pending==id and evac.outcome.secured_now==[id] \
		and evac.outcome.lost.is_empty() and evac.outcome.wear.is_empty() and v.owned.get(id)==expected_item

func drive_trapper_boss(duel:Control, f:Dictionary)->bool:
	pad_axis(JOY_AXIS_LEFT_X,f.move_x)
	pad_axis(JOY_AXIS_LEFT_Y,f.move_y)
	pad_axis(JOY_AXIS_RIGHT_X,f.aim_x)
	pad_axis(JOY_AXIS_RIGHT_Y,f.aim_y)
	if f.action_bits==C.PLACE:joy_pair(JOY_BUTTON_Y,ECHO_SEAT)
	elif f.action_bits!=0:return false
	return duel.advance_seconds(1.0/C.HZ)==1 and host.session._typed_equal(duel.last_frame,f)

func live_trapper_boss(slot:String,user:String)->bool:
	if not await tr_mount(slot,false):return false
	var co:Water=host.session
	var v:=co.view()
	var seq:int=co._route_seq
	var before:=manifest(slot)
	var old_meta:=Stock.Store.load(slot.path_join("route/ledger"))
	var expected_items:=Stock.A._drops(co._state,FixtureItems.copy_v1())
	if not check(boss_view(v) and before.ok and old_meta.ok and expected_items.size()==1 \
		and not v.owned.has(expected_items[0].instance_id) and no_legacy_slots(user),"fresh real naked T0 boss entry with no already granted Heart trophy"):return false
	var ticket:Dictionary=v.ticket
	var duel:=await mount_real_boss()
	var initial:=C.initial_state("trapper","quarry_boss",0)
	if not check(duel!=null and duel._frames.is_empty() and duel.snapshot==initial \
		and co._route_seq==seq+1 and co.view().battle_resumable \
		and disk_event(slot,seq+1)=={"kind":"battle_open","run_id":ticket.run_id,"node":"breach","challenge":ticket.challenge}, \
		"actual arena opens authorized Trapper at exact t0, once"):return false
	var planned:=plan_trapper_boss(initial)
	var early_check:=C.replay("trapper",planned,"quarry_boss",0)
	if not check(planned.size()==395 and early_check.ok and early_check.state.outcome=="victory" \
		and early_check.state.hp==12 and early_check.state.boss_phase==1, \
		"independent fixed ordinary mine solver is a plan, not a played tape"):return false
	var actual:Array=[]
	var emitted:Array[Dictionary]=[]
	var mined:Array[int]=[]
	var damage:=0
	var saw_shift:=false
	var saw_lunge:=false
	duel.challenge_finished.connect(func(payload:Dictionary):emitted.append(payload.duplicate(true)))
	for f:Dictionary in planned:
		if not check(drive_trapper_boss(duel,f),"one actual accepted controller frame t%d"%f.tick):return false
		actual.append(duel.last_frame.duplicate(true))
		for e:Dictionary in duel.last_events:
			if e.kind=="phase_shift":saw_shift=true
			if e.kind=="active" and e.skill_id=="quarry_impale":saw_lunge=true
			if e.kind=="damage" and e.source==C.MINE and e.target==C.ENEMY and e.skill_id=="mine":
				if not check(e.amount==6 and "prearmed" in e.tags,"real ordinary mine entry, not stock damage adjustment"):return false
				mined.append(e.tick)
				damage+=e.amount
		if f.tick==4:
			var four:=manifest(slot)
			var incomplete:Dictionary={"kind":"battle","run_id":ticket.run_id,"node":"breach","challenge":ticket.challenge,"frames":actual.duplicate(true)}
			if not check(co.dispatch(incomplete).get("error")=="invalid_or_incomplete_replay" \
				and co._route_seq==seq+1 and manifest(slot)==four,"four valid accepted prefix frames do not settle the boss"):return false
	var finished:Dictionary=duel.snapshot.duplicate(true)
	var replay:=C.replay("trapper",actual,"quarry_boss",0)
	var cmd:=disk_event(slot,seq+2)
	var after:=manifest(slot)
	var settled:=co.view()
	var final_meta:=Stock.Store.load(slot.path_join("route/ledger"))
	var canonical:Dictionary={"kind":"battle","run_id":ticket.run_id,"node":"breach","challenge":ticket.challenge,"frames":actual}
	if not check(saw_shift and saw_lunge and mined.size()==5 and damage==30 and framed_completion(emitted,canonical,cmd,co) \
		and replay.ok and replay.state==finished and finished==early_check.state and finished.tick==395 and finished.hp==12 \
		and not is_instance_valid(host.active_duel) and host.last_submission.get("ok",false) and focus_is("camp"), \
		"actual Duel settles once after five ordinary mines, both boss phases and a real lunge, same as the cold-capable tape"):return false
	if not check(after.ok and before.rows.keys().all(func(k):return before.rows[k]==after.rows.get(k)) \
		and final_meta.ok and final_meta.generation==old_meta.generation+2 and final_meta.receipt==settled.receipts[1] \
		and co._route_seq==seq+2 and result_trapper(settled,expected_items[0],cmd,v.crossing_receipt) \
		and v.owned.keys().all(func(id):return settled.owned.get(id)==v.owned[id]) and no_legacy_slots(user), \
		"exact open plus terminal journal, two Meta operations, one Heart item, Beacon and crossing retained"):return false
	if not verify_boss_rows(slot,ticket,actual,finished,"victory"):return false
	var repeat:=co.dispatch(cmd)
	if not check(repeat.get("retry",false) and co.view()==settled and manifest(slot)==after \
		and co._route_seq==seq+2,"exact named challenge terminal retry writes nothing or duplicates the item"):return false
	var wal:="route/battle_progress/"+str(ticket.challenge)+".frames"
	print("SPILLWAY TRAPPER BOSS LIVE ticks=",finished.tick," hp=",finished.hp," mine_ticks=",mined," damage=",damage, \
		" tape_sha=",Stock.A.digest(actual)," wal_sha=",after.rows[wal]," reward=",str(expected_items[0].instance_id))
	return true

func framed_completion(emitted:Array[Dictionary], canonical:Dictionary, persisted:Dictionary, co:Water)->bool:
	return emitted.size()==1 and co._typed_equal(emitted[0],canonical) and co._typed_equal(persisted,canonical)

func cold_trapper_boss(slot:String,user:String)->bool:
	var before:=manifest(slot)
	if not await tr_mount(slot,true):return false
	var co:Water=host.session
	var v:=co.view()
	var seq:int=co._route_seq
	var cmd:=disk_event(slot,seq)
	var opened:=disk_event(slot,seq-1)
	var expected:=Stock.A._drops(co._state,FixtureItems.copy_v1())
	if not check(cmd.get("kind")=="battle" and cmd.get("node")=="breach" and cmd.get("frames",[]).size()==395 \
		and opened=={"kind":"battle_open","run_id":cmd.run_id,"node":"breach","challenge":cmd.challenge} \
		and expected.size()==1 and result_trapper(v,expected[0],cmd,v.crossing_receipt) \
		and v.crossing_receipt.tape_sha==Stock.A.digest(coast_frames()) and no_legacy_slots(user), \
		"fresh chooser finishes exact original opt-in Trapper terminal and same earned item"):return false
	var ticket:Dictionary={"run_id":cmd.run_id,"node":"breach","challenge":cmd.challenge,"origin":"trapper","encounter":"quarry_boss"}
	var proof:=C.replay("trapper",cmd.frames,"quarry_boss",0)
	if not check(proof.ok and proof.state.tick==395 and proof.state.hp==12 and proof.state.outcome=="victory" \
		and proof.state.boss_phase==1,"independent restore confirms actual 395-tick Trapper tape"):return false
	if not verify_boss_rows(slot,ticket,cmd.frames,proof.state,"victory"):return false
	var repeat:=co.dispatch(cmd)
	return check(repeat.get("retry",false) and co.view()==v and co._route_seq==seq and manifest(slot)==before \
		and no_legacy_slots(user),"cold exact duplicate no-write and no second reward")

func _run()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=2 or OS.get_name()!="Linux" or argv[0] not in ["record","cold","battle","settled"]:quit(2);return
	var fence:=argv[1].simplify_path()
	var data:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	if not fence.is_absolute_path() or fence!=OS.get_environment("ARPG_WATER_TRAPPER_ROOT") \
		or not fence.get_file().begins_with("arpg-water-trapper.") or not Water._safe_chain(fence) \
		or data!=fence.path_join("data") or not user.begins_with(data+"/"):quit(2);return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	var slot:=Water.profile_slot()
	var ok:=false
	match argv[0]:
		"record":ok=await record_trapper(slot,user)
		"cold":ok=await cold_trapper(slot,user)
		"battle":ok=await live_trapper_boss(slot,user)
		"settled":ok=await cold_trapper_boss(slot,user)
	var scope:="T0-unopened" if argv[0] in ["record","cold"] else "T0-victory-395"
	if ok and failures==0:
		print("SPILLWAY TRAPPER SOURCE %s checks=%d failures=0 entry_trapper=true crossing_ticks=56 crossing_hp=12 boss=%s"%[argv[0],checks,scope])
	else:
		printerr("SPILLWAY TRAPPER SOURCE FAIL %s checks=%d failures=%d"%[argv[0],checks,failures])
	quit(0 if ok and failures==0 else 1)
