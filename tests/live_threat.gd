extends "./meta_threat.gd"

const Host := preload("res://ui/expedition_host/host.gd")
const Arena := preload("res://ui/duel/duel.tscn")
var host: Node
var live_root := ""

func _initialize() -> void:
	call_deferred("_exercise")

func click(id: String) -> void:
	var button: Button = host.desk._buttons.get(id)
	check(button != null and not button.disabled,"expected enabled button: "+id)
	if button != null and not button.disabled:
		button.pressed.emit()

func bytes_in(dir: String) -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(dir):
		out[f] = FileAccess.get_sha256(dir.path_join(f))
	for f in DirAccess.get_files_at(dir.path_join("ledger")):
		var rel := "ledger/"+f
		out[rel] = FileAccess.get_sha256(dir.path_join(rel))
	return out

func walk(to: String) -> Dictionary:
	var v: Dictionary = host.session.view()
	var step: Dictionary = host.session.dispatch({"kind":"enter","run_id":v.run_id,"from":v.node,"to":to})
	check(step.ok,"enter live "+to)
	host.desk.refresh()
	return step

func finish_standard_battle() -> Dictionary:
	var v: Dictionary = host.session.view()
	var step: Dictionary = host.session.dispatch({"kind":"battle","run_id":v.run_id,"node":v.node,
		"challenge":v.challenge,"frames":winning_frames(v.encounter)})
	check(step.ok,"real fixture combat and settlement "+v.node)
	host.desk.refresh()
	return step

func through_elite(start: Dictionary) -> Dictionary:
	var early := walk(start.choices[0].id)
	check(early.get("ticket",{}).size()==5,"non-boss ticket has no tier override")
	if not early.ok or not finish_standard_battle().ok:
		return {}
	var at := walk("beacon")
	if not at.ok:
		return {}
	var r: Dictionary = host.session.dispatch({"kind":"secure","run_id":at.run_id,"node":at.node,"choice":at.offers[0].instance_id})
	check(r.ok,"secure an actual trophy")
	if not r.ok or not walk("gate").ok or not finish_standard_battle().ok:
		return {}
	return walk("breach")

func last_launch(dir: String) -> Dictionary:
	var maybe := {}
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".event"):
			var record: Dictionary = bytes_to_var(FileAccess.get_file_as_bytes(dir.path_join(f)))
			if record.data.command.kind=="launch":
				maybe=record.data.command
	return maybe

func attack_windows(tier: int, frames: Array) -> Dictionary:
	var replay := C.replay("counter",frames,"quarry_boss",tier)
	var warnings := []
	for step in replay.trace:
		for event in step.events:
			if event.kind == "warning":
				var zone: Dictionary = event.zone
				warnings.append({"phase":step.state.boss_phase,"shape":zone.shape,"lunge":zone.has("behavior"),
					"warning":zone.from_tick-step.state.warn_tick,"active":zone.until_tick-zone.from_tick})
	return {"terminal":replay.get("state",{}).get("outcome"),"warnings":warnings}

func _exercise() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		printerr("pass a private test directory")
		quit(2)
		return
	live_root=args[0]
	raw=Catalog.copy_v1()
	host=Host.new()
	host.data_dir_override=live_root
	root.add_child(host)
	await process_frame
	if host.desk==null:
		check(false,"original host opened the desk")
		quit(1)
		return
	var launch := {"kind":"launch","run_id":"base-journey","seed":59,"archetype":"counter",
		"selection":{},"insured":"","threat":1}
	var original := bytes_in(live_root)
	var lock_label: Label = host.desk._list.get_node_or_null("ThreatAvailability")
	check(lock_label!=null and lock_label.text.contains("закрой первый разлом") and not host.desk._buttons.has("threat_toggle"),"Hub shows early lock without blocking light launch")
	check(host.session.dispatch(launch).get("error")=="first_contract_not_cleared","live tier 1 request locked before victory")
	var fake := launch.duplicate(true)
	fake.threat_stamp={"policy":T.VERSION,"tier":1}
	check(host.session.dispatch(fake).get("error")=="unexpected_threat_stamp","caller cannot inject internal tier")
	fake=launch.duplicate(true)
	fake.threat="1"
	check(host.session.dispatch(fake).get("error")=="invalid_requested_threat","string/forged tier rejected")
	check(bytes_in(live_root)==original,"locked attempts never modify either journal")

	launch.threat=0
	var started: Dictionary = host.session.dispatch(launch)
	check(started.ok and started.threat==0 and started.loadout.equipped.is_empty(),"base launch with no gear")
	check(not last_launch(live_root).has("threat") and not last_launch(live_root).has("threat_stamp"),"base launch serializes exact old command shape")
	var original_launch := bytes_in(live_root)
	var alias := launch.duplicate()
	alias.erase("threat")
	check(host.session.dispatch(alias).get("retry",false) and bytes_in(live_root)==original_launch,"explicit zero and omitted zero are one retry identity")
	var base := through_elite(started)
	if base.is_empty():
		quit(1)
		return
	check(base.threat==0 and base.ticket.size()==5 and not base.ticket.has("threat"),"base boss still uses old ticket")
	var base_frames := winning_frames("quarry_boss",0)
	var base_windows := attack_windows(0,base_frames)
	var base_result := finish_standard_battle()
	if not base_result.ok:
		quit(1)
		return
	check(base_result.outcome=="boss_victory","first actual boss cleared")
	click("camp")
	lock_label=host.desk._list.get_node_or_null("ThreatAvailability")
	check(lock_label!=null and lock_label.text.contains("0, нужно не менее 5"),"Hub reports exact missing equipment rating")
	var empties := {"kind":"launch","run_id":"empty-tier-one","seed":59,"archetype":"counter","selection":{},"insured":"","threat":1}
	original = bytes_in(live_root)
	check(host.session.dispatch(empties).get("error")=="equipped_rating_too_low" and bytes_in(live_root)==original,"boss alone does not grant tier 1 with empty loadout")

	var trophy: Dictionary = base_result.owned.values()[0]
	var slot := "main_hand" if trophy.base_id=="trail_staff" else "relic_1"
	click("gear")
	click("slot_"+slot)
	click("equip_"+str(trophy.instance_id))
	if host.desk._buttons.has("slot_back"):
		click("slot_back")
	click("gear_back")
	check(host.desk._buttons.has("threat_toggle") and host.desk._selected_threat==0,"own trophy opens voluntary switch; no automatic opt-in")
	original=bytes_in(live_root)
	click("threat_toggle")
	check(host.desk._selected_threat==1 and bytes_in(live_root)==original,"switch is local and reversible, not a launch")
	check(host.desk._buttons.launch.text.contains("угроза 0") and host.desk._buttons.launch_geared.text.contains("угроза 1"),"live buttons clearly label both choices")
	click("launch_geared")
	started=host.session.view()
	check(started.threat==1 and started.loadout.rating>=5 and started.loadout.equipped[slot].instance_id==trophy.instance_id,"Hub sends tier 1, Coordinator seals actual owned loadout")
	var sealed := last_launch(live_root)
	check(not sealed.has("threat") and sealed.get("threat_stamp")=={"policy":T.VERSION,"tier":1},"one normalized versioned stamp in persisted intent")
	var retried := sealed.duplicate(true)
	retried.erase("threat_stamp")
	retried.erase("boss_rules")
	retried.threat=1
	original=bytes_in(live_root)
	check(host.session.dispatch(retried).get("retry",false),"exact launch retry succeeds with same heads")
	var changed := retried.duplicate(true)
	changed.threat=0
	check(not host.session.dispatch(changed).ok and bytes_in(live_root)==original,"cannot mix tiers under one run id")
	var boss := through_elite(started)
	if boss.is_empty():
		quit(1)
		return
	var token: Dictionary = boss.ticket
	check(boss.threat==1 and token.get("threat")==1 and token.challenge!=base.ticket.challenge,"higher tier reaches real boss ticket")
	var wrong: Dictionary = token.duplicate()
	wrong.erase("threat")
	host._open_duel(wrong)
	check(host.active_duel==null,"host rejects dropped tier before opening Arena")
	wrong=token.duplicate()
	wrong.challenge="f".repeat(64)
	host._open_duel(wrong)
	check(host.active_duel==null,"host rejects foreign challenge")
	var malformed: Control = Arena.instantiate()
	check(not malformed.begin_challenge({}),"Duel rejects absent ticket")
	wrong=token.duplicate()
	wrong.threat=1.0
	check(not malformed.begin_challenge(wrong),"Duel rejects non-integer tier")
	wrong=token.duplicate()
	wrong.encounter="quarry_elite"
	check(not malformed.begin_challenge(wrong),"Duel refuses boss tier in standard encounter")
	malformed.free()
	click("fight")
	var duel: Control = host.active_duel
	if duel==null:
		check(false,"live Duel accepted normalized tier")
		quit(1)
		return
	duel.set_physics_process(false)
	check(duel.snapshot.threat==1 and duel.snapshot.hp==12,"actual Duel uses tier 1 but not proposed HP bonus")
	for i in range(120):
		if duel.snapshot.phase=="warning": break
		duel.advance_seconds(1.0/60)
	check(C.hazard(duel.snapshot).get("shape")=="strip","opened Duel really shows first crosscut instead of disk")
	var higher_frames := winning_frames("quarry_boss",1)
	var higher_windows := attack_windows(1,higher_frames)
	var base_attacks: Array = base_windows.warnings
	var higher_attacks: Array = higher_windows.warnings
	check(base_windows.terminal=="victory" and higher_windows.terminal=="victory" and not higher_attacks.is_empty(),"deterministic Core paths for both tiers")
	var higher_second := false
	for hit in higher_attacks:
		if hit.phase==1 and hit.shape=="strip" and not hit.lunge: higher_second=true
	check(higher_second and base_attacks[0].shape=="disk" and higher_attacks[0].shape=="strip","tier 1 swaps opening pattern and follows lunge with a crosscut")
	for hit in higher_attacks:
		var compared := false
		for other in base_attacks:
			if hit.shape==other.shape and hit.lunge==other.lunge:
				compared=true
				check(hit.warning==other.warning and hit.active==other.active,"same attack preserves visible timing")
				break
		check(compared,"every new sequence attack already has a baseline timing contract")
	original=bytes_in(live_root)
	check(not host.session.dispatch({"kind":"battle","run_id":token.run_id,"node":token.node,"challenge":base.ticket.challenge,"frames":higher_frames}).ok,"old route/tier challenge cannot submit")
	check(not host.session.dispatch({"kind":"battle","run_id":token.run_id,"node":token.node,"challenge":token.challenge,"frames":[]}).ok,"empty replay cannot submit")
	check(not host.session.dispatch({"kind":"battle","run_id":token.run_id,"node":token.node,"challenge":token.challenge,"frames":base_frames}).ok,"old tier inputs are not a valid new-tier terminal recording for this fixture")
	check(bytes_in(live_root)==original,"invalid replays leave journal and Meta untouched")
	# The live Duel already published its opening warning. Continue from that
	# saved prefix; a synthetic complete transcript cannot replace those ticks.
	var progress: Dictionary = host.session.resume_battle(token)
	check(progress.ok and progress.state==duel.snapshot,"actual Arena prefix is durable")
	var remainder: Array = winning_frames_from("quarry_boss",progress.state)
	check(not remainder.is_empty(),"guard/riposte continuation from the live warning")
	var recorded := true
	for frame in remainder:
		if not host.session.record_battle_frame(frame,token).ok:
			recorded=false
			break
	check(recorded,"all later frames accepted under the same authoritative ticket")
	var accepted := {"kind":"battle","run_id":token.run_id,"node":token.node,"challenge":token.challenge,"frames":progress.frames+remainder}
	host._on_terminal(accepted,duel)
	check(host.last_submission.get("ok",false) and host.session.view().outcome=="boss_victory","real high-tier replay settles through Host -> Desk -> Coordinator")
	var terminal := bytes_in(live_root)
	var restored := Co.new()
	var reloaded := restored.open_session(live_root,raw,"local_player")
	check(reloaded.ok and reloaded.threat==1 and reloaded.outcome=="boss_victory","reopen replays preserved tier after victory")
	check(restored.dispatch(accepted).get("retry",false) and bytes_in(live_root)==terminal,"terminal and launch receipts not duplicated after reopen")
	check(not restored.dispatch(changed).ok and bytes_in(live_root)==terminal,"same run ID cannot select another tier after terminal restart")
	print("LIVE THREAT: %d checks, %d failures" % [checks,failures])
	quit(0 if failures==0 else 1)
