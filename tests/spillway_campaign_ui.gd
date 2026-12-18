extends "./spillway_campaign_journal.gd"
const CandidateScene:=preload("res://training/spillway_probe/campaign_main.tscn")
const Candidate:=preload("res://training/spillway_probe/campaign_launcher.gd")
const Hub:=preload("res://ui/hub/hub.gd")
const ECHO_SEAT:=6
const BossProgress:=preload("res://core/expedition/battle_progress.gd")

class FixedHub extends Hub:
	func _launch_entropy()->PackedByteArray:
		# Stable offered branches for the viewport test; no production seed or command.
		return "05000000040000000000000000000000".hex_decode()

class FixedCandidate extends Candidate:
	func _prepare_crossing_desk(b:Control)->void:
		if session is Water:b.set_script(FixedHub)

func wait_ui()->void:
	for i:int in range(3):await process_frame

func press_key(code:Key)->void:
	key_to_room(code,true)
	key_to_room(code,false)

func joy(code:JoyButton,down:bool,device:int)->void:
	var e:=InputEventJoypadButton.new()
	e.button_index=code
	e.pressed=down
	e.device=device
	root.push_input(e,true)

func joy_pair(code:JoyButton,device:int)->void:
	joy(code,true,device)
	joy(code,false,device)

func row(id:String)->Button:
	for b:Button in host._rows:
		if b.get_meta("profile_id","")==id:return b
	return null

func focus_is(id:String)->bool:
	var focus:=root.gui_get_focus_owner()
	return is_instance_valid(focus) and focus.get_meta("hub_id","")==id

func viewport_focus(id:String)->bool:
	var b:Button=host.desk._buttons.get(id)
	if not is_instance_valid(b):return false
	host.desk._scroll.ensure_control_visible(b)
	b.grab_focus()
	return true

func boot()->void:
	host=CandidateScene.instantiate()
	host.set_script(FixedCandidate)
	root.add_child(host)
	await wait_ui()

func entered(d:Control)->bool:
	return is_instance_valid(d) and d.paint_state().tick==0 and not d.begun and d.accepted_frames().is_empty()

func create_and_leave(slot:String)->bool:
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(option!=null and not is_instance_valid(host.desk) and root.gui_get_focus_owner().text=="Обычный профиль","real selectable pilot with ordinary default"):return false
	option.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	if not check(row("water_confirm")!=null and not DirAccess.dir_exists_absolute(slot),"explicit confirmation, no profile write"):return false
	press_key(KEY_ESCAPE)
	await wait_ui()
	option=row(Candidate.WATER_ROW)
	if not check(option!=null and root.gui_get_focus_owner()==option and not DirAccess.dir_exists_absolute(slot),"cancel restores exact pilot row, no creation"):return false
	press_key(KEY_ENTER)
	await wait_ui()
	var initial:=row("water_confirm")
	if not check(initial!=null,"real Create row"):return false
	initial.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	if not check(host.session is Water and host.session.view().phase=="hub" and host.session._route_seq==1,"new profile only after explicit acceptance"):return false
	if not check(viewport_focus("launch"),"actual standard Launch button"):return false
	press_key(KEY_ENTER)
	await wait_ui()
	var s:Dictionary=host.session.view()
	if not check(s.seed==5 and s.choices.map(func(v):return v.id)==["floodgate","gallery"],"test-only entropy enters true normal route"):return false
	press("room_floodgate")
	if not await fight_desk("fixture"):return false
	press("room_beacon")
	var beacon:Dictionary=host.session.view()
	press("item_"+str(beacon.offers[0].instance_id))
	press("accept")
	if not check(viewport_focus("room_spillway") and host.desk._buttons.room_spillway.text.contains("Водная переправа"),"new route advertises actual water branch"):return false
	press_key(KEY_ENTER)
	await wait_ui()
	var disk:=manifest(slot)
	var water:Dictionary=host.session.crossing_ticket()
	if not check(disk.ok and focus_is(Candidate.CROSSING_ROW) and not water.is_empty() and host.session.challenge_ticket().is_empty(),
		"entered crossing without legacy battle: phase=%s focus=%s available=%s crossing=%s battle=%s" % [host.desk._stage,root.gui_get_focus_owner(),host.desk.campaign_crossing_available,not water.is_empty(),not host.session.challenge_ticket().is_empty()]):return false
	press_key(KEY_ENTER)
	await wait_ui()
	var room_view:Control=host._crossing
	if not check(entered(room_view) and room_view.device==0 and room_view._seat==-1 and not host.desk.visible,"keyboard open does not start a tick"):return false
	room_view.manual=true
	press_key(KEY_ENTER)
	key_to_room(KEY_D,true)
	var stepped:bool=room_view.step()
	key_to_room(KEY_D,false)
	if not check(stepped and room_view.paint_state().tick==1,"actual keyboard movement"):return false
	press_key(KEY_ESCAPE)
	await wait_ui()
	return check(not is_instance_valid(host._crossing) and host.desk.visible and focus_is(Candidate.CROSSING_ROW) \
		and host.session.crossing_ticket()==water and manifest(slot)==disk,"keyboard Back discards local tape, not verified entrance")

func continue_and_cross(slot:String)->bool:
	var disk:=manifest(slot)
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(disk.ok and option!=null and option.text.begins_with("Продолжить") and manifest(slot)==disk,"another process offers Continue without write"):return false
	option.grab_focus()
	joy(JOY_BUTTON_A,true,ECHO_SEAT)
	joy(JOY_BUTTON_A,false,0)
	if not check(not is_instance_valid(host.desk),"foreign release does not select profile"):return false
	joy(JOY_BUTTON_A,false,ECHO_SEAT)
	await wait_ui()
	var water:Dictionary=host.session.crossing_ticket()
	if not check(focus_is(Candidate.CROSSING_ROW) and not water.is_empty() and manifest(slot)==disk,"Continue restores verified entry, no partial tape"):return false
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	var first:Control=host._crossing
	if not check(entered(first) and first._seat==ECHO_SEAT,"same pad mounts room at t0 without starting it"):return false
	first.manual=true
	joy_pair(JOY_BUTTON_A,0)
	joy_pair(JOY_BUTTON_BACK,0)
	if not check(entered(first) and host._crossing==first,"foreign pad cannot start or close"):return false
	joy_pair(JOY_BUTTON_BACK,ECHO_SEAT)
	await wait_ui()
	if not check(not is_instance_valid(host._crossing) and focus_is(Candidate.CROSSING_ROW) and manifest(slot)==disk,"seated pad Back preserves entry and restores exact row"):return false
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	var actual:Control=host._crossing
	if not check(entered(actual),"fresh attempt has zero input"):return false
	actual.manual=true
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	joy(JOY_BUTTON_DPAD_RIGHT,true,ECHO_SEAT)
	var seq:int=host.session._route_seq
	var steps:=true
	for t:int in range(1,40):
		if t==24:joy(JOY_BUTTON_B,true,ECHO_SEAT)
		if t==25:joy(JOY_BUTTON_B,false,ECHO_SEAT)
		steps=actual.step() and steps
	joy(JOY_BUTTON_DPAD_RIGHT,false,ECHO_SEAT)
	await wait_ui()
	var v:Dictionary=host.session.view()
	var after:=manifest(slot)
	if not check(steps and after.ok and not is_instance_valid(host._crossing) and host._crossing_reply.get("ok",false) \
			and host.session._route_seq==seq+1 and v.phase=="choose" and v.crossing_receipt.ticks==39 \
			and v.choices.map(func(x):return x.id)==["breach"] and focus_is("room_breach"),"actual pad tape confirms one crossing and focuses the only route"):return false
	var event:=disk_event(slot,seq+1)
	var grown:Array=after.rows.keys().filter(func(rel):return not disk.rows.has(rel))
	if not check(event.get("kind")=="water_complete" and event.ticket==water and event.frames.size()==39 \
			and event.frames[23].action_bits==C.DASH and grown.size()==2 \
			and disk.rows.keys().all(func(rel):return after.rows.get(rel)==disk.rows[rel]),"one actual captured tape; no old file, loot or WAL changed"):return false
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	return check(host.session.challenge_ticket().get("encounter")=="quarry_boss" and focus_is("fight"),"real row reaches authenticated Разлом")

func open_existing_in_candidate(label:String,dir:String,ward:bool)->bool:
	var candidates:Array=[]
	for b:Button in host._rows:
		if b.text==label:candidates.append(b)
	if not check(candidates.size()==1,"existing profile remains explicitly available"):return false
	candidates[0].grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	var v:Dictionary=host.session.view()
	return check(is_instance_valid(host.desk) and host.session._root==dir and host.server_ward_study==ward and not host.session is Water \
		and v.get("phase")=="finished" and v.get("outcome")=="boss_victory","existing chooser mounts the unchanged genuine reader")

func probe_cold(slot:String)->bool:
	var before:=manifest(slot)
	var stock:=Main.instantiate()
	root.add_child(stock)
	await wait_ui()
	var unchanged:=not is_instance_valid(stock.desk)
	for b:Button in stock._rows:
		unchanged=unchanged and b.get_meta("profile_id","")!=Candidate.WATER_ROW and not b.text.contains("Водная переправа")
	stock.free()
	if not check(before.ok and unchanged,"shipped main still never advertises pilot"):return false
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	var ordinary:=user.path_join("expedition_v2")
	var archive:=user.path_join(Launcher.CAMPAIGN_HOME).path_join(Launcher.CAMPAIGN_ID)
	var old_stock:=manifest(ordinary)
	var old_campaign:=manifest(archive)
	if not check(old_stock.ok and old_campaign.ok,"both genuine old profiles staged"):return false
	await boot()
	if not await open_existing_in_candidate("Обычный профиль",ordinary,false):return false
	host.free()
	await boot()
	if not await open_existing_in_candidate("Продолжить экспедицию",archive,true):return false
	host.free()
	if not check(manifest(ordinary)==old_stock and manifest(archive)==old_campaign and manifest(slot)==before,"old choices leave all three profiles byte-exact"):return false
	await boot()
	var choice:=row(Candidate.WATER_ROW)
	if not check(choice!=null and choice.text.begins_with("Продолжить"),"candidate alone offers isolated Continue"):return false
	choice.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	return check(host.session.challenge_ticket().get("encounter")=="quarry_boss" and host.session.view().crossing_receipt.ticks==39 \
		and focus_is("fight") and manifest(slot)==before,"cold real menu reopens boss route without regrant, crossing replay or write")

func open_race_room()->Control:
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(option!=null and option.text.begins_with("Продолжить"),"real independent Continue row"):return null
	option.grab_focus()
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	if not check(host.session is Water and focus_is(Candidate.CROSSING_ROW),"independent coordinator restores committed entrance"):return null
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	var current:Control=host._crossing
	if not check(entered(current) and current._seat==ECHO_SEAT,"independent room mounted at zero"):return null
	current.manual=true
	return current

func race_tape(view:Control)->Array:
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	joy(JOY_BUTTON_DPAD_RIGHT,true,ECHO_SEAT)
	var steps:=true
	for t:int in range(1,40):
		if t==24:joy(JOY_BUTTON_B,true,ECHO_SEAT)
		if t==25:joy(JOY_BUTTON_B,false,ECHO_SEAT)
		steps=view.step() and steps
	joy(JOY_BUTTON_DPAD_RIGHT,false,ECHO_SEAT)
	var frames:Array=view.accepted_frames()
	if not check(steps and view.paint_state().result=="crossed" and frames.size()==39 and frames[23].action_bits==C.DASH,
			"actual seated pad emits canonical winning tape"):return []
	return frames

func race_replay(slot:String)->bool:
	var original:=manifest(slot)
	var room_a:=await open_race_room()
	if not check(original.ok and is_instance_valid(room_a) and manifest(slot)==original,"A holds genuine crossing without any write"):return false
	var a:Control=room_a
	var host_a:Node=host
	var co_a:Water=host_a.session
	var t:Dictionary=co_a.crossing_ticket()
	host_a.process_mode=Node.PROCESS_MODE_DISABLED
	a.hide()
	var room_b:=await open_race_room()
	if not check(is_instance_valid(room_b) and host.session!=co_a and host.session.crossing_ticket()==t and manifest(slot)==original,
			"B is an independent reader of the exact same committed entrance"):return false
	var frames_b:=race_tape(room_b)
	if frames_b.is_empty():return false
	await wait_ui()
	var cleared:=manifest(slot)
	var co_b:Water=host.session
	var released:=co_b.view()
	if not check(cleared.ok and cleared!=original and focus_is("room_breach") and released.get("phase")=="choose" \
			and host.desk._notice.contains("Переправа пройдена") and host._released_crossing(host._crossing_reply,t,frames_b),
			"B release really receives the success text and next route focus"):return false
	var cmd:=disk_event(slot,co_b._route_seq)
	if not check(cmd.get("kind")=="water_complete" and co_b._typed_equal(cmd.get("frames"),frames_b),
			"B actually committed the independently captured tape"):return false
	var exact:=co_b.dispatch(cmd)
	if not check(exact.get("retry",false) and host._released_crossing(exact,t,frames_b) and manifest(slot)==cleared,
			"ordinary exact retry while still at released choice remains a confirmation"):return false
	var bad:=exact.duplicate(true)
	bad.crossing_receipt.tape_sha="a".repeat(64)
	if not check(not host._released_crossing(bad,t,frames_b),"receipt digest mismatch alone cannot authorize success"):return false
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	var advanced:=manifest(slot)
	var boss:=co_b.view()
	if not check(advanced.ok and advanced!=cleared and boss.get("phase")=="battle" and boss.get("node")=="breach" \
			and boss.get("ticket",{}).get("encounter")=="quarry_boss" and focus_is("fight"),
			"B genuinely enters the boss before A sends its own completion"):return false
	host.free()
	host=host_a
	host_a.process_mode=Node.PROCESS_MODE_INHERIT
	a.show()
	await wait_ui()
	if not check(entered(a) and co_a.crossing_ticket()==t,"A still owns the genuine earlier crossing view and empty local tape"):return false
	var frames_a:=race_tape(a)
	if frames_a.is_empty():return false
	await wait_ui()
	var late:Dictionary=host._crossing_reply
	var live:Dictionary=co_a.view()
	return check(late.get("ok",false) and late.get("retry",false) and co_a._typed_equal(frames_a,frames_b) \
		and live==boss and not is_instance_valid(host._crossing) and focus_is("fight") \
		and host.desk._notice.is_empty() and not host.desk._alert.visible and manifest(slot)==advanced,
		"A stale exact retry adopts true boss view quietly, with Fight focus and no disk mutation")


func open_boss_menu(slot:String)->bool:
	var before:=manifest(slot)
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(before.ok and option!=null and option.text.begins_with("Продолжить"),"real pilot Continue in a fresh process"):return false
	option.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	if not check(host.session is Water,"pilot mounted the isolated coordinator"):return false
	var co:Water=host.session
	var v:=co.view()
	var t:=co.challenge_ticket()
	var fight:Button=host.desk._buttons.get("fight")
	var title:="Продолжить бой" if v.get("battle_resumable",false) else "Перейти на арену"
	return check(v.ok and is_instance_valid(fight) and fight.text==title and v.phase=="battle" and v.node=="breach" and t.get("encounter")=="quarry_boss" \
		and v.crossing_receipt.ticks==39 and focus_is("fight") and not is_instance_valid(host.active_duel) \
		and manifest(slot)==before,"verified crossed route offers Fight without opening an arena or writing")

func mount_real_boss()->Control:
	joy(JOY_BUTTON_A,true,ECHO_SEAT)
	joy(JOY_BUTTON_A,false,0)
	if not check(not is_instance_valid(host.active_duel) and focus_is("fight"),"only matching A release can open actual Fight"):return null
	joy(JOY_BUTTON_A,false,ECHO_SEAT)
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel) and duel.is_inside_tree() and is_instance_valid(duel.arena) \
		and duel._encounter=="quarry_boss" and duel._challenge==host.session.challenge_ticket() \
		and not host.desk.visible and host.last_submission.is_empty(),"actual Fight mounts the genuine quest Duel"):return null
	# Keep physical input, reducer and append callbacks live; only own the test clock.
	duel.set_physics_process(false)
	await wait_ui()
	return duel

func boss_vectors()->Array:
	var frames:=[]
	for i:int in range(4):
		var move:Vector2i=[Vector2i.RIGHT,Vector2i.ZERO,Vector2i.UP,Vector2i.ZERO][i]
		var aim:=move if move!=Vector2i.ZERO else Vector2i.RIGHT
		frames.append({"tick":i+1,"actor_id":C.PLAYER,"move_x":move.x,"move_y":move.y,"aim_x":aim.x,"aim_y":aim.y,"action_bits":C.LIGHT if i==1 else 0})
	return frames

func early_boss_state(t:Dictionary,frames:Array)->Dictionary:
	# The pilot is T0, naked Counter (only a banked, unequipped Beacon drop).
	if t.size()!=5 or t.get("origin")!="counter" or t.get("encounter")!="quarry_boss":return {}
	var s:=C.initial_state("counter","quarry_boss")
	for frame:Dictionary in frames:
		var step:=C.step(s,frame)
		if not step.ok:return {}
		s=step.state
	return s

func verify_boss_rows(slot:String,t:Dictionary,frames:Array,expected:Dictionary)->bool:
	var route:=slot.path_join("route")
	var d:=DirAccess.open(route)
	if d==null:return false
	var persisted:=BossProgress.read(d,t)
	if not check(not expected.is_empty() and persisted.get("ok",false) \
			and host.session._typed_equal(persisted.frames,frames) and persisted.state==expected \
			and persisted.state.outcome=="running","actual challenge WAL independently reconstructs the exact still-running boss snapshot"):return false
	var bytes:=FileAccess.get_file_as_bytes(route.path_join("battle_progress").path_join(t.challenge+".frames"))
	if not check(bytes.size()==46*frames.size(),"no short, extra or duplicated boss WAL row"):return false
	var seed_hash:=HashingContext.new()
	seed_hash.start(HashingContext.HASH_SHA256)
	seed_hash.update(("battle_progress_v1:"+t.challenge).to_ascii_buffer())
	var previous:=seed_hash.finish()
	for i:int in range(frames.size()):
		var offset:=i*46
		for j:int in range(C.FRAME_KEYS.size()):
			if bytes.decode_s16(offset+j*2)!=frames[i][C.FRAME_KEYS[j]]:
				return check(false,"canonical 14-byte frame at tick %d"%(i+1))
		var roll:=HashingContext.new()
		roll.start(HashingContext.HASH_SHA256)
		roll.update(previous+bytes.slice(offset,offset+14))
		previous=roll.finish()
		if previous!=bytes.slice(offset+14,offset+46):
			return check(false,"correct detached challenge chain at tick %d"%(i+1))
	return check(persisted.chain==previous,"all four physical frames and rolling challenge hashes tied to raw bytes")

func arena_phase(slot:String,cold:bool)->bool:
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	var ordinary:=user.path_join("expedition_v2")
	var archive:=user.path_join(Launcher.CAMPAIGN_HOME).path_join(Launcher.CAMPAIGN_ID)
	var old_stock:=manifest(ordinary)
	var old_archive:=manifest(archive)
	if not check(old_stock.ok and old_archive.ok,"genuine ordinary and /3 regression profiles present"):return false
	if not await open_boss_menu(slot):return false
	var co:Water=host.session
	var before:=manifest(slot)
	var old:=co.view()
	var seq:int=co._route_seq
	var t:=co.challenge_ticket()
	var frames:=boss_vectors()
	var initial:=early_boss_state(t,[])
	var expected:=early_boss_state(t,frames)
	var enter:=disk_event(slot,seq-(1 if cold else 0))
	var completion:=disk_event(slot,seq-(2 if cold else 1))
	if not check(before.ok and not initial.is_empty() and not expected.is_empty() and old.battle_resumable==cold \
			and enter=={"kind":"enter","from":"spillway","to":"breach","run_id":t.run_id} \
			and completion.get("kind")=="water_complete" and completion.frames.size()==39 \
			and old.crossing_receipt.challenge==completion.ticket.challenge and old.crossing_receipt.challenge!=t.challenge,
			"distinct authentic crossing and boss entry precede the requested live fight"):return false
	var duel:=await mount_real_boss()
	if duel==null:return false
	var snapshot:Dictionary=duel.snapshot.duplicate(true)
	if cold:
		if not check(snapshot==expected and snapshot.tick==4 and duel._frames==frames and manifest(slot)==before \
				and co._route_seq==seq,"fresh actual Fight restores exact tick four without a new route event or frame"):return false
	else:
		if not check(snapshot==initial and snapshot.tick==0 and duel._frames.is_empty() and snapshot.enemy_hp==30 \
				and co.view().battle_resumable and co._route_seq==seq+1,"live arena starts at genuine Heart t0 with one battle_open"):return false
		key_to_room(KEY_D,true)
		var sampled:int=duel.advance_seconds(1.0/C.HZ)
		key_to_room(KEY_D,false)
		joy_pair(JOY_BUTTON_A,ECHO_SEAT)
		sampled+=duel.advance_seconds(1.0/C.HZ)
		key_to_room(KEY_W,true)
		sampled+=duel.advance_seconds(1.0/C.HZ)
		key_to_room(KEY_W,false)
		sampled+=duel.advance_seconds(1.0/C.HZ)
		if not check(sampled==4 and duel.last_frame==frames.back() and co._typed_equal(duel._frames,frames) \
				and duel.snapshot==expected and duel.snapshot.x==initial.x+24 and duel.snapshot.y==initial.y-24 \
				and duel.snapshot.tick==4 and host.last_submission.is_empty(),"actual viewport axes, release and Light reach four acknowledged ticks without settlement"):return false
		var after:=manifest(slot)
		if not check(after.ok,"isolated arena journal manifest readable"):return false
		var additions:Array=after.rows.keys().filter(func(rel):return not before.rows.has(rel))
		var wanted:Array=["route/%06d.event"%(seq+1),"route/%06d.tip"%(seq+1),"route/battle_progress/"+t.challenge+".frames"]
		if not check(after.ok and additions.size()==wanted.size() and wanted.all(func(rel):return additions.has(rel)) \
				and before.rows.keys().all(func(rel):return after.rows.get(rel)==before.rows[rel]) \
				and co._route_seq==seq+1,"only the correlated open event/tip and new boss WAL become durable"):return false
	var opened:=disk_event(slot,co._route_seq)
	if not check(opened=={"kind":"battle_open","run_id":t.run_id,"node":"breach","challenge":t.challenge}, \
			"one actual battle_open belongs to exactly this challenge"):return false
	if not verify_boss_rows(slot,t,frames,expected):return false
	var now:=co.view()
	return check(now.phase=="battle" and now.node=="breach" and now.crossing_receipt==old.crossing_receipt \
		and now.owned==old.owned and now.pending==old.pending and now.wear==old.wear and now.loadout==old.loadout \
		and now.contract_wins==old.contract_wins and manifest(ordinary)==old_stock and manifest(archive)==old_archive,
		"first fight frames or cold replay leave crossing, both legacy profiles and economy unchanged")

func _run()->void:
	var a:=OS.get_cmdline_user_args()
	if a.size()!=2 or a[0] not in ["create","resume","probe","race","arena","arena_cold"]:quit(2);return
	var f:=a[1].simplify_path()
	var data:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	if not f.is_absolute_path() or f!=OS.get_environment("ARPG_WATER_UI_ROOT") or not f.get_file().begins_with("arpg-water-ui.") \
		or not Water._safe_chain(f) or data!=f.path_join("race-data" if a[0]=="race" else "data") or not user.begins_with(data+"/"):
		quit(2);return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1280,720) if a[0]=="resume" else Vector2i(800,600)
	var ok:=false
	var slot:=Water.profile_slot()
	match a[0]:
		"create":ok=await create_and_leave(slot)
		"resume":ok=await continue_and_cross(slot)
		"probe":ok=await probe_cold(slot)
		"race":ok=await race_replay(slot)
		"arena":ok=await arena_phase(slot,false)
		"arena_cold":ok=await arena_phase(slot,true)
	print("SPILLWAY CAMPAIGN UI %s checks=%d failures=%d" % [a[0],checks,failures])
	quit(0 if ok and failures==0 else 1)
