extends "./spillway_campaign_journal.gd"
const CandidateScene:=preload("res://training/spillway_probe/campaign_main.tscn")
const Candidate:=preload("res://training/spillway_probe/campaign_launcher.gd")
const CampaignRoom:=preload("res://training/spillway_probe/campaign_room.gd")
const StockSpillwayRoom:=preload("res://training/spillway_probe/room.gd")
const Hub:=preload("res://training/spillway_probe/campaign_desk.gd")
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
	var before_entry:=manifest(slot)
	joy(JOY_BUTTON_A,true,ECHO_SEAT)
	host.desk.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	host.desk.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	joy(JOY_BUTTON_A,true,ECHO_SEAT) # A duplicate down is not a new intention.
	joy(JOY_BUTTON_A,false,0)
	joy(JOY_BUTTON_A,false,ECHO_SEAT)
	if not check(before_entry.ok and manifest(slot)==before_entry and host.session.view().get("node")=="beacon" \
			and focus_is("room_spillway"),"synthetic blur clears held water-edge A even with identical button focus"):return false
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

func water_gallery_strata_scope(slot:String)->bool:
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(option!=null and not DirAccess.dir_exists_absolute(slot),"fresh actual opt-in Water slot"):return false
	option.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	var accept:=row("water_confirm")
	if not check(accept!=null,"real new-profile confirmation"):return false
	accept.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	if not check(host.session is Water and host.server_profile_id=="local_player" and not host.server_ward_study
			and host.session._profile_id!="local_player" and host.session.view().phase=="hub",
		"Water genuinely shares the transport defaults but has another admitted profile/session"):return false
	if not check(viewport_focus("launch"),"actual Water launch"):return false
	press_key(KEY_ENTER)
	await wait_ui()
	if not check(host.session.view().seed==5 and viewport_focus("room_gallery"),"normal first Water room offers Gallery"):return false
	press_key(KEY_ENTER)
	await wait_ui()
	var ticket:Dictionary=host.session.challenge_ticket()
	if not check(ticket.get("node")=="gallery" and ticket.get("encounter")=="fixture" and focus_is("fight"),
		"current Water journal issued the exact Gallery/fixture ticket"):return false
	press_key(KEY_ENTER)
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel),"verified Water Gallery ticket opened the real duel"):return false
	duel.set_physics_process(false)
	await wait_ui()
	var disk:=manifest(slot)
	var boot_state:Dictionary=duel.snapshot.duplicate(true)
	var arena:Control=duel.arena
	if not check(boot_state.tick==0 and host._ticket==ticket and disk.ok,
		"capture uses the actual initial Water fight, not a crafted scene state"):return false
	for reduced:bool in [false,true]:
		arena.set_reduced_effects(reduced)
		var stock:Array=arena.art_commands()
		var count:=0
		for op:Dictionary in stock:
			if op.get("key")=="set_gallery_inlay":count+=1
		if not check(count==1 and not stock.any(gallery_strata_op),
			"actual Water Gallery t0 retains only its old inlay, reduced=%s"%reduced):return false
		# Negative control: the historical transport gate would have enabled it.
		arena.set_ordinary_gallery_strata(true)
		var leaked:Array=arena.art_commands()
		arena.set_ordinary_gallery_strata(false)
		if not check(leaked.any(gallery_strata_op) and leaked.filter(func(op:Dictionary)->bool: return not gallery_strata_op(op))==stock
				and arena.art_commands()==stock and duel.snapshot==boot_state,
			"same true Water frame can expose the old leak; disabling it restores exact draw commands"):return false
	arena.set_reduced_effects(host.visual_effects.reduced)
	return check(manifest(slot)==disk,"visual scope regression never changes the Water journal")

func gallery_strata_op(op:Dictionary)->bool:
	return String(op.get("key","")).begins_with("set_gallery_strata_")

func bank_pixels(ops:Array)->PackedByteArray:
	var band:Rect2=ops[0][0]
	var image:=Image.create_empty(150,16,false,Image.FORMAT_RGBA8)
	for op:Array in ops:
		var r:Rect2=op[0]
		image.fill_rect(Rect2i(Vector2i(r.position-band.position),Vector2i(r.size)),op[1])
	return image.get_data()

func bank_delta(a:PackedByteArray,b:PackedByteArray)->int:
	var count:=0
	for i:int in range(0,a.size(),4):
		if a[i]!=b[i] or a[i+1]!=b[i+1] or a[i+2]!=b[i+2] or a[i+3]!=b[i+3]:count+=1
	return count

func sample_bank_art(room: Control, t:int, samples:Dictionary)->bool:
	var p:Dictionary=room.paint_state()
	var water:Rect2=room._water_rect(p)
	var band:=Rect2(325,322,150,16)
	var normal:Array=CampaignRoom._bank_ops(water,p,false)
	var reduced:Array=CampaignRoom._bank_ops(water,p,true)
	var expected_phase:String={12:"warning",13:"warning",24:"warning",25:"active",27:"active",29:"calm"}[t]
	if not check(p.tick==t and p.water.phase==expected_phase and water==Rect2(263,245,274,100),"accepted bank art phase %d"%t):return false
	var rim:Array=StockSpillwayRoom._phase_rim(water,expected_phase)
	for ops:Array in [normal,reduced]:
		if not check(not ops.is_empty() and ops[0][0]==band,"inner south lip only t=%d"%t):return false
		for op:Array in ops:
			var r:Rect2=op[0]
			if not band.encloses(r):return check(false,"bank pigment outside exact draw band")
			for edge:Rect2 in rim:
				if edge.intersects(r):return check(false,"bank pigment covers danger edge")
	samples[t]=[bank_pixels(normal),bank_pixels(reduced)]
	var want:int={12:0,13:240,24:240,25:0,27:144,29:0}[t]
	if not check(bank_delta(samples[t][0],samples[t][1])==want,"static Reduced and accepted motion t=%d"%t):return false
	if t==13:
		var frozen:Dictionary=room.paint_state()
		var tape:Array=room.accepted_frames()
		var previous:bool=room._bank_reduced
		host._on_visual_effects_changed(not previous)
		var forwarded:bool=room._bank_reduced!=previous
		host._on_visual_effects_changed(previous)
		if not check(forwarded and room._bank_reduced==previous and room.paint_state()==frozen and room.accepted_frames()==tape,
			"existing preference updates art without advancing the room or writing its tape"):return false
	return true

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
	var bank_samples:Dictionary={}
	if not check(actual._bank_reduced==host.visual_effects.reduced and actual._room_caption()=="СБРОС  /  ВОДНАЯ ПЕРЕПРАВА","actual campaign HUD and mounted effects preference"):return false
	for t:int in range(1,40):
		if t==24:joy(JOY_BUTTON_B,true,ECHO_SEAT)
		if t==25:joy(JOY_BUTTON_B,false,ECHO_SEAT)
		steps=actual.step() and steps
		if t in [12,13,24,25,27,29] and not sample_bank_art(actual,t,bank_samples):return false
	joy(JOY_BUTTON_DPAD_RIGHT,false,ECHO_SEAT)
	if not check(bank_delta(bank_samples[12][0],bank_samples[13][0])==240 and bank_samples[12][1]==bank_samples[13][1] \
			and bank_delta(bank_samples[25][0],bank_samples[27][0])==144 and bank_samples[25][1]==bank_samples[27][1] \
			and bank_samples[24][1]!=bank_samples[25][1] and bank_samples[25][1]!=bank_samples[29][1],
			"both accepted animations move; Reduced holds each distinct phase without motion"):return false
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

func verify_boss_rows(slot:String,t:Dictionary,frames:Array,expected:Dictionary,outcome:="running")->bool:
	var route:=slot.path_join("route")
	var d:=DirAccess.open(route)
	if d==null:return false
	var persisted:=BossProgress.read(d,t)
	if not check(not expected.is_empty() and persisted.get("ok",false) \
			and host.session._typed_equal(persisted.frames,frames) and persisted.state==expected \
			and persisted.state.outcome==outcome,"actual challenge WAL independently reconstructs the exact boss snapshot"):return false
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
	return check(persisted.chain==previous,"all physical frames and rolling challenge hashes tied to raw bytes")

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


func plan_breach_finish(initial:Dictionary)->Dictionary:
	# Same stationary, last-tick Guard then recovery Riposte policy as the
	# ordinary witness. This preflight reads the actual t4, not a loaded HP.
	var s:=initial.duplicate(true)
	var frames:=[]
	while s.outcome=="running" and s.tick<800:
		var tick:int=s.tick+1
		var zone:=C.hazard(s)
		var aim:=Vector2i(signi(s.enemy_x-s.x),signi(s.enemy_y-s.y))
		if aim==Vector2i.ZERO:aim=Vector2i.RIGHT
		var action:=0
		if s.phase=="warning" and tick==zone.from_tick:action=C.GUARD
		elif s.phase!="active" and tick<s.riposte_until:action=C.LIGHT
		var f:={"tick":tick,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":aim.x,"aim_y":aim.y,"action_bits":action}
		var step:=C.step(s,f)
		if not step.ok:return {}
		s=step.state
		frames.append(f)
	return {"frames":frames,"state":s} if s.outcome=="victory" else {}

func pad_axis(axis:JoyAxis,n:int)->void:
	var e:=InputEventJoypadMotion.new()
	e.axis=axis
	e.axis_value=float(n)
	e.device=ECHO_SEAT
	root.push_input(e,true)

func drive_breach_frame(duel:Control,f:Dictionary)->bool:
	pad_axis(JOY_AXIS_RIGHT_X,f.aim_x)
	pad_axis(JOY_AXIS_RIGHT_Y,f.aim_y)
	match f.action_bits:
		C.GUARD:joy_pair(JOY_BUTTON_X,ECHO_SEAT)
		C.LIGHT:joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	return duel.advance_seconds(1.0/C.HZ)==1 and host.session._typed_equal(duel.last_frame,f)

func legacy_manifests()->Dictionary:
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	var ordinary:=manifest(user.path_join("expedition_v2"))
	var archive:=manifest(user.path_join(Launcher.CAMPAIGN_HOME).path_join(Launcher.CAMPAIGN_ID))
	return {"ok":ordinary.ok and archive.ok,"ordinary":ordinary,"archive":archive}

func boss_outcome_ok(v:Dictionary,expected_item:Dictionary,cmd:Dictionary)->bool:
	if not v.get("ok",false) or v.phase!="finished" or v.outcome!="boss_victory" or v.last_battle!="victory" \
			or v.node!="breach" or v.run_id!=cmd.run_id or v.contract_wins!={cmd.run_id:"close_sluice"} \
			or v.battle_resumable or not v.ticket.is_empty() or not v.crossing_ticket.is_empty() \
			or v.crossing_receipt.ticks!=39 or v.crossing_receipt.challenge==cmd.challenge \
			or not v.pending.is_empty() or v.receipts.size()!=2 or expected_item.is_empty():
		return false
	var found:Dictionary=v.receipts[0]
	var evac:Dictionary=v.receipts[1]
	var id:String=expected_item.instance_id
	var command_sha:=Stock.A.digest(cmd)
	return found.kind=="found" and evac.kind=="evacuate" and found.run_id==v.run_id and evac.run_id==v.run_id \
		and found.op_id=="rt_"+Stock.A.digest([Stock.A.ADAPTER,command_sha,"found"]) \
		and evac.op_id=="rt_"+Stock.A.digest([Stock.A.ADAPTER,command_sha,"evacuate"]) \
		and found.outcome.pending==id and evac.outcome.secured_now==[id] \
		and evac.outcome.lost.is_empty() and evac.outcome.wear.is_empty() and v.owned.get(id)==expected_item

func settle_breach(slot:String)->bool:
	var old_legacy:=legacy_manifests()
	if not check(old_legacy.ok,"ordinary and /3 regression cuts present"):return false
	if not await open_boss_menu(slot):return false
	var co:Water=host.session
	var t:=co.challenge_ticket()
	var seq:int=co._route_seq
	var before:=manifest(slot)
	var old:=co.view()
	var route:=slot.path_join("route")
	var ledger_path:=route.path_join("ledger")
	var old_meta:=Stock.Store.load(ledger_path)
	var prefix:=BossProgress.read(DirAccess.open(route),t)
	var wal_name: String="route/battle_progress/"+t.challenge+".frames"
	var at_four:=FileAccess.get_file_as_bytes(slot.path_join(wal_name))
	var candidates:=Stock.A._drops(co._state,FixtureItems.copy_v1())
	if not check(before.ok and old_meta.ok and old.battle_resumable and prefix.get("ok",false) \
			and co._typed_equal(prefix.frames,boss_vectors()) and prefix.state.tick==4 and at_four.size()==184 \
			and old.owned.size()==1 and old.pending.is_empty() and candidates.size()==1 \
			and not old.owned.has(candidates[0].instance_id) and candidates[0].drop_id=="w1_breach",
			"existing four durable inputs and one banked Beacon item, no supplied boss trophy"):return false
	var incomplete:={"kind":"battle","run_id":t.run_id,"node":"breach","challenge":t.challenge,"frames":prefix.frames}
	if not check(co.dispatch(incomplete).get("error")=="invalid_or_incomplete_replay" \
			and co._route_seq==seq and co.challenge_ticket()==t and manifest(slot)==before,
			"exact open ticket plus nonterminal t4 cannot yield any receipt"):return false
	var duel:=await mount_real_boss()
	if duel==null:return false
	if not check(duel.snapshot==prefix.state and co._typed_equal(duel._frames,prefix.frames) and manifest(slot)==before,
			"real Continue Fight restores the original durable prefix; no timer or hidden inputs"):return false
	var plan:=plan_breach_finish(duel.snapshot)
	if not check(not plan.is_empty() and plan.state.tick==395 and plan.state.hp==12 and plan.state.enemy_hp==0 \
			and plan.frames.size()==391,"lawful preflight from actual t4: deterministic t395 with HP12"):return false
	var actual_terminal:=[]
	var actual_frames:Array=duel._frames.duplicate(true)
	duel.challenge_finished.connect(func(payload:Dictionary):actual_terminal.append(payload.duplicate(true)))
	var parries:=[]
	var actual_damage:=0
	var successful_ripostes:=0
	for f:Dictionary in plan.frames:
		if not check(drive_breach_frame(duel,f),"one real viewport frame accepted by the writer t%d"%f.tick):return false
		actual_frames.append(duel.last_frame.duplicate(true))
		for e:Dictionary in duel.last_events:
			if e.kind=="parry":parries.append(e.tick)
			if e.kind=="damage" and e.source==C.PLAYER and e.target==C.ENEMY and e.skill_id=="riposte":
				actual_damage+=e.amount
				successful_ripostes+=1
	var settled:=co.view()
	var finished:Dictionary=duel.snapshot.duplicate(true)
	var full:Array=prefix.frames+plan.frames
	var after:=manifest(slot)
	var after_meta:=Stock.Store.load(ledger_path)
	var actual_wal:=FileAccess.get_file_as_bytes(slot.path_join(wal_name))
	var terminal:=disk_event(slot,seq+1)
	var canonical:={"kind":"battle","run_id":t.run_id,"node":"breach","challenge":t.challenge,"frames":full}
	if not check(co._typed_equal(terminal,canonical) and actual_terminal.size()==1 \
			and co._typed_equal(actual_terminal[0],terminal) and co._typed_equal(actual_frames,full) and duel._frames.is_empty() \
			and finished==plan.state and finished.boss_phase==1 and parries==[51,137,236,306,390] \
			and successful_ripostes==5 and actual_damage==30 and not is_instance_valid(host.active_duel) \
			and host.last_submission.get("ok",false) and host.desk.visible and focus_is("camp"),
			"real Duel emits one exact winning terminal for five measured counters, then shows the result desk"):return false
	if not check(boss_outcome_ok(settled,candidates[0],terminal) and co._route_seq==seq+1 and after_meta.ok \
			and after_meta.generation==old_meta.generation+2 and after_meta.run.payload.stage=="evacuated" \
			and after_meta.receipt==settled.receipts[1] and settled.owned.size()==old.owned.size()+1 \
			and old.owned.keys().all(func(id):return settled.owned.get(id)==old.owned[id]) \
			and settled.wear==old.wear and settled.loadout==old.loadout and settled.crossing_receipt==old.crossing_receipt,
			"only found then evacuate for one genuine Heart item; old Beacon, loadout and crossing untouched"):return false
	if not verify_boss_rows(slot,t,full,finished,"victory"):return false
	if not check(after.ok and actual_wal.slice(0,at_four.size())==at_four, "terminal keeps the exact old four raw rows"):return false
	var wanted: Array=["route/%06d.event"%(seq+1),"route/%06d.tip"%(seq+1)]
	for gen:int in [old_meta.generation+1,old_meta.generation+2]:
		for part:String in ["profile","run","commit"]:
			wanted.append("route/ledger/%09d.%s"%[gen,part])
	var additions:Array=after.rows.keys().filter(func(rel):return not before.rows.has(rel))
	if not check(wanted.size()==additions.size() and wanted.all(func(rel):return additions.has(rel)) \
			and before.rows.keys().all(func(rel):return rel==wal_name or before.rows[rel]==after.rows.get(rel)) \
			and legacy_manifests()==old_legacy,"one route pair and two Meta triples; both old profiles byte-identical"):return false
	var retry:=co.dispatch(terminal)
	if not check(retry.get("retry",false) and co.view()==settled and manifest(slot)==after,
			"exact terminal retry grants nothing again and writes no bytes"):return false
	print("SPILLWAY BOSS WIN ticks=",finished.tick," hp=",finished.hp," parries=",parries," route=",seq,"->",seq+1, \
		" meta=",old_meta.generation,"->",after_meta.generation," reward=",str(candidates[0].instance_id), \
		" frames_sha=",Stock.A.digest(full)," wal_sha=",after.rows[wal_name])
	return true

func cold_breach(slot:String)->bool:
	var previous:=manifest(slot)
	var old_legacy:=legacy_manifests()
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(previous.ok and old_legacy.ok and option!=null and option.text.begins_with("Продолжить") \
			and manifest(slot)==previous,"cold chooser reads an already settled pilot without selecting it"):return false
	option.grab_focus()
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	if not check(host.session is Water and host.desk.visible and focus_is("camp") and not is_instance_valid(host.active_duel),
		"fresh process opens actual finished pilot menu, not a fight"):return false
	var co:Water=host.session
	var v:=co.view()
	var seq:int=co._route_seq
	var cmd:=disk_event(slot,seq)
	var opened:=disk_event(slot,seq-1)
	if not check(v.get("phase")=="finished" and v.get("node")=="breach","cold candidate is at the finished encounter"):return false
	var candidates:=Stock.A._drops(co._state,FixtureItems.copy_v1())
	if not check(cmd.get("kind")=="battle" and cmd.get("node")=="breach" and cmd.get("frames",[]).size()==395 \
			and opened=={"kind":"battle_open","run_id":cmd.run_id,"node":"breach","challenge":cmd.challenge} \
			and candidates.size()==1 and boss_outcome_ok(v,candidates[0],cmd) and manifest(slot)==previous,
			"cold authoritative replay rederives the same winning tape, trophy and two receipts without writes"):return false
	var t:={"run_id":cmd.run_id,"node":"breach","challenge":cmd.challenge,"origin":"counter","encounter":"quarry_boss"}
	var final:=early_boss_state(t,cmd.frames)
	if not check(not final.is_empty() and final.hp==12 and final.outcome=="victory" and final.tick==395,
			"separate Core replay reproduces exact terminal outcome without importing HP"):return false
	if not verify_boss_rows(slot,t,cmd.frames,final,"victory"):return false
	var repeat:=co.dispatch(cmd)
	return check(repeat.get("retry",false) and co.view()==v and co._route_seq==seq and manifest(slot)==previous \
		and legacy_manifests()==old_legacy,"cold exact repeat is idempotent and all three manifests stay unchanged")

func test_axis(axis:JoyAxis,n:float,device_id:=ECHO_SEAT)->void:
	var e:=InputEventJoypadMotion.new()
	e.axis=axis
	e.axis_value=n
	e.device=device_id
	root.push_input(e,true)

func neutral_after_blur(room:Control)->bool:
	var p:Dictionary=room.paint_state()
	if not room.step():return false
	var f:Dictionary=room.accepted_frames().back()
	var q:Dictionary=room.paint_state()
	return q.x==p.x and q.y==p.y and q.tick==p.tick+1 and f.move_x==0 and f.move_y==0 \
		and f.aim_x==1 and f.aim_y==0 and f.action_bits==0

func focus_controls(slot:String)->bool:
	var disk:=manifest(slot)
	await boot()
	var option:=row(Candidate.WATER_ROW)
	if not check(disk.ok and option!=null,"real saved entrance for focus test"):return false
	option.grab_focus()
	press_key(KEY_ENTER)
	await wait_ui()
	if not check(focus_is(Candidate.CROSSING_ROW),"actual entry row owns keyboard focus"):return false
	key_to_room(KEY_ENTER,true)
	host.desk.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	host.desk.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	key_to_room(KEY_ENTER,true)
	key_to_room(KEY_ENTER,false)
	if not check(not is_instance_valid(host._crossing) and focus_is(Candidate.CROSSING_ROW),"held Enter cannot mount the same row after blur"):return false
	press_key(KEY_ENTER)
	await wait_ui()
	var keyboard_room:Control=host._crossing
	if not check(entered(keyboard_room) and keyboard_room._seat==-1 \
		and keyboard_room._move_hint()=="WASD / стрелки: движение · Пробел: рывок" \
		and keyboard_room._room_start()=="Enter: начать переход" and keyboard_room._room_footer()=="Esc: вернуться к переправе" \
		and keyboard_room._camp_exit.text=="К переправе · Esc","keyboard room advertises no pad-only bindings"):return false
	keyboard_room.manual=true
	key_to_room(KEY_ENTER,true)
	keyboard_room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	keyboard_room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	key_to_room(KEY_ENTER,true)
	key_to_room(KEY_ENTER,false)
	if not check(entered(keyboard_room),"old Enter and duplicate down do not start an empty room"):return false
	press_key(KEY_ENTER)
	key_to_room(KEY_D,true)
	if not check(keyboard_room.step() and keyboard_room.accepted_frames()[0].move_x==1,"fresh keyboard input actually moves"):return false
	var k_begin:Dictionary=keyboard_room.paint_state()
	var k_prefix:Array=keyboard_room.accepted_frames()
	key_to_room(KEY_SPACE,true) # Queued, not yet accepted by the model.
	keyboard_room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	keyboard_room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	if not check(not keyboard_room.step() and keyboard_room.paint_state()==k_begin and keyboard_room.accepted_frames()==k_prefix,"blur freezes accepted keyboard state and tape"):return false
	keyboard_room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	if not check(not keyboard_room.step() and keyboard_room.accepted_frames()==k_prefix,"window alone cannot bypass application blur"):return false
	keyboard_room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	key_to_room(KEY_D,true)
	key_to_room(KEY_SPACE,true)
	if not check(neutral_after_blur(keyboard_room) and keyboard_room.accepted_frames().slice(0,1)==k_prefix,
			"no phantom keyboard movement/Dash from two held inputs"):return false
	key_to_room(KEY_D,false)
	key_to_room(KEY_SPACE,false)
	key_to_room(KEY_D,true)
	key_to_room(KEY_SPACE,true)
	if not check(keyboard_room.step() and keyboard_room.accepted_frames().back().move_x==1 \
		and keyboard_room.accepted_frames().back().action_bits==C.DASH,"fresh keyboard input after matching release is accepted"):return false
	key_to_room(KEY_D,false)
	key_to_room(KEY_SPACE,false)
	press_key(KEY_ESCAPE)
	await wait_ui()
	if not check(focus_is(Candidate.CROSSING_ROW) and manifest(slot)==disk,"keyboard Back returns to unchanged real entrance"):return false
	joy(JOY_BUTTON_A,true,ECHO_SEAT)
	host.desk.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	host.desk.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	joy(JOY_BUTTON_A,true,ECHO_SEAT)
	joy(JOY_BUTTON_A,false,0)
	joy(JOY_BUTTON_A,false,ECHO_SEAT)
	if not check(not is_instance_valid(host._crossing) and focus_is(Candidate.CROSSING_ROW),"held A cannot mount the same entry row after blur"):return false
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	var pad_room:Control=host._crossing
	if not check(entered(pad_room) and pad_room._seat==ECHO_SEAT \
		and pad_room._move_hint()=="Стик / крестовина: движение · B: рывок" \
		and pad_room._room_start()=="A: начать переход" and pad_room._room_footer()=="Back: вернуться к переправе" \
		and pad_room._camp_exit.text=="К переправе · Back","seated gamepad room advertises exact pad bindings"):return false
	pad_room.manual=true
	joy(JOY_BUTTON_A,true,ECHO_SEAT)
	pad_room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	pad_room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	joy(JOY_BUTTON_A,true,ECHO_SEAT)
	joy(JOY_BUTTON_A,false,0)
	joy(JOY_BUTTON_A,false,ECHO_SEAT)
	if not check(entered(pad_room),"old seated A and foreign release do not start the room"):return false
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	joy(JOY_BUTTON_DPAD_RIGHT,true,ECHO_SEAT)
	test_axis(JOY_AXIS_LEFT_X,0.8)
	test_axis(JOY_AXIS_LEFT_Y,0.6)
	test_axis(JOY_AXIS_RIGHT_X,-0.8)
	if not check(pad_room.step() and pad_room.accepted_frames()[0].move_y==1 and pad_room.accepted_frames()[0].aim_x==-1,
			"real diagonal pad movement and aim consumed"):return false
	var p_begin:Dictionary=pad_room.paint_state()
	var p_prefix:Array=pad_room.accepted_frames()
	joy(JOY_BUTTON_B,true,ECHO_SEAT)
	pad_room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	if not check(not pad_room.step() and pad_room.paint_state()==p_begin and pad_room.accepted_frames()==p_prefix,
			"blur freezes accepted gamepad state and tape"):return false
	pad_room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	joy(JOY_BUTTON_DPAD_RIGHT,true,ECHO_SEAT)
	joy(JOY_BUTTON_B,false,0)
	joy(JOY_BUTTON_B,true,ECHO_SEAT)
	test_axis(JOY_AXIS_LEFT_X,0.0) # Other axis remains well outside its neutral radius.
	test_axis(JOY_AXIS_LEFT_Y,0.7)
	test_axis(JOY_AXIS_RIGHT_X,-0.7)
	if not check(neutral_after_blur(pad_room) and pad_room.accepted_frames().slice(0,1)==p_prefix,
			"held D-pad, queued B, and non-neutral move/aim sticks do not leak a frame"):return false
	joy(JOY_BUTTON_DPAD_RIGHT,false,ECHO_SEAT)
	joy(JOY_BUTTON_B,false,ECHO_SEAT)
	test_axis(JOY_AXIS_LEFT_Y,0.0)
	test_axis(JOY_AXIS_RIGHT_X,0.0)
	test_axis(JOY_AXIS_LEFT_X,0.8)
	test_axis(JOY_AXIS_RIGHT_X,-0.8)
	joy(JOY_BUTTON_B,true,ECHO_SEAT)
	if not check(pad_room.step() and pad_room.accepted_frames().back().move_x==1 and pad_room.accepted_frames().back().aim_x==-1 \
		and pad_room.accepted_frames().back().action_bits==C.DASH,"fresh analog and B after true neutral and matching release"):return false
	joy(JOY_BUTTON_B,false,ECHO_SEAT)
	test_axis(JOY_AXIS_LEFT_X,0.0)
	test_axis(JOY_AXIS_RIGHT_X,0.0)
	joy_pair(JOY_BUTTON_BACK,ECHO_SEAT)
	await wait_ui()
	if not check(focus_is(Candidate.CROSSING_ROW) and not is_instance_valid(host._crossing) and manifest(slot)==disk \
		and host.session.view().get("phase")=="crossing","pad Back leaves committed entry and full persisted bytes unchanged"):return false
	return await paired_axis_resume(slot,disk)

func paired_axis_resume(slot:String,disk:Dictionary)->bool:
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	await wait_ui()
	var current:Control=host._crossing
	if not check(entered(current) and current._seat==ECHO_SEAT,"fresh seated room for paired-axis re-entry"):return false
	current.manual=true
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	for while_blurred:bool in [false,true]:
		test_axis(JOY_AXIS_LEFT_X,0.8)
		test_axis(JOY_AXIS_LEFT_Y,0.6)
		test_axis(JOY_AXIS_RIGHT_X,-0.8)
		test_axis(JOY_AXIS_RIGHT_Y,0.6)
		if not check(current.step(),"a real pre-blur pair reaches the input boundary"):return false
		var prefix:Array=current.accepted_frames()
		var before:Dictionary=current.paint_state()
		current.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		if not while_blurred:current.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
		test_axis(JOY_AXIS_LEFT_X,0.2)
		test_axis(JOY_AXIS_RIGHT_X,-0.2)
		# A foreign controller claims neutral while the seated Y's still sit at .6.
		test_axis(JOY_AXIS_LEFT_Y,0.0,0)
		test_axis(JOY_AXIS_RIGHT_Y,0.0,0)
		if while_blurred:
			if not check(not current.step() and current.paint_state()==before and current.accepted_frames()==prefix,
				"no tick or modified prefix while the owner is blurred"):return false
		else:
			if not check(neutral_after_blur(current),"foreign Y cannot release the held seated pairs"):return false
		test_axis(JOY_AXIS_LEFT_Y,0.2)
		test_axis(JOY_AXIS_RIGHT_Y,0.2)
		if while_blurred:
			if not check(not current.step() and current.accepted_frames()==prefix,
					"whole radial neutral while blurred still cannot advance a tick"):return false
			current.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
		else:
			if not check(neutral_after_blur(current),"nonzero radial neutral (.2,.2) is not movement or aim"):return false
		# Only X sends a fresh event. The measured Y must survive in both pairs.
		# Opposite aim and move signs ensure the adapter's aim fallback cannot
		# accidentally turn a broken right-stick rebase into a passing test.
		test_axis(JOY_AXIS_LEFT_X,0.25)
		test_axis(JOY_AXIS_RIGHT_X,-0.25)
		if not current.step():return false
		var f:Dictionary=current.accepted_frames().back()
		if not check(f.move_x==1 and f.move_y==1 and f.aim_x==-1 and f.aim_y==1 and f.action_bits==0,
				"actual seated frame uses both (.25,.2) and (-.25,.2) after neutral while blurred="+str(while_blurred)):return false
		if not check(current.accepted_frames().slice(0,prefix.size())==prefix,"pre-blur accepted canonical tape unchanged"):return false
	test_axis(JOY_AXIS_LEFT_X,0.0)
	test_axis(JOY_AXIS_LEFT_Y,0.0)
	test_axis(JOY_AXIS_RIGHT_X,0.0)
	test_axis(JOY_AXIS_RIGHT_Y,0.0)
	joy_pair(JOY_BUTTON_BACK,ECHO_SEAT)
	await wait_ui()
	return check(focus_is(Candidate.CROSSING_ROW) and not is_instance_valid(host._crossing) and manifest(slot)==disk,
		"both directed attempts remain uncommitted at the same real entrance")


func sink_in_water(room:Control,pad_start:bool,hold_confirm:bool)->bool:
	if not entered(room):return false
	if pad_start:joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	else:press_key(KEY_ENTER)
	if not room.begun:return false
	joy(JOY_BUTTON_DPAD_RIGHT,true,ECHO_SEAT)
	var hit_ticks:=[]
	for t:int in range(1,62):
		if t==21:joy(JOY_BUTTON_DPAD_RIGHT,false,ECHO_SEAT)
		# This A began in live play, not on the result card.
		if t==61 and hold_confirm:joy(JOY_BUTTON_A,true,ECHO_SEAT)
		if not room.step():return false
		for e:Dictionary in room.last_events:
			if e.kind=="water_hit":hit_ticks.append(e.tick)
	var state:Dictionary=room.paint_state()
	return check(state.tick==61 and state.hp==0 and state.result=="death" and hit_ticks==[25,61] \
		and room.accepted_frames().size()==61 and not room.step() and not room._signalled \
		and is_instance_valid(room._failure_panel) and room._failure_retry.text=="Снова с начала" \
		and room._failure_route.text=="К маршруту" and root.gui_get_focus_owner()==room._failure_retry, \
		"actual two water hits at t25/t61 produce a frozen, focused local failure card")

func pointer_attempt(b:Button,down:bool)->void:
	var at:=b.get_global_rect().get_center()
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.position=at
	e.global_position=at
	root.push_input(e,true)

func fresh_attempt(room:Control,unchanged_ticket:Dictionary,slot:String,disk:Dictionary)->bool:
	return check(entered(room) and room.paint_state().hp==12 and room.paint_state().water.phase=="warning" \
		and room.last_events.is_empty() and not room.step() and room._seat==ECHO_SEAT \
		and not is_instance_valid(room._failure_panel) and host._crossing==room \
		and host.session.crossing_ticket()==unchanged_ticket and manifest(slot)==disk, \
		"retry shows the same seated arena at t0 with an empty tape and no persistence; another Start is required")

func failed_unchanged(room:Control,unchanged_ticket:Dictionary,slot:String,disk:Dictionary,dead:Dictionary,tape:Array)->bool:
	return room.paint_state()==dead and room.accepted_frames()==tape and is_instance_valid(room._failure_panel) \
		and host._crossing==room and host.session.crossing_ticket()==unchanged_ticket \
		and host._crossing_reply.is_empty() and manifest(slot)==disk

func failed_attempts(slot:String)->bool:
	var disk:=manifest(slot)
	var room:=await open_race_room()
	if not check(disk.ok and is_instance_valid(room),"real committed entrance for failed-attempt trial"):return false
	var t:Dictionary=host.session.crossing_ticket()
	var seq:int=host.session._route_seq
	if not sink_in_water(room,true,true):return false
	await wait_ui()
	if not check(host._crossing_reply.is_empty() and host.session.crossing_ticket()==t and manifest(slot)==disk,
		"literal death never submits a route receipt"):return false
	joy_pair(JOY_BUTTON_A,0)
	joy_pair(JOY_BUTTON_BACK,0)
	joy_pair(JOY_BUTTON_DPAD_DOWN,0)
	joy(JOY_BUTTON_A,true,ECHO_SEAT) # duplicate of the A held across damage
	joy(JOY_BUTTON_A,false,0)
	joy(JOY_BUTTON_A,false,ECHO_SEAT)
	if not check(room.paint_state().tick==61 and root.gui_get_focus_owner()==room._failure_retry \
		and manifest(slot)==disk,"alien pad and a held A cannot choose Retry, Back, or move focus"):return false
	var dead_pad:Dictionary=room.paint_state().duplicate(true)
	var tape_pad:Array=room.accepted_frames()
	joy(JOY_BUTTON_A,true,ECHO_SEAT)
	joy_pair(JOY_BUTTON_DPAD_DOWN,ECHO_SEAT)
	var pad_left:bool=root.gui_get_focus_owner()==room._failure_route
	joy_pair(JOY_BUTTON_DPAD_UP,ECHO_SEAT)
	var pad_returned:bool=root.gui_get_focus_owner()==room._failure_retry
	joy(JOY_BUTTON_A,true,ECHO_SEAT) # Still physically held, never a new owner.
	joy(JOY_BUTTON_A,false,ECHO_SEAT)
	check(pad_left and pad_returned and failed_unchanged(room,t,slot,disk,dead_pad,tape_pad),
		"stale A release after real Retry -> Route -> Retry keeps exact t61 tape and disk")
	if room.paint_state().tick==0:
		if not sink_in_water(room,true,false):return false
		await wait_ui()
	joy_pair(JOY_BUTTON_A,ECHO_SEAT)
	if not fresh_attempt(room,t,slot,disk):return false

	if not sink_in_water(room,false,false):return false
	await wait_ui()
	var retry:Button=room._failure_retry
	var dead:Dictionary=room.paint_state().duplicate(true)
	var tape:Array=room.accepted_frames()
	pointer_attempt(retry,true)
	press_key(KEY_DOWN)
	var pointer_focus_left:bool=root.gui_get_focus_owner()==room._failure_route
	pointer_attempt(retry,false) # pointer remains over Retry, but its focus ownership was lost
	check(pointer_focus_left and failed_unchanged(room,t,slot,disk,dead,tape),
		"stale mouse release on Retry after keyboard moved focus keeps exact t61 tape and disk")
	if room.paint_state().tick==0: # Continue other controls even if the old implementation restarted.
		if not sink_in_water(room,false,false):return false
		await wait_ui()
	else:press_key(KEY_UP)
	retry=room._failure_retry
	pointer_attempt(retry,true)
	room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	pointer_attempt(retry,false)
	if not check(room.paint_state().tick==61 and is_instance_valid(room._failure_panel) and manifest(slot)==disk,
			"mouse press spanning blur cannot activate a failed-attempt button"):return false
	pointer_attempt(retry,true)
	pointer_attempt(retry,false)
	if not fresh_attempt(room,t,slot,disk):return false

	if not sink_in_water(room,true,false):return false
	await wait_ui()
	key_to_room(KEY_ENTER,true)
	room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	key_to_room(KEY_ENTER,true)
	key_to_room(KEY_ENTER,false)
	if not check(room.paint_state().tick==61 and root.gui_get_focus_owner()==room._failure_retry,
			"keyboard held Enter spanning blur cannot choose Retry"):return false
	var dead_key:Dictionary=room.paint_state().duplicate(true)
	var tape_key:Array=room.accepted_frames()
	key_to_room(KEY_ENTER,true)
	press_key(KEY_DOWN)
	var key_left:bool=root.gui_get_focus_owner()==room._failure_route
	press_key(KEY_UP)
	var key_returned:bool=root.gui_get_focus_owner()==room._failure_retry
	key_to_room(KEY_ENTER,true) # Duplicate notification, not a new gesture.
	key_to_room(KEY_ENTER,false)
	check(key_left and key_returned and failed_unchanged(room,t,slot,disk,dead_key,tape_key),
		"stale Enter release after real Retry -> Route -> Retry keeps exact t61 tape and disk")
	if room.paint_state().tick==0:
		if not sink_in_water(room,true,false):return false
		await wait_ui()
	press_key(KEY_DOWN)
	if not check(root.gui_get_focus_owner()==room._failure_route,"real keyboard navigator focuses the actual route button"):return false
	press_key(KEY_ENTER)
	await wait_ui()
	if not check(failed_back_at_entry(slot,t,seq,disk),"keyboard selects the route, restoring exact committed entry without reward, damage or writes"):return false
	for use_pad:bool in [false,true]:
		joy_pair(JOY_BUTTON_A,ECHO_SEAT)
		await wait_ui()
		room=host._crossing
		if not check(is_instance_valid(room) and room._seat==ECHO_SEAT,"same seated crossing reopens after local failure"):return false
		room.manual=true
		if not sink_in_water(room,true,false):return false
		await wait_ui()
		if use_pad:joy(JOY_BUTTON_BACK,true,ECHO_SEAT)
		else:key_to_room(KEY_ESCAPE,true)
		press_key(KEY_DOWN)
		press_key(KEY_UP)
		if use_pad:joy(JOY_BUTTON_BACK,false,ECHO_SEAT)
		else:key_to_room(KEY_ESCAPE,false)
		await wait_ui()
		if not check(failed_back_at_entry(slot,t,seq,disk),"separate Escape/Back shortcut survives focus changes pad="+str(use_pad)):return false
	return true

func failed_back_at_entry(slot:String,t:Dictionary,seq:int,disk:Dictionary)->bool:
	return not is_instance_valid(host._crossing) and host.desk.visible and focus_is(Candidate.CROSSING_ROW) \
		and host.session.crossing_ticket()==t and host.session._route_seq==seq and host._crossing_reply.is_empty() \
		and manifest(slot)==disk

func _run()->void:
	var a:=OS.get_cmdline_user_args()
	if a.size()!=2 or a[0] not in ["create","resume","probe","race","arena","arena_cold","settle_boss","settled_boss","focus","attempt","gallery_scope"]:quit(2);return
	var f:=a[1].simplify_path()
	var data:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	if not f.is_absolute_path() or f!=OS.get_environment("ARPG_WATER_UI_ROOT") or not f.get_file().begins_with("arpg-water-ui.") \
		or not Water._safe_chain(f) or data!=f.path_join(a[0]+"-data" if a[0] in ["race","focus","attempt","gallery_scope"] else "data") or not user.begins_with(data+"/"):
		quit(2);return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1280,720) if a[0]=="resume" else Vector2i(800,600)
	var ok:=false
	var slot:=Water.profile_slot()
	match a[0]:
		"gallery_scope":ok=await water_gallery_strata_scope(slot)
		"create":ok=await create_and_leave(slot)
		"resume":ok=await continue_and_cross(slot)
		"probe":ok=await probe_cold(slot)
		"race":ok=await race_replay(slot)
		"focus":ok=await focus_controls(slot)
		"attempt":ok=await failed_attempts(slot)
		"arena":ok=await arena_phase(slot,false)
		"arena_cold":ok=await arena_phase(slot,true)
		"settle_boss":ok=await settle_breach(slot)
		"settled_boss":ok=await cold_breach(slot)
	print("SPILLWAY CAMPAIGN UI %s checks=%d failures=%d" % [a[0],checks,failures])
	quit(0 if ok and failures==0 else 1)
