extends SceneTree

const Host := preload("res://ui/expedition_host/host.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const Co := preload("res://core/expedition/coordinator.gd")
const Catalog := preload("res://core/items/item_resource.gd")
const Progress := preload("res://core/expedition/battle_progress.gd")
var raw: Dictionary
var failures := 0

func expect(value: bool, label: String) -> void:
	if not value:
		failures+=1
		printerr("FAIL Battle Resume: ",label)

func input_for(state: Dictionary, guard := false) -> Dictionary:
	var bits := 0
	var tick: int=state.tick+1
	if guard and state.phase=="warning" and tick==C.hazard(state).from_tick:
		bits=C.GUARD
	return {"tick":tick,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":bits}

func prefix(to_terminal := false) -> Dictionary:
	var state := C.initial_state("counter","fixture")
	var result := []
	while state.outcome=="running" and (to_terminal or state.hp==12):
		var frame := input_for(state)
		result.append(frame)
		state=C.step(state,frame).state
	return {"frames":result,"state":state}

func begin(dir: String) -> Co:
	var c := Co.new()
	expect(c.open_session(dir,raw,"local_player").ok,"open fresh")
	var v := c.dispatch({"kind":"launch","run_id":"resume-proof","seed":59,"archetype":"counter","selection":{},"insured":""})
	expect(v.ok,"launch")
	v=c.dispatch({"kind":"enter","run_id":v.run_id,"from":v.node,"to":v.choices[0].id})
	expect(v.ok and v.phase=="battle","route to fixture")
	return c

func claim(c: Co, ticket: Dictionary, frames: Array) -> Dictionary:
	return c.dispatch({"kind":"battle","run_id":ticket.run_id,"node":ticket.node,"challenge":ticket.challenge,"frames":frames})

func measure(c: Co, ticket: Dictionary) -> void:
	var state := C.initial_state(ticket.origin,ticket.encounter)
	var samples := PackedInt64Array()
	var above_budget := 0
	var period := 1000000.0/60.0
	for i in range(240):
		var frame := input_for(state,true)
		var before := Time.get_ticks_usec()
		var res := c.record_battle_frame(frame,ticket)
		var elapsed := Time.get_ticks_usec()-before
		expect(res.ok,"timed authoritative tick")
		if not res.ok: break
		samples.append(elapsed)
		above_budget+=int(elapsed>=period)
		state=C.step(state,frame).state
		if state.outcome!="running": break
		OS.delay_usec(maxi(0,roundi(period)-elapsed))
	expect(samples.size()==240,"240 real-paced ticks measured")
	if not samples.is_empty():
		samples.sort()
		print("BATTLE JOURNAL TIMING samples=%d p50_us=%d p95_us=%d p99_us=%d max_us=%d over_16_7ms=%d" % [
			samples.size(), samples[ceili(samples.size()*.50)-1], samples[ceili(samples.size()*.95)-1],
			samples[ceili(samples.size()*.99)-1], samples[samples.size()-1], above_budget])

func _initialize() -> void:
	call_deferred("_exercise")

func _exercise() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2: quit(2); return
	var dir: String=args[0]
	var mode: String=args[1]
	raw=Catalog.copy_v1()
	var wounded := prefix()
	expect(wounded.state.hp < 12 and wounded.state.outcome=="running","fixture reaches a known damaged nonterminal state")
	if mode in ["prepare","prepare_clean","during_partial","during_flush","terminal_pending","measure"]:
		var c := begin(dir)
		var ticket := c.challenge_ticket()
		expect(c.resume_battle(ticket).ok,"authoritative arena open")
		if mode=="measure":
			measure(c,ticket)
		else:
			var plan: Dictionary = prefix(true) if mode=="terminal_pending" else wounded
			for frame in plan.frames:
				expect(c.record_battle_frame(frame,ticket).ok,"persist exact known prefix")
			if mode in ["during_partial","during_flush"]:
				var cut := "battle_partial" if mode=="during_partial" else "battle_flushed"
				c._phase_for_test=func(phase: String, _target: String) -> bool:
					if phase==cut:
						print("CUT ",phase)
						OS.kill(OS.get_process_id())
					return false
				c.record_battle_frame(input_for(wounded.state),ticket)
				expect(false,"test process should have died before acknowledgement")
			elif mode in ["prepare","terminal_pending"]:
				print("CUT BETWEEN TICKS ",mode)
				OS.kill(OS.get_process_id())
	else:
		var c:=Co.new()
		var opened := c.open_session(dir,raw,"local_player")
		if mode=="locked":
			expect(opened.get("error")=="route_locked","no automatic lock stealing")
		elif mode=="missing":
			expect(opened.get("error")=="battle_progress_missing","missing opened journal does not reset resources")
		else:
			expect(opened.ok and opened.phase=="battle" and opened.battle_resumable,"certified active attempt")
			var ticket := c.challenge_ticket()
			var r := c.resume_battle(ticket)
			if mode=="corrupt":
				expect(r.get("error")=="battle_progress_checksum","whole bad record is not discarded as torn suffix")
				expect(c.view().outcome.is_empty() and not claim(c,ticket,prefix(true).frames).ok,"cannot force false death through corrupt transcript")
			elif mode=="terminal_restore":
				expect(r.ok and r.state.outcome=="death","unsettled terminal frame persisted")
				var counterfeit: Array=r.frames.duplicate(true)
				counterfeit[0].aim_x=-1 # Valid input shape, but it was not played.
				expect(claim(c,ticket,counterfeit).get("error")=="battle_progress_mismatch","terminal proof must match all durable inputs")
				var host:=Host.new()
				host.data_dir_override=dir
				root.add_child(host)
				host.desk.request_combat()
				await process_frame
				await process_frame
				expect(host.session.view().outcome=="dead" and host.last_submission.ok,"real Host auto-settles terminal restart once")
				expect(claim(host.session,ticket,r.frames).get("retry",false),"terminal retry returns durable receipt without repeats")
			else:
				var reference: Dictionary=wounded.state
				var expected_frames: Array=wounded.frames.duplicate(true)
				if mode=="resumed_flushed":
					var flushed := input_for(reference)
					expected_frames.append(flushed)
					reference=C.step(reference,flushed).state
				expect(r.ok and r.state==reference and r.frames==expected_frames,"exact HP, ticks and route-owned prefix recovered")
				expect(not claim(c,ticket,[]).ok,"empty replay cannot overwrite active progress")
				expect(not claim(c,ticket,prefix(true).frames).ok,"even legal terminal replay cannot skip unsaved frames")
				var host:=Host.new()
				host.data_dir_override=dir
				root.add_child(host)
				host.desk.request_combat()
				var duel: Control=host.active_duel
				if duel==null:
					expect(false,"actual Duel resumed")
				else:
					duel.set_physics_process(false)
					expect(duel.snapshot==reference and duel.player_hp.value==reference.hp,"actual rendered resource starts at confirmed HP")
					if mode=="resume_clean":
						expect(duel.advance_seconds(1.0/60)==1,"one subsequent tick accepted in clean-restart probe")
						var resumed: Dictionary=c.resume_battle(ticket)
						expect(resumed.ok and resumed.state==duel.snapshot and resumed.frames.size()==expected_frames.size()+1,
							"clean-restart increments the exact persisted state")
						if failures==0: print("BATTLE RESUME PASS ",mode)
						quit(0 if failures==0 else 1)
						return
					var other:=Co.new()
					expect(other.open_session(dir,raw,"local_player").ok and other.resume_battle(ticket).ok,"other writer read same head")
					# Inject failure in token append. The Duel cannot first publish
					# r.state or advance its tick and then try to persist.
					host.session._phase_for_test=func(phase: String, _target: String) -> bool: return phase=="battle_partial"
					expect(duel.advance_seconds(1.0/60)==0 and duel.snapshot==reference and host.active_duel==null,"write failure closes arena without applying visual hit, tick, or defeat")
					expect(not host.desk._notice.is_empty() and host.session.view().outcome.is_empty(),"player sees error and route remains in battle")
					host.session._phase_for_test=Callable()
					host.desk.request_combat()
					duel=host.active_duel
					if duel==null:
						expect(false,"retry after torn write must reopen")
					else:
						duel.set_physics_process(false)
						expect(duel.snapshot==reference,"torn unsurfaced frame doesn't advance restored progress")
						expect(duel.advance_seconds(1.0/60)==1,"retry accepts one durable subsequent tick")
						expect(not other.record_battle_frame(input_for(reference),ticket).ok,"stale simultaneous head cannot replace tick")
						var resumed: Dictionary=c.resume_battle(ticket)
						expect(resumed.ok and resumed.state==duel.snapshot and resumed.frames.size()==expected_frames.size()+1,"visible state equals authoritative state after next accepted tick")
	if failures==0:
		print("BATTLE RESUME PASS ",mode)
	quit(0 if failures==0 else 1)
