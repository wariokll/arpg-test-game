extends "./earned_trail_v1_trial.gd"
## Real main.tscn and Host. The only test override is deterministic launch
## entropy before the standard Desk is entered. No command, item or journal
## is synthesized by the launcher.
const Launch := preload("res://ui/expedition_host/launcher.gd")
const Hub := preload("res://ui/hub/hub.gd")
class FixedDesk extends Hub:
	func _launch_entropy() -> PackedByteArray:
		# First normal launch seed 59 / Gallery / Gate with earned Angle Lens.
		# Subsequent equipped run uses independent entropy so it isn't a retry.
		return ("3b000000060000000000000000000000" if _snapshot.owned.is_empty() else
			"05000000000000000000000000000000").hex_decode()
class FixedLauncher extends Launch:
	func _make_desk() -> Control:
		var b := super._make_desk()
		b.set_script(FixedDesk)
		return b

var ordinary := ""
var campaign := ""
var campaign_parent := ""

func send_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=down
	root.push_input(event,true)

func send_pad(code: JoyButton, down: bool, device := 0) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index=code
	event.pressed=down
	event.device=device
	root.push_input(event,true)

func keyboard(code: Key) -> void:
	send_key(code,true)
	send_key(code,false)

func pad(code: JoyButton) -> void:
	send_pad(code,true)
	send_pad(code,false)

func mount(fixed := false) -> void:
	host=Main.instantiate()
	if fixed:host.set_script(FixedLauncher)
	root.add_child(host)

func has_menu(labels: Array) -> bool:
	return is_instance_valid(host._menu) and host._rows.map(func(b: Button):return b.text)==labels

const BACK := "Назад к выбору профиля"

func tree(path: String) -> Dictionary:
	var proof := {}
	for name in DirAccess.get_files_at(path):
		proof[name]=FileAccess.get_sha256(path.path_join(name))
	for name in DirAccess.get_directories_at(path):
		proof[name+"/"]=""
		var subtree := tree(path.path_join(name))
		for rel in subtree:
			proof[name+"/"+rel]=subtree[rel]
	return proof

func put(path: String, data: PackedByteArray) -> bool:
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	var ok := f.store_buffer(data)
	f.close()
	return ok

func failed_with_focus() -> bool:
	return has_menu([BACK]) and root.gui_get_focus_owner()==host._rows[0] and not is_instance_valid(host.desk)

func make_dir(path: String) -> bool:
	return DirAccess.make_dir_absolute(path)==OK

func negative_slots(before: Dictionary) -> bool:
	var user := DirAccess.open(campaign_parent.get_base_dir())
	if not check(user.create_link(ordinary,campaign_parent)==OK and user.is_link(Launch.CAMPAIGN_HOME),
		"actual parent alias toward ordinary journal in disposable home"):return false
	mount()
	var refused := has_menu(["Обычный профиль"]) and host.desk==null and files(ordinary)==before
	discard_host()
	if not check(refused and DirAccess.remove_absolute(campaign_parent)==OK,"reject ancestor link before offering new or continue"):return false
	if not check(make_dir(campaign_parent) and user.create_link(ordinary,campaign)==OK
		and DirAccess.open(campaign_parent).is_link(Launch.CAMPAIGN_ID),"actual leaf alias"):return false
	mount()
	refused=has_menu(["Обычный профиль"]) and host.desk==null and files(ordinary)==before
	discard_host()
	if not check(refused and DirAccess.remove_absolute(campaign)==OK,"reject leaf link without mounting ordinary"):return false
	if not check(make_dir(campaign),"existing partial slot"):return false
	mount()
	refused=has_menu(["Обычный профиль"]) and host.desk==null and files(campaign).is_empty()
	discard_host()
	if not check(refused and DirAccess.remove_absolute(campaign)==OK,"partial slot is never initialized/reset"):return false
	mount()
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	if not check(has_menu(["Назад","Начать новую экспедицию"]) and make_dir(campaign),
		"stale New confirmation: an intervening actor uses that same slot"):return false
	var foreign := Co.new().open_session(campaign,Items.copy_v1(),Launch.CAMPAIGN_ID)
	var foreign_bytes := files(campaign)
	if not check(foreign.get("ok",false) and foreign_bytes.has("genesis"),"real foreign format at campaign path"):return false
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	refused=failed_with_focus() and files(campaign)==foreign_bytes and files(ordinary)==before
	pad(JOY_BUTTON_B)
	refused=refused and has_menu(["Обычный профиль"])
	discard_host()
	return check(refused and DirAccess.rename_absolute(campaign,campaign+".foreign")==OK,
		"wrong journal format is not mounted or converted, even at matching path and id")

func earn_on_primary_menu(before: Dictionary) -> bool:
	mount(true)
	if not check(has_menu(["Обычный профиль","Новая экспедиция"]) and host.desk==null
		and not DirAccess.dir_exists_absolute(campaign) and files(ordinary)==before,"startup chooses nothing and writes no profile"):return false
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	if not check(has_menu(["Назад","Начать новую экспедицию"]) and not DirAccess.dir_exists_absolute(campaign),
		"keyboard opens explicit confirmation, no creation"):return false
	keyboard(KEY_ESCAPE)
	if not check(has_menu(["Обычный профиль","Новая экспедиция"]) and not DirAccess.dir_exists_absolute(campaign)
		and root.gui_get_focus_owner()==host._rows[1],"keyboard cancels without writing and restores focus"):return false
	pad(JOY_BUTTON_A)
	pad(JOY_BUTTON_DPAD_DOWN)
	send_pad(JOY_BUTTON_A,true,3)
	host.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	send_pad(JOY_BUTTON_A,false,3)
	if not check(not DirAccess.dir_exists_absolute(campaign),"old A after focus loss cannot create"):return false
	send_pad(JOY_BUTTON_A,true,3)
	send_pad(JOY_BUTTON_A,false,7)
	if not check(not DirAccess.dir_exists_absolute(campaign),"unmatched device release cannot create"):return false
	send_pad(JOY_BUTTON_A,false,3)
	if not check(is_instance_valid(host.desk) and host.session.view().owned.is_empty() and host.session._route_seq==0
		and host.session._root==campaign and bytes_to_var(FileAccess.get_file_as_bytes(campaign.path_join("genesis"))).data.format==Ward.JOURNAL,
		"matching A explicitly creates one genuinely empty /3 campaign"):return false
	press("origin_counter")
	press("launch")
	var first: Dictionary=host.session.view()
	if not check(first.seed==59 and first.archetype=="counter" and first.owned.is_empty()
		and host.desk._buttons.has("room_gallery"),"normal Hub launches the first bare Counter via real action"):return false
	press("room_gallery")
	if not await fight_desk("fixture"):return false
	press("room_beacon")
	var neutral: String=""
	for item: Dictionary in host.session.view().offers:
		if item.base_id!="angle_lens": neutral=item.instance_id
	if not check(not neutral.is_empty(),"Beacon chooses an actual non-Lens item"):return false
	press("item_"+neutral)
	press("accept")
	press("room_gate")
	if not await fight_desk("quarry_elite"):return false
	var gate: Dictionary=host.session.view()
	if not check(gate.pending.size()==1,"actual Gate victory found one pending item"):return false
	var id: String=gate.pending.keys()[0]
	if not check(gate.pending[id].base_id=="angle_lens" and not gate.owned.has(id)
		and Ward.earned_selection(host.session._state,{"relic_2":id},Ward.TRAIL).is_empty(),
		"Angle Lens is not granted by startup, preview, Beacon or an unconfirmed trophy"):return false
	press("room_lift")
	var lift_button: Button=host.desk._buttons.get("accept")
	lift_button.grab_focus()
	keyboard(KEY_ENTER)
	var lifted: Dictionary=host.session.view()
	if not check(lifted.outcome=="evacuated" and lifted.owned.get(id)==gate.pending[id]
		and lifted.receipts[0].outcome.secured_now==[id],"keyboard accepts real Lift and pushes exactly that trophy to inventory"):return false
	press("camp")
	press("origin_trapper")
	press("gear")
	press("slot_relic_2")
	press("equip_"+id)
	press("gear_back")
	press("launch_geared")
	var current: Dictionary=host.session.view()
	var run: Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(campaign.path_join("%06d.event"%host.session._route_seq))).data.command
	var e:=Ward.earned_selection(host.session._state,{"relic_2":id},Ward.TRAIL)
	if not check(current.phase=="choose" and current.archetype=="trapper" and current.loadout.equipped.relic_2.instance_id==id
		and run.get(Ward.STAMP_KEY)==Ward.stamp(Ward.TRAIL) and e.lift_receipt==lifted.receipts[0].op_id
		and files(ordinary)==before,"new run/equipped item/earned receipt use the existing resolver, ordinary bytes unchanged"):return false
	press("room_"+str(current.choices[0].id))
	if not await play_trapper(): return false
	press("room_beacon")
	press("item_"+str(host.session.view().offers[0].instance_id))
	press("accept")
	if host.desk._buttons.has("room_spillway"):
		press("room_spillway")
		if not await play_trapper():return false
	press("room_breach")
	var ticket: Dictionary=host.session.challenge_ticket()
	if not check(ticket.get(Ward.TICKET_KEY,{}).get("earned",{})==e and ticket[Ward.TICKET_KEY].skill==Ward.TRAIL
		and ticket.encounter=="quarry_boss","same resolver stamps only the actual Heart with that extracted Lens"):return false
	press("fight")
	var duel: Control=host.active_duel
	if not check(is_instance_valid(duel) and duel.snapshot.tick==0,"actual Heart opens on authoritative ticket"):return false
	duel.set_physics_process(false)
	await process_frame
	await process_frame
	axis(JOY_AXIS_RIGHT_X,1)
	press_trail(true)
	if not check(duel.advance_seconds(duel.DT)==1 and duel.last_frame.action_bits==Ward.TRAIL_OPCODE
		and duel.snapshot.trail_study.energy==4,"accepted real RB at t1 spends actual Trail charge"):return false
	discard_host()
	return true

func open_ordinary(before: Dictionary) -> bool:
	mount()
	keyboard(KEY_ENTER)
	var s: Dictionary=host.session.view()
	var ok := check(is_instance_valid(host.desk) and s.get("run_id")=="existing_ordinary" and s.phase=="choose"
		and not host.session._ward_study and host.session._root==ordinary and files(ordinary)==before,
		"normal menu continues real ordinary history byte-identically")
	discard_host()
	return ok

func reverse_alias(campaign_before: Dictionary, normal_before: Dictionary) -> bool:
	var parked := ordinary+".original"
	var own := DirAccess.open(campaign_parent.get_base_dir())
	if not check(DirAccess.rename_absolute(ordinary,parked)==OK and own.create_link(campaign,ordinary)==OK
		and own.is_link("expedition_v2"),"reverse alias from ordinary path to valid campaign in disposable home"):return false
	mount()
	keyboard(KEY_ENTER)
	var refused: bool=(failed_with_focus() and host.session.view().get("error")=="not_open"
		and files(campaign)==campaign_before and files(parked)==normal_before)
	if not check(refused and DirAccess.remove_absolute(ordinary)==OK and DirAccess.rename_absolute(parked,ordinary)==OK,
		"ordinary loader cannot mount the valid campaign through a symbolic link; both trees unchanged"):return false
	# Actual focused Back button by A and then choose ordinary again.
	pad(JOY_BUTTON_A)
	if not check(has_menu(["Обычный профиль","Продолжить экспедицию"])
		and root.gui_get_focus_owner()==host._rows[0],"failed ordinary open exposes a reachable Back and restores chooser focus"):return false
	keyboard(KEY_ENTER)
	var restored: bool=is_instance_valid(host.desk) and host.session._root==ordinary and files(ordinary)==normal_before
	discard_host()
	return check(restored,"new explicit ordinary choice after Back opens the restored same journal")

func corrupt_then_ordinary(campaign_before: Dictionary, normal_before: Dictionary) -> bool:
	var tip := campaign.path_join("000001.tip")
	var original := FileAccess.get_file_as_bytes(tip)
	var invalid: Dictionary=bytes_to_var(original)
	invalid.data.heads[0]="0".repeat(64)
	invalid.digest=Co.A.digest(invalid.data)
	var f := FileAccess.open(tip,FileAccess.WRITE)
	if not check(f!=null and f.store_buffer(var_to_bytes(invalid)),
		"replace a real tip with a well-encoded but inconsistent head only in the test home"):return false
	f.close()
	var corrupted := files(campaign)
	mount()
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	var refused: bool=(failed_with_focus() and files(campaign)==corrupted and files(ordinary)==normal_before)
	if not check(refused,"corrupt campaign fails closed; no reset, rewrite or automatic ordinary fallback"):return false
	keyboard(KEY_ESCAPE)
	keyboard(KEY_ENTER)
	var correct: bool=is_instance_valid(host.desk) and host.session._root==ordinary and not host.session._ward_study
	discard_host()
	f=FileAccess.open(tip,FileAccess.WRITE)
	if f==null or not f.store_buffer(original): return false
	f.close()
	return check(correct and files(campaign)==campaign_before and files(ordinary)==normal_before,
		"the next explicitly chosen normal profile still mounts its own unchanged bytes")

func refused_continue(label: String, message: String, normal_before: Dictionary) -> bool:
	var before := tree(campaign)
	mount()
	if not check(has_menu(["Обычный профиль","Продолжить экспедицию"]),"real Continue offered for recognizable slot: "+label):return false
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	if not check(failed_with_focus() and host._mount_problem.contains(message)
		and tree(campaign)==before and files(ordinary)==normal_before,
		"no file/directory changed after refused Continue: "+label):return false
	pad(JOY_BUTTON_B)
	var back: bool = has_menu(["Обычный профиль","Продолжить экспедицию"]) and root.gui_get_focus_owner()==host._rows[0]
	discard_host()
	return check(back,"player can return from "+label)

func partial_campaigns(ticket: Dictionary, seq: int, normal_before: Dictionary) -> bool:
	var full := tree(campaign)
	var parked := campaign+".complete"
	if not check(DirAccess.rename_absolute(campaign,parked)==OK and make_dir(campaign)
		and make_dir(campaign.path_join("ledger")),"isolate genuine scope for initial empty-ledger cut"):return false
	for name in ["genesis","000000.tip"]:
		if DirAccess.copy_absolute(parked.path_join(name),campaign.path_join(name))!=OK:return false
	if not check(tree(campaign).size()==3 and tree(parked)==full,"exact recognizable genesis+tip0+empty ledger"):return false
	if not refused_continue("empty ledger","Не хватает подтверждённой",normal_before):return false
	for entry in ["genesis","000000.tip","ledger"]:
		if DirAccess.remove_absolute(campaign.path_join(entry))!=OK:return false
	if not check(DirAccess.remove_absolute(campaign)==OK and DirAccess.rename_absolute(parked,campaign)==OK
		and tree(campaign)==full,"restore the genuine reopened profile without any app write"):return false
	var tip := campaign.path_join("%06d.tip"%seq)
	var last: Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(campaign.path_join("%06d.event"%seq))).data.command
	var sidecar := wal(campaign,ticket)
	var tip_bytes := FileAccess.get_file_as_bytes(tip)
	var frame := FileAccess.get_file_as_bytes(sidecar)
	if not check(last.kind=="battle_open" and last.challenge==ticket.challenge and frame.size()==Co.Progress.ROW
		and not tip_bytes.is_empty() and DirAccess.remove_absolute(tip)==OK and DirAccess.remove_absolute(sidecar)==OK,
		"genuine t1 cut with retained battle_open and no final .tip or .frames"):return false
	if not refused_continue("unmarked open without WAL","Не хватает подтверждённой",normal_before):return false
	if not check(not FileAccess.file_exists(tip) and not FileAccess.file_exists(sidecar) and put(tip,tip_bytes),
		"no automatic marking and no sidecar created"):return false
	if not refused_continue("committed opening without WAL","Не найден файл",normal_before):return false
	if not check(put(sidecar,frame+PackedByteArray([0x51])),"one actual accepted frame plus incomplete suffix"):return false
	if not refused_continue("fractional active WAL","Не хватает подтверждённой",normal_before):return false
	if not put(sidecar,frame):return false
	var ledger := campaign.path_join("ledger")
	var projection := Co.Store.load(ledger)
	var rev: int=projection.generation
	var files_before := {}
	for suffix in ["profile","run","commit"]:
		var path := ledger.path_join(Co.Store._name(rev,suffix))
		files_before[path]=FileAccess.get_file_as_bytes(path)
		if DirAccess.remove_absolute(path)!=OK:return false
	if not check(Co.Store.load(ledger).get("ok",false),"valid but older projected Meta head"):return false
	if not refused_continue("confirmed route with older Meta head","Не хватает подтверждённой",normal_before):return false
	for path in files_before:
		if not put(path,files_before[path]):return false
	return check(tree(campaign)==full,"exact original genuine t1 profile unchanged after restoring negative fixture mutations")

func cold_resume() -> bool:
	var normal_before := files(ordinary)
	var before := files(campaign)
	mount()
	if not check(has_menu(["Обычный профиль","Продолжить экспедицию"]) and host.desk==null,"cold actual startup offers Continue, not recreate"):return false
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	var s: Dictionary=host.session.view()
	if not check(is_instance_valid(host.desk) and s.battle_resumable and s.ticket.get(Ward.TICKET_KEY,{}).get("skill")==Ward.TRAIL
		and files(campaign)==before and files(ordinary)==normal_before,"cold campaign verified and standard scene mounted without writes"):return false
	press("fight")
	var duel: Control=host.active_duel
	if not check(is_instance_valid(duel) and duel.snapshot.tick==1 and duel.snapshot.trail_study.energy==4
		and host._ticket==s.ticket and files(campaign)==before and files(ordinary)==normal_before,
		"separate process loads the actual acknowledged t1, no new event or ordinary change"):return false
	var seq: int=host.session._route_seq
	discard_host()
	return (partial_campaigns(s.ticket,seq,normal_before) and reverse_alias(before,normal_before)
		and corrupt_then_ordinary(before,normal_before) and open_ordinary(normal_before))

# Choose a deterministic policy in memory, then exercise it through real
# viewport controls and compare every acknowledged frame, not just outcome.
func planned_finish(initial: Dictionary, ticket: Dictionary) -> Dictionary:
	var bound := Ward.bind(ticket)
	if bound.is_empty():return {}
	for style in [0,1,2]:
		var state := initial.duplicate(true)
		var frames := []
		while state.outcome=="running" and state.tick<1500:
			var move := Vector2i.ZERO
			var delta := Vector2i(state.enemy_x-state.x,state.enemy_y-state.y)
			var aim := Vector2i(signi(delta.x),signi(delta.y))
			if aim==Vector2i.ZERO:aim=Vector2i.RIGHT
			var zone := C.hazard(state)
			var action := 0
			var close := not zone.is_empty() and C.contains(zone,state.x,state.y)
			if state.tick==1:
				move=Vector2i.RIGHT # actual new movement input at t2 after cold mount
			else:
				if state.phase in ["recover","relocate"]:
					move=Vector2i(-signi(state.x),-signi(state.y))
				elif close:
					move=Vector2i.LEFT if zone.shape=="strip" and zone.half_x<zone.half_y else Vector2i.DOWN
				if (state.phase=="approach" and state.mine_placed<0 and state.tick+1>=state.mine_ready
						and maxi(absi(delta.x),absi(delta.y))>[340,260,210][style] and state.prev_action!=C.PLACE):
					action=C.PLACE
				elif style>0 and not close and delta.length()<=205 and state.tick+1>=state.light_ready and state.prev_action!=C.LIGHT:
					action=C.LIGHT
			var f:={"tick":state.tick+1,"actor_id":C.PLAYER,"move_x":move.x,"move_y":move.y,"aim_x":aim.x,"aim_y":aim.y,"action_bits":action}
			var advanced: Dictionary=bound.advance.call(state,f)
			if not advanced.ok:break
			state=advanced.state
			frames.append(f)
		if state.outcome=="victory":return {"frames":frames,"state":state,"style":style}
	return {}

func drive_accepted_frame(f: Dictionary, duel: Control) -> bool:
	axis(JOY_AXIS_LEFT_X,f.move_x)
	axis(JOY_AXIS_LEFT_Y,f.move_y)
	axis(JOY_AXIS_RIGHT_X,f.aim_x)
	axis(JOY_AXIS_RIGHT_Y,f.aim_y)
	match f.action_bits:
		C.PLACE:pad(JOY_BUTTON_Y)
		C.LIGHT:pad(JOY_BUTTON_A)
	return duel.advance_seconds(duel.DT)==1 and duel.last_frame==f

func continue_and_finish() -> bool:
	var ordinary_before := tree(ordinary)
	var saved := tree(campaign)
	mount()
	if not check(has_menu(["Обычный профиль","Продолжить экспедицию"]) and not is_instance_valid(host.desk)
		and tree(campaign)==saved,"chooser only reads the accepted source cut"):return false
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	var opened: Dictionary=host.session.view()
	var initial_seq: int=host.session._route_seq
	var before_meta := Co.Store.load(campaign.path_join("ledger"))
	if not check(host.session is Launch.CommittedCampaign and not host.session._admitting
		and opened.battle_resumable and tree(campaign)==saved and tree(ordinary)==ordinary_before,
		"same strict-admitted instance; Continue does not write or keep admission mode active"):return false
	press("fight")
	var duel: Control=host.active_duel
	if not check(is_instance_valid(duel) and duel.snapshot.tick==1 and duel.snapshot.trail_study.energy==4
		and host._ticket==opened.ticket and tree(campaign)==saved,"exact t1 reattach on the same instance is also read-only"):return false
	duel.set_physics_process(false)
	var x0: int=duel.snapshot.x
	var active_path := wal(campaign,opened.ticket)
	var prefix := FileAccess.get_file_as_bytes(active_path)
	var plan := planned_finish(duel.snapshot,opened.ticket)
	if not check(not plan.is_empty() and prefix.size()==Co.Progress.ROW,"winning input plan from exact witnessed t1; original WAL unchanged"):return false
	if not check(drive_accepted_frame(plan.frames[0],duel) and duel.snapshot.tick==2 and duel.snapshot.x==x0+24
		and duel.last_frame.move_x==1 and duel.last_frame.action_bits==0,
		"new positive t2 action passed through real viewport input and accepted by the same strict-admitted subclass"):return false
	var at_two:=FileAccess.get_file_as_bytes(active_path)
	var only_frame:=saved.duplicate()
	only_frame["battle_progress/"+opened.challenge+".frames"]=FileAccess.get_sha256(active_path)
	if not check(at_two.size()==2*Co.Progress.ROW and at_two.slice(0,Co.Progress.ROW)==prefix
		and tree(campaign)==only_frame and host.session._route_seq==initial_seq,
		"t2 appends exactly one 46-byte row; no route event, Meta write or changed prefix"):return false
	for f: Dictionary in plan.frames.slice(1):
		if not check(drive_accepted_frame(f,duel),"acknowledged real viewport frame "+str(f.tick)):return false
	var settled: Dictionary=host.session.view()
	var end_seq := initial_seq+1
	if not check(duel.snapshot==plan.state and not is_instance_valid(host.active_duel) and host.last_submission.get("ok",false)
		and settled.outcome=="boss_victory" and settled.phase=="finished" and settled.contract_wins=={opened.run_id:"close_sluice"}
		and settled.receipts.size()==2 and settled.pending.is_empty() and host.session._route_seq==end_seq,
		"real Heart terminal accepted by the same route Authority, exactly one route event"):return false
	var found: Dictionary=settled.receipts[0]
	var extracted: Dictionary=settled.receipts[1]
	var item: String=found.outcome.pending
	var after_meta := Co.Store.load(campaign.path_join("ledger"))
	if not check(found.kind=="found" and extracted.kind=="evacuate" and extracted.outcome.secured_now==[item]
		and settled.owned.has(item) and not opened.owned.has(item) and settled.owned.size()==opened.owned.size()+1
		and opened.owned.keys().all(func(id):return settled.owned.get(id)==opened.owned[id])
		and after_meta.generation==before_meta.generation+2,
		"one genuine item award from the single terminal, with only found+evacuate projection records"):return false
	var terminal: Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(campaign.path_join("%06d.event"%end_seq))).data.command
	var after := tree(campaign)
	var new_paths : Array = after.keys().filter(func(rel):return not saved.has(rel))
	if not check(terminal.kind=="battle" and terminal.challenge==opened.challenge and terminal.frames.size()==duel.snapshot.tick
		and terminal.frames.slice(1)==plan.frames and FileAccess.get_file_as_bytes(active_path).size()==terminal.frames.size()*Co.Progress.ROW
		and new_paths.size()==8 and new_paths.has("%06d.event"%end_seq) and new_paths.has("%06d.tip"%end_seq)
		and only_frame.keys().all(func(rel):return rel=="battle_progress/"+opened.challenge+".frames" or only_frame[rel]==after.get(rel))
		and tree(ordinary)==ordinary_before,"one event+tip, two Meta generations, admitted full tape and intact prior route/ordinary bytes"):return false
	var retry: Dictionary=host.session.dispatch(terminal)
	if not check(retry.get("retry",false) and retry.owned==settled.owned and tree(campaign)==after,
		"exact real terminal retry confirms instead of issuing a second award"):return false
	print("CAMPAIGN LIVE WIN ticks=",duel.snapshot.tick," policy=",plan.style," route=",initial_seq,"->",end_seq,
		" reward=",item," frames_sha=",Co.A.digest(terminal.frames))
	discard_host()
	mount()
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	var restored: Dictionary=host.session.view()
	var okay := check(is_instance_valid(host.desk) and restored==settled and tree(campaign)==after and tree(ordinary)==ordinary_before,
		"strict Continue after actual settlement restores the same visible result without awarding again")
	discard_host()
	return okay

func cold_after_finish() -> bool:
	var ordinary_before := tree(ordinary)
	var saved := tree(campaign)
	mount()
	if not check(has_menu(["Обычный профиль","Продолжить экспедицию"]) and not is_instance_valid(host.desk),
		"another OS process offers the closed campaign without selecting it upfront"):return false
	pad(JOY_BUTTON_DPAD_DOWN)
	pad(JOY_BUTTON_A)
	var result: Dictionary=host.session.view()
	if not check(is_instance_valid(host.desk) and result.get("outcome")=="boss_victory"
		and not result.battle_resumable and result.ticket.is_empty() and result.contract_wins=={result.run_id:"close_sluice"}
		and result.receipts.size()==2 and result.receipts[0].kind=="found" and result.receipts[1].kind=="evacuate"
		and result.receipts[1].outcome.secured_now==[result.receipts[0].outcome.pending]
		and tree(campaign)==saved and tree(ordinary)==ordinary_before,
		"persistent terminal and one granted item read again without changing either profile"):return false
	var terminal: Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(
		campaign.path_join("%06d.event"%host.session._route_seq))).data.command
	var retry: Dictionary=host.session.dispatch(terminal)
	var ok := check(terminal.frames[0].action_bits==Ward.TRAIL_OPCODE and terminal.frames[1].move_x==1
		and retry.get("retry",false) and retry.owned==result.owned and tree(campaign)==saved and tree(ordinary)==ordinary_before,
		"same real t1/t2 input tape and old receipt replayed without issuing a new award")
	discard_host()
	return ok

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var user := ProjectSettings.globalize_path("user://").simplify_path()
	var xdg := OS.get_environment("XDG_DATA_HOME").simplify_path()
	if args.size()!=1 or xdg.is_empty() or not xdg.get_file().begins_with("campaign-proof.") \
			or not user.begins_with(xdg.trim_suffix("/")+"/"):
		quit(2)
		return
	root.size=Vector2i(800,600)
	ordinary=user.path_join("expedition_v2")
	campaign_parent=user.path_join(Launch.CAMPAIGN_HOME)
	campaign=campaign_parent.path_join(Launch.CAMPAIGN_ID)
	var ok := false
	if args[0]=="source":
		mount()
		ok=check(has_menu(["Обычный профиль","Новая экспедиция"]) and not DirAccess.dir_exists_absolute(ordinary)
			and not DirAccess.dir_exists_absolute(campaign),"fresh startup does not create even the ordinary slot")
		discard_host()
		if not ok or not make_dir(ordinary):
			quit(1)
			return
		var old := Co.new()
		if old.open_session(ordinary,Items.copy_v1(),"local_player").get("ok",false):
			var prior := old.dispatch({"kind":"launch","run_id":"existing_ordinary","seed":21,
				"archetype":"counter","selection":{},"insured":""})
			var before := files(ordinary)
			ok=prior.get("ok",false) and negative_slots(before) and open_ordinary(before)
			if ok: ok=await earn_on_primary_menu(before)
			ok=ok and check(files(ordinary)==before,"all original files unchanged after gameplay in other slot")
	elif args[0]=="cold":
		ok=cold_resume()
	elif args[0]=="live":
		ok=continue_and_finish()
	elif args[0]=="live-post":
		ok=cold_after_finish()
	print("CAMPAIGN LAUNCHER %s checks=%d failures=%d" % [args[0],checks,failures])
	quit(0 if ok and failures==0 else 1)
