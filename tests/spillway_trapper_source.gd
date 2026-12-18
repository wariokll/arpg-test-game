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

func _run()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=2 or OS.get_name()!="Linux" or argv[0] not in ["record","cold"]:quit(2);return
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
	if argv[0]=="record":ok=await record_trapper(slot,user)
	else:ok=await cold_trapper(slot,user)
	print("SPILLWAY TRAPPER SOURCE %s checks=%d failures=%d entry_trapper=true crossing_ticks=56 crossing_hp=12 boss=T0-unopened"%[argv[0],checks,failures])
	quit(0 if ok and failures==0 else 1)
