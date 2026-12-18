extends "./balance_live_boss.gd"
## Real ordinary ticket, event and WAL snapshots; this test never alters the inputs.
const Host := preload("res://training/expedition_draw_exit/host.gd")
const Co := preload("res://core/expedition/coordinator.gd")
const Session := preload("res://training/expedition_draw_exit/session.gd")
const Progress := preload("res://core/expedition/battle_progress.gd")
class ScopeSpy extends Host:
	var scopes: Array[String] = []
	var opens: Array[String] = []
	func _fixture_scope(dir: String) -> bool:
		scopes.append(dir)
		return super._fixture_scope(dir)
	func _open_fixture(dir: String) -> Dictionary:
		opens.append(dir)
		return super._open_fixture(dir)

var host: Node
var n := 0

func _initialize() -> void: call_deferred("_start")
func ck(ok: bool,msg: String) -> bool:
	n += 1
	return expect(ok,msg)

func snapshots(path: String) -> Dictionary:
	var result := {}
	for name: String in DirAccess.get_files_at(path):
		result[name]=FileAccess.get_sha256(path.path_join(name))
	for folder: String in DirAccess.get_directories_at(path):
		for rel: String in snapshots(path.path_join(folder)):
			result[folder.path_join(rel)]=FileAccess.get_sha256(path.path_join(folder).path_join(rel))
	return result

func ev(dir: String,i: int) -> Dictionary:
	return bytes_to_var(FileAccess.get_file_as_bytes(dir.path_join("%06d.event"%i))).data.command

func inspect(dir: String) -> Dictionary:
	var genesis: Dictionary=bytes_to_var(FileAccess.get_file_as_bytes(dir.path_join("genesis"))).data
	var state := A.blank(M.new_pair(raw,genesis.profile_id,genesis.items))
	var seq:=0
	var beacon_seq:=0
	var last_ticket := {}
	var last := {}
	while FileAccess.file_exists(dir.path_join("%06d.event"%(seq+1))):
		seq += 1
		var cmd := ev(dir,seq)
		if cmd.kind=="battle": last_ticket=A.ticket(state); last=cmd
		if cmd.kind=="secure": beacon_seq=seq
		var step := A.reduce(raw,state,cmd)
		if not ck(step.ok,"accepted original event "+str(seq)): return {}
		state=step.state
	if not ck(seq>0 and state.last_battle=="draw" and (last.node!="breach" or seq==beacon_seq+3),
		"cold canonical selected cut ends immediately after genuine draw"):return {}
	var p:=Progress.read(DirAccess.open(dir),last_ticket)
	if not ck(p.ok and p.state.tick==3600 and p.state.outcome=="draw" and p.frames==last.frames
		and FileAccess.get_file_as_bytes(dir.path_join("battle_progress/"+last_ticket.challenge+".frames")).size()==46*3600,
		"exact original 3,600 accepted ordinary frames match actual frame WAL and terminal replay"):return {}
	return {"seq":seq,"beacon_seq":beacon_seq,"state":state,"ticket":last_ticket,"wal":p}

func copy_tree(src: String,dst: String,max_seq: int=999999,omit: String="") -> bool:
	if DirAccess.make_dir_absolute(dst)!=OK:return false
	for f:String in DirAccess.get_files_at(src):
		if f==omit:continue
		if (f.ends_with(".event") or f.ends_with(".tip")) and f.get_basename().to_int()>max_seq:continue
		if DirAccess.copy_absolute(src.path_join(f),dst.path_join(f))!=OK:return false
	for f:String in DirAccess.get_directories_at(src):
		if not copy_tree(src.path_join(f),dst.path_join(f),max_seq,omit):return false
	return true

func spawn(dir: String) -> bool:
	host=Host.new()
	if not ck(host.configure_fixture(dir),"explicit disposable profile only"):return false
	root.add_child(host)
	return ck(is_instance_valid(host.desk) and host.session.view().get("ok",false),"cold private Host and actual Hub")
func shutdown() -> void:
	if is_instance_valid(host): host.queue_free()
	await process_frame
	await process_frame
func view() -> Dictionary: return host.session.view()

func button(id: String) -> Button:
	var b: Button=host.desk._buttons.get(id)
	if not ck(is_instance_valid(b) and not b.disabled and b.is_visible_in_tree(),"visible enabled: "+id):return null
	return b
func click(id: String) -> bool:
	var b:=button(id)
	if b==null:return false
	b.pressed.emit()
	return true
func send_pad(code: JoyButton, down: bool) -> void:
	var evnt:=InputEventJoypadButton.new()
	evnt.button_index=code
	evnt.pressed=down
	root.push_input(evnt,true)
func press_escape() -> void:
	var e:=InputEventKey.new()
	e.keycode=KEY_ESCAPE
	e.physical_keycode=KEY_ESCAPE
	e.pressed=true
	root.push_input(e,true)
	e.pressed=false
	root.push_input(e,true)

func accept(label: String) -> bool:
	var b:=button("accept")
	if b==null:return false
	b.grab_focus()
	send_pad(JOY_BUTTON_A,true)
	send_pad(JOY_BUTTON_A,false)
	return ck(host.desk._confirm.is_empty(),label)

func verify_delta(dir: String,before: Dictionary,seq: int) -> bool:
	var after:=snapshots(dir)
	for old:String in before:
		if not ck(after.get(old)==before[old],"unchanged historical "+old):return false
	var names:=after.keys().filter(func(x):return not before.has(x))
	names.sort()
	print("DRAW EXIT files=",names)
	return ck(names.size()>=2 and names.size()<=7 and names.has("%06d.event"%seq) and names.has("%06d.tip"%seq)
		and names.all(func(x):return str(x).begins_with("ledger/") or x=="%06d.event"%seq or x=="%06d.tip"%seq),
		"exact one new route command, only normal Meta checkpoint files")

func exit_case(src: String, path: String, evidence: Dictionary, pre_beacon: bool=false) -> bool:
	if not ck(copy_tree(src,path),"disposable copy") or not spawn(path):return false
	var before:=snapshots(path)
	var initial:=view()
	var opt:Dictionary=initial.draw_exit
	var command:Dictionary=opt.command
	if not ck(command.drawn_challenge==evidence.ticket.challenge and command.retry_challenge==initial.challenge
		and not initial.battle_resumable and command.drawn_challenge!=command.retry_challenge,
		"one fresh retry reserved by confirmed original draw; not yet opened"):return false
	if not ck(opt.beacon.is_empty() == pre_beacon,"Beacon shown only if truly secured"):return false
	var old:=button("draw_withdraw")
	if old==null or not click("draw_withdraw"):return false
	var prompt: String=host.desk._confirm.text
	print("DRAW EXIT prompt=",prompt.replace("\n"," | "))
	if not ck(prompt.contains("контракт не закроется") and prompt.contains("Новых наград не будет")
		and prompt.contains("Находка Маяка останется")==not pre_beacon and snapshots(path)==before,
		"consequences before confirmation and opening dialog writes nothing"):return false
	if not ck(root.gui_get_focus_owner()==button("cancel"),"safe cancel focus"):return false
	press_escape()
	old.pressed.emit()
	if not ck(host.desk._confirm.is_empty() and root.gui_get_focus_owner()==button("draw_withdraw")
		and before==snapshots(path),"real Escape cancels, restores focus, and stale button cannot act"):return false
	for field:String in ["drawn_challenge","retry_challenge","run_id","node"]:
		var forged:=command.duplicate()
		forged[field]="wrong"
		if not ck(host.session.dispatch(forged).get("error")=="draw_withdraw_stale" and snapshots(path)==before,
			"reject changed "+field+" without write"):return false
	var forged:=command.duplicate()
	forged.drawn_challenge=53
	if not ck(host.session.dispatch(forged).get("error")=="draw_withdraw_shape" and snapshots(path)==before,
		"reject changed wire type without write"):return false
	if not click("draw_withdraw") or not accept("confirm via actual gamepad focus"):return false
	var end:=view()
	if not ck(end.phase=="finished" and end.outcome=="withdrew_after_draw" and end.last_battle=="draw"
		and end.contract_wins==initial.contract_wins and end.owned==initial.owned and end.pending.is_empty()
		and end.ticket.is_empty() and end.receipts.size()==1,"terminal withdrawal, no new room clear, award, credit, or ticket"):return false
	var loss:Dictionary=end.receipts[0].outcome
	if not ck(loss.secured_now.is_empty() and loss.landmark_choice==opt.beacon and loss.wear==opt.wear and loss.lost.is_empty()
		and (opt.wear.is_empty() or end.wear.get(opt.wear.instance_id)==opt.wear),"existing ordinary loss settlement matches disclosed consequences"):return false
	if not verify_delta(path,before,evidence.seq+1):return false
	var done:=snapshots(path)
	await shutdown()
	if not spawn(path):return false
	return ck(view()==end and not host.desk._buttons.has("draw_withdraw") and not host.desk._buttons.has("fight")
		and host.session.dispatch(command).get("error")=="withdraw_already_confirmed" and snapshots(path)==done,
		"cold UI reads exactly one result; duplicate never spends or returns to fight")

func retry_case(src: String,path: String,evidence: Dictionary) -> bool:
	if not ck(copy_tree(src,path),"disposable retry copy") or not spawn(path):return false
	var initial:=view()
	var command:Dictionary=initial.draw_exit.command
	var ticket:Dictionary=initial.ticket
	var btn:=button("fight")
	if btn==null:return false
	btn.grab_focus()
	send_pad(JOY_BUTTON_A,true)
	send_pad(JOY_BUTTON_A,false)
	var duel: Control=host.active_duel
	if not ck(is_instance_valid(duel) and duel.snapshot.tick==0 and host._ticket==ticket and view().battle_resumable,
		"fresh A opens pre-issued retry once at t0 on real Duel"):return false
	duel.set_physics_process(false)
	btn.pressed.emit()
	send_pad(JOY_BUTTON_A,false)
	var fresh: Dictionary=view()
	if not ck(fresh.ticket==ticket and not fresh.has("draw_exit") and host.active_duel==duel
		and ev(path,evidence.seq+1).kind=="battle_open" and not FileAccess.file_exists(path.path_join("%06d.event"%(evidence.seq+2))),
		"stale release/click cannot open a second ticket"):return false
	var before:=snapshots(path)
	if not ck(host.session.dispatch(command).get("error")=="draw_withdraw_stale" and snapshots(path)==before,
		"during retry, old exit intent refused even before first frame"):return false
	if not ck(duel.advance_seconds(1.0/60.0)==1,"one accepted retry tick"):return false
	await shutdown()
	if not spawn(path):return false
	var labels:=_body_labels(host.desk)
	if not ck(labels.has("Повтор уже начат. Продолжите бой с сохранённого момента.")
		and not labels.has("Ничья. Рубеж удержан противником: нужен новый бой.")
		and button("fight").text=="Продолжить бой","cold open t1 describes continuing, not restarting"):return false
	if not ck(view().ticket==ticket and not view().has("draw_exit") and click("fight"),"cold reopen only offers same accepted retry"):return false
	duel=host.active_duel
	if is_instance_valid(duel):duel.set_physics_process(false)
	return ck(is_instance_valid(duel) and duel.snapshot.tick==1 and not FileAccess.file_exists(path.path_join("%06d.event"%(evidence.seq+2))),
		"cold retry resumes same ticket and t1, no new event")



func _body_labels(desk: Control) -> Array:
	return desk._list.get_children().filter(func(child):return child is Label).map(func(l):return l.text)

func scope_case(src: String, fixtures: String) -> bool:
	var original := fixtures.path_join("scope-original")
	var decoy := fixtures.path_join("scope-decoy")
	if not ck(copy_tree(src,original) and copy_tree(src,decoy),"two genuine disposable paths before changing override"):return false
	var original_before:=snapshots(original)
	var decoy_before:=snapshots(decoy)
	var spy:=ScopeSpy.new()
	if not ck(spy.configure_fixture(original) and spy.scopes==[original] and spy.opens.is_empty(),
		"captured valid path was scoped but not opened"):return false
	# The decoy would ALSO qualify if deliberately configured as its own test.
	spy.scopes.clear()
	spy.data_dir_override=decoy
	var untouched:=spy.session
	root.add_child(spy)
	if not ck(spy.scopes.is_empty() and spy.opens.is_empty() and spy.session==untouched and spy.desk==null
		and snapshots(original)==original_before and snapshots(decoy)==decoy_before,
		"post-configure mutation rejects before either filesystem scope probe or session open; both trees byte-identical"):return false
	spy.free()
	spy=ScopeSpy.new()
	if not ck(spy.configure_fixture(decoy),"exact same decoy is separately a valid selection"):return false
	root.add_child(spy)
	if not ck(spy.scopes==[decoy,decoy] and spy.opens==[decoy] and is_instance_valid(spy.desk)
		and snapshots(decoy)==decoy_before,"unmutated bound path revalidated on mount, opens exactly once without writes"):return false
	spy.free()

	var parked:=fixtures.path_join("scope-parked")
	spy=ScopeSpy.new()
	if not ck(spy.configure_fixture(original) and DirAccess.rename_absolute(original,parked)==OK
		and DirAccess.open(fixtures).create_link(decoy,original)==OK and DirAccess.open(fixtures).is_link(original.get_file()),
		"replace configured leaf with a symbolic link after bind"):return false
	root.add_child(spy)
	if not ck(spy.scopes==[original,original] and spy.opens.is_empty() and spy.desk==null
		and snapshots(parked)==original_before and snapshots(decoy)==decoy_before,
		"ready checks every path component again before opening a symlink target"):return false
	spy.free()

	spy=ScopeSpy.new()
	if not ck(spy.configure_fixture(parked) and DirAccess.rename_absolute(parked.path_join("genesis"),parked.path_join("genesis.saved"))==OK
		and DirAccess.open(parked).create_link(decoy.path_join("genesis"),parked.path_join("genesis"))==OK
		and DirAccess.open(parked).is_link("genesis"),"replace genesis with symlink after bind"):return false
	var swapped:=snapshots(parked)
	root.add_child(spy)
	var scoped_ok:=ck(spy.scopes==[parked,parked] and spy.opens.is_empty() and spy.desk==null
		and snapshots(parked)==swapped and snapshots(decoy)==decoy_before,
		"ready refuses replaced genesis before any session read, leaves both trees alone")
	spy.free()
	return scoped_ok

func race_case(src: String,path: String,evidence: Dictionary) -> bool:
	if not ck(copy_tree(src,path),"disposable race copy") or not spawn(path):return false
	var stale: Dictionary=view().draw_exit.command
	if not click("draw_withdraw"):return false
	var other:=Session.new()
	var opened:=other.open_session(path,raw,"local_player",[])
	if not ck(opened.ok and other.resume_battle(opened.ticket).ok,"different Coordinator already opened same retry"):return false
	var before:=snapshots(path)
	if not ck(host.session.dispatch(stale).get("error")=="draw_withdraw_stale",
		"stale independent session cannot withdraw an already opened retry"):return false
	return ck(ev(path,evidence.seq+1).kind=="battle_open" and snapshots(path)==before
		and view().battle_resumable and not view().has("draw_exit"),"locked re-evaluation keeps only the other writer's opening")

func axis(code: JoyAxis,value:int)->void:
	var e:=InputEventJoypadMotion.new()
	e.axis=code
	e.axis_value=float(value)
	root.push_input(e,true)
func drive(f: Dictionary, duel: Control)->bool:
	axis(JOY_AXIS_LEFT_X,f.move_x)
	axis(JOY_AXIS_LEFT_Y,f.move_y)
	axis(JOY_AXIS_RIGHT_X,f.aim_x)
	axis(JOY_AXIS_RIGHT_Y,f.aim_y)
	for pair:Array in [[JOY_BUTTON_A,C.LIGHT],[JOY_BUTTON_B,C.DASH],[JOY_BUTTON_X,C.GUARD],[JOY_BUTTON_Y,C.PLACE]]:
		send_pad(pair[0],pair[1]==f.action_bits)
	return duel.advance_seconds(1.0/60.0)==1 and duel.last_frame==f

func select_gate_then_draw(src: String,path: String, evidence: Dictionary) -> bool:
	if not ck(copy_tree(src,path,evidence.beacon_seq,evidence.ticket.challenge+".frames"),"copy exact independently verified pre-boss cut") \
		or not spawn(path):return false
	var initial:=view()
	if not ck(initial.node=="beacon" and initial.phase=="choose" and initial.pending.is_empty() and not initial.has("draw_exit"),
		"actual pre-boss prefix has earned Beacon, no exit from an unplayed battle"):return false
	if not click("room_gate") or not click("fight"):return false
	var duel: Control=host.active_duel
	duel.set_physics_process(false)
	for i in C.MAX_TICK:
		if not ck(drive(input_frame(duel.snapshot,false),duel),"true synthetic viewport frame at elite"):return false
		if duel.snapshot.outcome!="running":break
	if not ck(duel.snapshot.outcome=="victory" and view().pending.size()==1 and view().node=="gate","actual elite win with one pending trophy"):return false
	print("DRAW EXIT elite t",duel.snapshot.tick)
	var earned := view()
	if not click("room_breach") or not click("fight"):return false
	duel=host.active_duel
	duel.set_physics_process(false)
	for f:Dictionary in evidence.wal.frames:
		if not ck(drive(f,duel),"true synthetic viewport ordinary boss frame with elite trophy"):return false
	if not ck(duel.snapshot==evidence.wal.state and view().last_battle=="draw" and view().pending==earned.pending,
		"same mechanical actual T1 draw with pending elite trophy, no gift"):return false
	await shutdown()
	if not spawn(path):return false
	var before:=snapshots(path)
	var expected:Dictionary=view().draw_exit
	if not click("draw_withdraw"):return false
	var prompt: String=host.desk._confirm.text
	var items_lost:Array=earned.pending.keys()
	items_lost.sort()
	print("DRAW EXIT pending prompt=",prompt.replace("\n"," | "))
	if not ck(prompt.contains(str(items_lost[0]).left(6)) and prompt.contains("Износ") and not expected.wear.is_empty()
		and snapshots(path)==before,"UI shows actual pending item and exact predeclared wear before commit"):return false
	# Lose the response after the route/tip writes; existing projection recovers on cold opening.
	host.session._stop_after_event_for_test=true
	if not accept("accepted UI click with injected lost response"):return false
	if not ck(host.session.view().get("error")=="not_open","no speculative result before Meta projection"):return false
	await shutdown()
	if not spawn(path):return false
	var final := view()
	var receipt:Dictionary=final.receipts[0].outcome
	if not ck(final.phase=="finished" and final.outcome=="withdrew_after_draw" and final.last_battle=="draw"
		and final.owned==earned.owned and final.contract_wins==earned.contract_wins and final.pending.is_empty()
		and receipt.lost==items_lost and receipt.secured_now.is_empty() and final.wear.get(expected.wear.instance_id)==expected.wear,
		"cold forward-only projection applies real loss, preserves Beacon, no reward, no contract"):return false
	var seq:int=host.session._route_seq
	if not verify_delta(path,before,seq):return false
	var final_bytes:=snapshots(path)
	if not ck(host.session.dispatch(expected.command).get("error")=="withdraw_already_confirmed" and snapshots(path)==final_bytes,
		"exact retry after lost ACK spends nothing twice"):return false
	var plain:=Co.new()
	return ck(plain.open_session(path,raw,"local_player").get("error")=="historical_command_rejected"
		and snapshots(path)==final_bytes,"ordinary prior interpreter rejects opt-in event unchanged; no silent rollback")

func _start()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3 or not args[0].is_absolute_path() or not args[1].is_absolute_path() 		or not args[2].is_absolute_path() or args[2].get_file()!="test_profiles" or DirAccess.make_dir_absolute(args[2])!=OK:
		quit(2)
		return
	root.size=Vector2i(800,600)
	var blocked:=Host.new()
	ck(not blocked.configure_fixture("") and not blocked.configure_fixture(args[0])
		and not blocked.configure_fixture(ProjectSettings.globalize_path("user://").trim_suffix("/")),
		"no empty/default/original profile may open in the test Host")
	blocked.free()
	var normal_before:=snapshots(args[0])
	var ingress_before:=snapshots(args[1])
	var e:=inspect(args[0])
	var f:=inspect(args[1])
	var okay:=not e.is_empty() and not f.is_empty()
	if okay: okay=scope_case(args[0],args[2])
	if okay: okay=await exit_case(args[0],args[2].path_join("exit"),e)
	await shutdown()
	if okay: okay=await retry_case(args[0],args[2].path_join("retry"),e)
	await shutdown()
	if okay: okay=await exit_case(args[1],args[2].path_join("before_beacon"),f,true)
	await shutdown()
	if okay: okay=await race_case(args[0],args[2].path_join("race"),e)
	await shutdown()
	if okay: okay=await select_gate_then_draw(args[0],args[2].path_join("pending"),e)
	await shutdown()
	ck(snapshots(args[0])==normal_before and snapshots(args[1])==ingress_before,"every input fixture byte unchanged")
	print("ORDINARY DRAW RETREAT opt-in checks=",n," failures=",problems," passed=",okay and problems==0)
	quit(0 if okay and problems==0 else 1)
