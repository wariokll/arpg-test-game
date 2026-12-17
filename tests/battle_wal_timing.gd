extends SceneTree
## Opt-in diagnostic. Does not instrument or alter the production writer.
const Co := preload("res://core/expedition/coordinator.gd")
const Store := preload("res://core/meta/checkpoint_store.gd")
const P := preload("res://core/expedition/battle_progress.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const Catalog := preload("res://core/items/item_resource.gd")
const STAGES := ["ticket","root","mkdir_lock","route_tip_guard_sha","progress_lookup","core_validate",
	"open_and_tail","frame_encode_sha","write","flush","readback","close","unlock","cache"]
const PERIOD := 1000000.0 / 60.0
const WARM := 60
var samples: Array = []

func frame_for(state: Dictionary) -> Dictionary:
	var tick: int = state.tick+1
	var guard: bool = state.phase=="warning" and tick==C.hazard(state).from_tick
	return {"tick":tick,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":C.GUARD if guard else 0}

# Deliberate mirror of Co.record_battle_frame and Progress.append. Keep fast
# path order and real filesystem calls; no helper is monkey-patched.
# Compare the completed file against the authoritative read/replay, and time
# untouched Co in a separately paced process to catch mirror overhead.
func timed_record(co: Co, frame: Dictionary, ticket: Dictionary) -> Dictionary:
	var t := Time.get_ticks_usec()
	var marks: Array[int] = [t]
	if not co._battle.get("ok",false) or not co._typed_equal(co.challenge_ticket(),ticket):
		return {}
	marks.append(Time.get_ticks_usec())
	var d := Store._root(co._root)
	marks.append(Time.get_ticks_usec())
	if d==null or d.make_dir("route.lock")!=OK: return {}
	marks.append(Time.get_ticks_usec())
	var te := co._entry(co._route_seq+1,"event")
	var tn := co._entry(co._route_seq+1,"tip")
	var last := co._entry(co._route_seq,"tip")
	if d.file_exists(te) or d.file_exists(tn) or d.is_link(te) or d.is_link(tn) or d.file_exists("route.pending") or d.is_link(last) \
			or not d.file_exists(last) or FileAccess.get_sha256(co._root.path_join(last))!=co._tip_file_sha:
		return {}
	marks.append(Time.get_ticks_usec())
	if not P.exists(d,ticket): return {}
	marks.append(Time.get_ticks_usec())
	var state := C.step(co._battle.state,frame)
	if not state.ok: return {}
	marks.append(Time.get_ticks_usec())
	var pos: int = co._battle.frames.size()*P.ROW
	var path := P._dir(d).get_current_dir().path_join(P._name(ticket))
	var file := FileAccess.open(path,FileAccess.READ_WRITE)
	if file==null or file.get_length()!=pos: return {}
	if pos>0:
		file.seek(pos-P.HASH)
		if file.get_buffer(P.HASH)!=co._battle.chain: return {}
	file.seek(pos)
	marks.append(Time.get_ticks_usec())
	var payload := P._encode(frame)
	var rolling := P._sha(co._battle.chain+payload)
	var row := payload+rolling
	marks.append(Time.get_ticks_usec())
	file.store_buffer(row)
	marks.append(Time.get_ticks_usec())
	file.flush()
	if file.get_error()!=OK: return {}
	marks.append(Time.get_ticks_usec())
	file.seek(pos)
	if file.get_buffer(P.ROW)!=row or file.get_length()!=pos+P.ROW: return {}
	marks.append(Time.get_ticks_usec())
	file.close()
	marks.append(Time.get_ticks_usec())
	if d.remove("route.lock")!=OK: return {}
	marks.append(Time.get_ticks_usec())
	co._battle.frames.append(frame.duplicate(true))
	co._battle.state=state.state
	co._battle.chain=rolling
	marks.append(Time.get_ticks_usec())
	var per := {}
	for i in STAGES.size():
		per[STAGES[i]]=marks[i+1]-marks[i]
	return per

func stats(values: Array) -> Dictionary:
	var ordered := values.duplicate()
	ordered.sort()
	return {"p50":ordered[ceili(ordered.size()*.50)-1],"p95":ordered[ceili(ordered.size()*.95)-1],
		"p99":ordered[ceili(ordered.size()*.99)-1],"max":ordered.back()}

func fail(why: String) -> void:
	printerr("WAL DIAGNOSTIC FAILED: ",why)
	quit(1)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=4 or args[1] not in ["real","mirror"] or not args[2].is_valid_int() or not args[3].is_absolute_path():
		fail("usage: -- private_absolute_profile real|mirror measured_samples output_jsonl")
		return
	var count: int=int(args[2])
	if count<120 or count+WARM>=C.MAX_TICK:
		fail("sample count beyond safe bound")
		return
	var co := Co.new()
	var raw := Catalog.copy_v1()
	var opened := co.open_session(args[0],raw,"bench")
	if not opened.ok:
		fail("open profile "+str(opened))
		return
	var v := co.dispatch({"kind":"launch","run_id":"paced","seed":59,"archetype":"counter","selection":{},"insured":""})
	if not v.ok:
		fail("launch "+str(v))
		return
	v=co.dispatch({"kind":"enter","run_id":v.run_id,"from":v.node,"to":v.choices[0].id})
	if not v.ok:
		fail("enter "+str(v))
		return
	var ticket := co.challenge_ticket()
	var setup := co.resume_battle(ticket)
	if not setup.ok:
		fail("resume "+str(setup))
		return
	var frames := []
	var state: Dictionary=setup.state
	var start := Time.get_ticks_usec()
	for i in range(count+WARM):
		var expected := start+roundi(i*PERIOD)
		OS.delay_usec(maxi(0,expected-Time.get_ticks_usec()))
		var frame := frame_for(state)
		var before := Time.get_ticks_usec()
		var per := {}
		if args[1]=="real":
			var result := co.record_battle_frame(frame,ticket)
			if not result.ok:
				fail("production tick "+str(result))
				return
		else:
			per=timed_record(co,frame,ticket)
			if per.is_empty():
				fail("mirror tick")
				return
		var elapsed := Time.get_ticks_usec()-before
		state=co._battle.state
		if state.outcome!="running":
			fail("fixture ended early")
			return
		frames.append(frame)
		if i>=WARM:
			var accounted := 0
			for n in per.values(): accounted+=n
			if args[1]=="mirror": per.remainder=elapsed-accounted
			samples.append({"tick":state.tick,"commit_total":elapsed,"wake_late":maxi(0,before-expected),"stages":per})
	var re := co.resume_battle(ticket)
	if not re.ok or re.frames!=frames or re.state!=state:
		fail("journal did not replay the exact timed input prefix")
		return
	var file := FileAccess.open(args[3],FileAccess.WRITE)
	if file==null:
		fail("open JSONL output")
		return
	for sample in samples:
		file.store_line(JSON.stringify(sample))
	file.close()
	for key in ["commit_total","wake_late"]:
		var vals := []
		for row in samples: vals.append(row[key])
		print(args[1]," ",key," usec ",JSON.stringify(stats(vals)))
	if args[1]=="mirror":
		for key in STAGES+["remainder"]:
			var vals := []
			for row in samples: vals.append(row.stages[key])
			print(args[1]," ",key," usec ",JSON.stringify(stats(vals)))
	print("WAL DIAGNOSTIC PASS samples=",samples.size()," warm=",WARM," over_tick_budget=",samples.filter(func(row): return row.commit_total>=PERIOD).size())
	quit()
