extends "./study_draw_exit.gd"
## Runs the actual private Host, Coordinator, Authority and frame WAL against
## one retained ordinary T1 boss draw with its exact already-open retry at t0.

class LimitedSession extends Session:
	var record_limit := Co.MAX_RECORDS
	func _draw_record_limit() -> int:
		return record_limit

class LimitedHost extends Host:
	var record_limit := Co.MAX_RECORDS
	func _open_fixture(dir: String) -> Dictionary:
		session=LimitedSession.new()
		session.record_limit=record_limit
		return session.open_session(dir,Items.copy_v1(),"local_player",[])

var record_limit := Co.MAX_RECORDS

func spawn(dir: String) -> bool:
	host=LimitedHost.new()
	host.record_limit=record_limit
	if not ck(host.configure_fixture(dir),"explicit disposable profile only"):return false
	root.add_child(host)
	return ck(is_instance_valid(host.desk) and host.session.view().get("ok",false),"cold private Host and actual Hub")

func _fill_boundary(path: String, tape: Array, seq: int, from_retry: bool) -> bool:
	record_limit=seq+3
	if not spawn(path): return false
	var start := view()
	if not ck(host.session._route_seq==seq and start.phase=="battle" and not start.battle_resumable
		and not start.has("battle_open_blocked") and start.has("draw_exit")==from_retry,
		"three slots allow a new "+("retry" if from_retry else "first fight")): return false
	var b := button("fight")
	if b==null: return false
	b.grab_focus()
	send_pad(JOY_BUTTON_A,true)
	send_pad(JOY_BUTTON_A,false)
	var duel: Control=host.active_duel
	if not ck(is_instance_valid(duel) and duel.snapshot.tick==0 and host._ticket==start.ticket
		and host.session._route_seq==seq+1 and ev(path,seq+1).kind=="battle_open","last admissible open is a real one at t0"):return false
	duel.set_physics_process(false)
	var before_ticks := snapshots(path)
	var reopened := LimitedSession.new()
	# Exact already-open resume bypasses fresh-open reserve even when two
	# slots remain; no new transcript is created or historical bytes changed.
	reopened.record_limit=record_limit
	var loaded := reopened.open_session(path,raw,"local_player")
	var continued := reopened.resume_battle(loaded.get("ticket",{}))
	if not ck(loaded.get("battle_resumable",false) and not loaded.has("battle_open_blocked")
		and continued.get("ok",false) and continued.state.tick==0 and snapshots(path)==before_ticks,
		"cold resume of the already-open attempt costs zero records"):return false
	var accepted := 0
	for f: Dictionary in tape:
		if not drive(f,duel): break
		accepted+=1
	if not ck(accepted==3600 and duel.snapshot.outcome=="draw" and view().last_battle=="draw"
		and host.session._route_seq==seq+2 and ev(path,seq+2).frames==tape,
		"actual 3600 viewport inputs settle a draw in the penultimate slot"):return false
	var stable := snapshots(path)
	var s := view()
	if not ck(s.get("battle_open_blocked",false) and s.has("draw_exit")
		and not host.desk._buttons.has("fight") and _body_labels(host.desk).has("В журнале нет места на новый бой."),
		"last slot offers real withdrawal and no new fight"):return false
	var raw_replay := {"kind":"battle","run_id":s.run_id,"node":s.node,"challenge":s.challenge,"frames":tape}
	if not ck(host.session.resume_battle(s.ticket).get("error")=="draw_exit_slot_reserved"
		and host.session.dispatch(raw_replay).get("error")=="draw_exit_slot_reserved" and snapshots(path)==stable,
		"retry open and legacy replay both cannot take existing exit slot"):return false
	b.pressed.emit()
	host.desk.request_combat()
	if not ck(not is_instance_valid(host.active_duel) and snapshots(path)==stable
		and root.gui_get_focus_owner()==button("draw_withdraw"),"stale/direct action is inert and exit owns focus"):return false
	if not click("draw_withdraw") or not accept("confirm with synthetic gamepad at the last slot"):return false
	var end := view()
	var receipt: Dictionary=end.receipts[0].outcome
	if not ck(end.outcome=="withdrew_after_draw" and end.owned==s.owned and end.contract_wins==s.contract_wins
		and receipt.secured_now.is_empty() and receipt.landmark_choice==s.draw_exit.beacon and end.receipts.size()==1,
		"single exact last-slot loss, no reward, no contract, Beacon remains"):return false
	if not verify_delta(path,stable,seq+3):return false
	var done := snapshots(path)
	await shutdown()
	if not spawn(path):return false
	if not ck(view()==end and host.session.dispatch(s.draw_exit.command).get("error")=="withdraw_already_confirmed"
		and snapshots(path)==done,"full opt-in cold view and exact lost-reply retry are idempotent"): return false
	var plain := Co.new()
	return ck(plain.open_session(path,raw,"local_player").get("error")=="historical_command_rejected"
		and snapshots(path)==done,"old ordinary interpreter fails closed on the opt-in write")

func _blocked_first(path: String, seq: int, plain_path: String) -> bool:
	record_limit=seq+2
	if not spawn(path):return false
	var s := view()
	var before := snapshots(path)
	if not ck(s.phase=="battle" and s.get("battle_open_blocked",false) and not s.has("draw_exit")
		and not host.desk._buttons.has("fight") and _body_labels(host.desk).has("В журнале нет места на новый бой."),
		"first fight lacks one slot; don't invent a retreat before any draw"):return false
	if not ck(host.session.resume_battle(s.ticket).get("error")=="draw_exit_slot_reserved" and snapshots(path)==before,
		"penultimate opening rejected before creating WAL or intent"):return false
	var plain := Co.new()
	var old := plain.open_session(plain_path,raw,"local_player")
	var started := plain.resume_battle(old.get("ticket",{}))
	return ck(old.ticket==s.ticket and not old.has("battle_open_blocked") and started.get("ok",false)
		and started.state.tick==0 and ev(plain_path,seq+1).kind=="battle_open",
		"ordinary snapshot, exact ticket and open unaffected by the private reserve")

func _blocked_retry(path: String, seq: int, full: bool) -> bool:
	record_limit=seq+int(not full)
	if not spawn(path):return false
	var s := view()
	var before := snapshots(path)
	if not ck(s.last_battle=="draw" and s.get("battle_open_blocked",false) and not host.desk._buttons.has("fight"),
		"retained verified draw refuses fresh retry with one/zero slots"):return false
	if not full:
		if not ck(s.has("draw_exit") and root.gui_get_focus_owner()==button("draw_withdraw"),
			"existing safe exit remains focused after denying the retry"):return false
		if not click("draw_withdraw") or not accept("real conservative exit at one slot"):return false
		return ck(view().outcome=="withdrew_after_draw" and ev(path,seq+1).kind=="draw_withdraw","old draw can still use its reserved exit")
	var cmd: Dictionary=host.session._after_verified_draw(host.session._state)
	if not ck(not cmd.is_empty() and not s.has("draw_exit") and not host.desk._buttons.has("draw_withdraw")
		and s.get("draw_exit_full",false)
		and _body_labels(host.desk).has("Ничья. Журнал заполнен: ни повтор, ни отступление не записать."),
		"old fully occupied history has genuine draw, but UI cannot offer either write"):return false
	return ck(host.session.resume_battle(s.ticket).get("error")=="draw_exit_slot_reserved"
		and host.session.dispatch(cmd).get("error")=="journal_full" and snapshots(path)==before,
		"repeated requests against the fully occupied old profile never rewrite, compact, or settle")

func _legacy_open_cold(path: String, seq: int, frame: Dictionary) -> bool:
	record_limit=seq+1
	if not spawn(path):return false
	var before := snapshots(path)
	var s := view()
	if not ck(s.battle_resumable and not s.has("draw_exit") and not s.has("battle_open_blocked")
		and button("fight").text=="Продолжить бой","historical late opening is not retroactively refused"):return false
	if not click("fight"):return false
	var duel: Control=host.active_duel
	if not ck(is_instance_valid(duel) and duel.snapshot.tick==0 and host._ticket==s.ticket
		and snapshots(path)==before,"historical penultimate opening resumes without another event"):return false
	duel.set_physics_process(false)
	if not ck(drive(frame,duel) and duel.snapshot.tick==1,"one real accepted tick in that already-open battle"):return false
	var tick1 := snapshots(path)
	await shutdown()
	if not spawn(path):return false
	if not click("fight"):return false
	return ck(host.active_duel.snapshot.tick==1 and host._ticket==s.ticket and host.session._route_seq==seq
		and snapshots(path)==tick1,"new cold Host reattaches to exact t1 without consuming the last outcome slot")

func _start()->void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2 or not args[0].is_absolute_path() or not args[1].is_absolute_path() \
		or args[1].get_file()!="test_profiles" or DirAccess.make_dir_absolute(args[1])!=OK:
		quit(2)
		return
	root.size=Vector2i(800,600)
	var source := args[0]
	var before := snapshots(source)
	var tail := 0
	while FileAccess.file_exists(source.path_join("%06d.event"%(tail+1))): tail+=1
	if not ck(tail>=4,"input is a complete retained native route"):
		quit(1)
		return
	var probe := Session.new()
	var replay := ev(source,tail-1)
	var old_open := ev(source,tail-2)
	var later_open := ev(source,tail)
	var end := tail-1
	var start := end-2
	var out := args[1]
	var okay := ck(replay.kind=="battle" and replay.frames.size()==3600 and replay.challenge==old_open.challenge
		and old_open.kind=="battle_open" and later_open.kind=="battle_open" and later_open.challenge!=old_open.challenge,
		"retained inputs contain the ordinary outcome and next opening")
	okay = ck(Co.MAX_RECORDS==4096 and probe._has_draw_room(4094,3) and not probe._has_draw_room(4095,3)
		and not probe._has_draw_room(4096,3) and probe._has_draw_room(4096,1)
		and not probe._has_draw_room(4097,1),"literal 4096 arithmetic; not a physical 4096-record run") and okay
	if okay:
		# Trim only OPEN/outcome tails, which have no Meta ops. Every copied
		# route record and Meta byte came from real ordinary evidence.
		for spec in [["first_ok",start,old_open.challenge],["first_blocked",start,old_open.challenge],
			["ordinary",start,old_open.challenge],["retry_ok",end,later_open.challenge],
			["retry_blocked",end,later_open.challenge],["full",end,later_open.challenge],["legacy_open",tail,""]]:
			var dest := out.path_join(spec[0])
			if not ck(copy_tree(source,dest,spec[1],spec[2]+".frames"),"new fixture cut "+spec[0]):
				okay=false
				break
		# The start cut also excludes the later retry's empty sidecar.
		for name in ["first_ok","first_blocked","ordinary"]:
			var extra := out.path_join(name).path_join("battle_progress/"+later_open.challenge+".frames")
			if not ck(DirAccess.remove_absolute(extra)==OK,"drop only the later empty retry sidecar from disposable "+name):
				okay=false
				break
	if okay:
		# Let a real ordinary Coordinator verify only the copy, because opening
		# takes a route lock and can repair an unconfirmed ledger projection.
		var ordinary := Co.new()
		var copied := out.path_join("legacy_open")
		var v := ordinary.open_session(copied,raw,"local_player")
		var p := Progress.read(DirAccess.open(copied),v.ticket) if v.get("ok",false) else {}
		okay = ck(v.get("ok",false) and v.challenge==later_open.challenge and v.last_battle=="draw"
			and p.get("ok",false) and p.state.tick==0 and snapshots(copied)==before,
			"ordinary copy verifies the genuine draw and its unique already-open t0 and changes no bytes")
	if okay: okay=await _fill_boundary(out.path_join("first_ok"),replay.frames,start,false)
	await shutdown()
	if okay: okay=_blocked_first(out.path_join("first_blocked"),start,out.path_join("ordinary"))
	await shutdown()
	if okay: okay=await _fill_boundary(out.path_join("retry_ok"),replay.frames,end,true)
	await shutdown()
	if okay: okay=_blocked_retry(out.path_join("retry_blocked"),end,false)
	await shutdown()
	if okay: okay=_blocked_retry(out.path_join("full"),end,true)
	await shutdown()
	if okay: okay=await _legacy_open_cold(out.path_join("legacy_open"),tail,replay.frames[0])
	await shutdown()
	okay=ck(snapshots(source)==before,"all input evidence remains byte-identical") and okay
	print("DRAW EXIT RESERVE checks=",n," failures=",problems," passed=",okay and problems==0)
	quit(0 if okay and problems==0 else 1)
