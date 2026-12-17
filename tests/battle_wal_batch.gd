extends SceneTree
## Scratch-only candidate batching experiment; never loaded by the shipped game.
const C := preload("res://core/combat/fixture_combat.gd")
const Co := preload("res://core/expedition/coordinator.gd")
const P := preload("res://core/expedition/battle_progress.gd")
const Store := preload("res://core/meta/checkpoint_store.gd")
const Catalog := preload("res://core/items/item_resource.gd")
const PERIOD := 1000000.0/60.0
const WARM := 60
const RELEASE := [1,1,1,1,2,1,1,1,1,1,4,1,1,1,1,2]
const PREFIX := 24

func _error(reason: String) -> Dictionary:
	return {"ok":false,"error":reason}

func _input_at(state: Dictionary) -> Dictionary:
	var next_tick: int=state.tick+1
	var guard: bool=state.phase=="warning" and next_tick==C.hazard(state).from_tick
	return {"tick":next_tick,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,
		"action_bits":C.GUARD if guard else 0}

func _fixture(count: int) -> Dictionary:
	var s:=C.initial_state("counter","fixture")
	var all_frames: Array=[]
	var states: Array=[]
	for i in count:
		var frame:=_input_at(s)
		var step:=C.step(s,frame)
		if not step.ok or step.state.outcome!="running": return {}
		all_frames.append(frame)
		s=step.state
		states.append(s)
	return {"frames":all_frames,"states":states}

func _new_session(co: Co, dir: String) -> Dictionary:
	var v:=co.open_session(dir,Catalog.copy_v1(),"batch_diag")
	if not v.ok: return v
	v=co.dispatch({"kind":"launch","run_id":"paced","seed":59,"archetype":"counter","selection":{},"insured":""})
	if not v.ok: return v
	v=co.dispatch({"kind":"enter","run_id":v.run_id,"from":v.node,"to":v.choices[0].id})
	return co.resume_battle(co.challenge_ticket()) if v.ok else v

func _record_batch(co: Co, ticket: Dictionary, due_frames: Array, fault := "") -> Dictionary:
	if due_frames.is_empty() or due_frames.size()>4 or not co._battle.get("ok",false) or not co._typed_equal(co.challenge_ticket(),ticket):
		return _error("batch_shape")
	var dir:=Store._root(co._root)
	if dir==null or dir.make_dir("route.lock")!=OK: return _error("route_locked")
	var result:=_write_locked(co,dir,ticket,due_frames,fault)
	if dir.remove("route.lock")!=OK: return _error("unlock_unconfirmed")
	if not result.ok: return result
	# ONLY here is the new committed state and each prior shadow snapshot
	# returned for publication. Neither validation nor flush alone is an ACK.
	for frame in due_frames: co._battle.frames.append(frame.duplicate(true))
	co._battle.state=result.states.back()
	co._battle.chain=result.chain
	return result

func _write_locked(co: Co, dir: DirAccess, ticket: Dictionary, due_frames: Array, fault: String) -> Dictionary:
	var next_event:=co._entry(co._route_seq+1,"event")
	var next_tip:=co._entry(co._route_seq+1,"tip")
	var last_tip:=co._entry(co._route_seq,"tip")
	if dir.file_exists(next_event) or dir.file_exists(next_tip) or dir.is_link(next_event) \
			or dir.is_link(next_tip) or dir.file_exists("route.pending") or dir.is_link(last_tip) \
			or not dir.file_exists(last_tip) or FileAccess.get_sha256(co._root.path_join(last_tip))!=co._tip_file_sha:
		return _error("stale_route")
	if not P.exists(dir,ticket): return _error("missing_sidecar")

	var proposed: Dictionary=co._battle.state
	var states: Array=[]
	var chain: PackedByteArray=co._battle.chain
	var rows:=PackedByteArray()
	for frame in due_frames:
		var step:=C.step(proposed,frame)
		if not step.ok: return _error("invalid_shadow_frame")
		proposed=step.state
		states.append(proposed)
		var payload:=P._encode(frame)
		chain=P._sha(chain+payload)
		rows.append_array(payload+chain)
	var pos: int=co._battle.frames.size()*P.ROW
	var path:=P._dir(dir).get_current_dir().path_join(P._name(ticket))
	var f:=FileAccess.open(path,FileAccess.READ_WRITE)
	if f==null or f.get_length()<pos or f.get_length()>=pos+P.ROW: return _error("stale_frames")
	if pos>0:
		f.seek(pos-P.HASH)
		if f.get_buffer(P.HASH)!=co._battle.chain: return _error("stale_tail")
	if f.get_length()!=pos and f.resize(pos)!=OK: return _error("invalid_fraction")
	f.seek(pos)
	if fault=="partial":
		# One complete row (cap 2) or two (cap 4), then half of the next row.
		@warning_ignore("integer_division")
		var cut:=due_frames.size()/2*P.ROW+P.ROW/2
		f.store_buffer(rows.slice(0,cut))
		f.flush()
		print("BATCH CUT partial bytes=",cut)
		OS.kill(OS.get_process_id())
		return _error("kill_failed")
	if fault=="mismatch":
		var damaged:=rows.duplicate()
		damaged[damaged.size()-1]=damaged[damaged.size()-1]^1
		f.store_buffer(damaged)
	else:
		f.store_buffer(rows)
	f.flush()
	if f.get_error()!=OK: return _error("write_failed")
	if fault=="flushed":
		print("BATCH CUT before-readback")
		OS.kill(OS.get_process_id())
		return _error("kill_failed")
	f.seek(pos)
	if f.get_buffer(rows.size())!=rows or f.get_length()!=pos+rows.size(): return _error("readback_failed")
	f.close()
	return {"ok":true,"states":states,"chain":chain}

func _fail(reason: String) -> void:
	printerr("WAL BATCH FAILED: ",reason)
	quit(1)

func _timing(dir: String, cap: int, n: int, to: String, ordinary: bool) -> void:
	var model:=_fixture(n+WARM)
	var co:=Co.new()
	var setup:=_new_session(co,dir)
	if model.is_empty() or not setup.ok:
		_fail("setup "+str(setup))
		return
	var ticket:=co.challenge_ticket()
	var data: Array=[]
	var first_start := Time.get_ticks_usec()
	var cursor:=0
	var callback:=0
	while cursor<n+WARM:
		# Fixed release trace across caps: chunks are already due because this
		# *synthetic* callback was delayed. Ordinary callbacks never wait to fill.
		var stage_limit:=WARM if cursor<WARM else n+WARM
		var due_count:=mini(1 if ordinary else RELEASE[callback%RELEASE.size()],stage_limit-cursor)
		var due_last:=cursor+due_count-1
		var ready:=first_start+roundi(due_last*PERIOD)
		OS.delay_usec(maxi(0,ready-Time.get_ticks_usec()))
		if Time.get_ticks_usec()<ready:
			_fail("attempted to ACK a future tick")
			return
		var remaining:=due_count
		while remaining>0:
			var size:=mini(cap,remaining)
			if ordinary and size!=1:
				_fail("ordinary cadence intentionally buffered")
				return
			var start:=Time.get_ticks_usec()
			var requested: Array=model.frames.slice(cursor,cursor+size)
			var result:=co.record_battle_frame(requested[0],ticket) if cap==1 else _record_batch(co,ticket,requested)
			var ack:=Time.get_ticks_usec()
			if not result.ok:
				_fail("storage "+str(result))
				return
			if co._battle.state!=model.states[cursor+size-1]:
				_fail("shadow/published state mismatch")
				return
			if cap!=1 and result.states!=model.states.slice(cursor,cursor+size):
				_fail("published intermediate snapshots mismatch")
				return
			if cursor>=WARM:
				data.append({"kind":"batch","start_tick":cursor+1,"size":size,"ready":due_count,"service_us":ack-start,
					"start_offset_us":start-first_start,"ack_offset_us":ack-first_start})
				for j in size:
					var due:=first_start+roundi((cursor+j)*PERIOD)
					if start<due:
						_fail("writer started before the input was due")
						return
					data.append({"kind":"ack","tick":cursor+j+1,"size":size,"position":j+1,
						"due_to_ack_us":ack-due,"capture_to_ack_us":ack-start,"release_to_ack_us":ack-ready,
						"ready":due_count,"callback_first":remaining==due_count and j==0})
			cursor+=size
			remaining-=size
		callback+=1
	var confirmation:=co.resume_battle(ticket)
	if not confirmation.ok or confirmation.frames!=model.frames or confirmation.state!=model.states.back():
		_fail("exact final replay")
		return
	var file:=FileAccess.open(to,FileAccess.WRITE)
	if file==null:
		_fail("output")
		return
	for row in data: file.store_line(JSON.stringify(row))
	file.close()
	print("WAL BATCH TIMING PASS cap=",cap," ordinary=",ordinary," ticks_written=",cursor)
	quit()

func _snapshot_ack(path: String, co: Co) -> void:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(str(co._battle.state.tick))
	f.flush()
	f.close()

func _crash(dir: String, mode: String, cap: int, observation: String) -> void:
	var co:=Co.new()
	var setup:=_new_session(co,dir)
	var model:=_fixture(PREFIX+cap)
	if not setup.ok or model.is_empty():
		_fail("fault setup")
		return
	var ticket:=co.challenge_ticket()
	for frame in model.frames.slice(0,PREFIX):
		if not co.record_battle_frame(frame,ticket).ok:
			_fail("fault real prefix")
			return
	_snapshot_ack(observation,co)
	if mode=="invalid" or mode=="stale":
		var candidate: Array=model.frames.slice(PREFIX)
		var tested:=co
		var durable:=PREFIX
		var expected_error: String
		if mode=="invalid":
			candidate[1]=candidate[1].duplicate(true)
			candidate[1].actor_id=2
			expected_error="invalid_shadow_frame"
		else:
			tested=Co.new()
			if not tested.open_session(dir,Catalog.copy_v1(),"batch_diag").ok or not tested.resume_battle(ticket).ok \
					or not co.record_battle_frame(candidate[0],ticket).ok:
				_fail("stale writer setup")
				return
			durable+=1
			expected_error="stale_frames"
		var blocked:=_record_batch(tested,ticket,candidate)
		var resumed:=co.resume_battle(ticket)
		if blocked.get("error")!=expected_error or not resumed.ok or resumed.frames!=model.frames.slice(0,durable) \
				or resumed.state!=model.states[durable-1] or FileAccess.get_file_as_string(observation)!=str(PREFIX):
			_fail("bad/stale input changed the authoritative prefix")
			return
		print("WAL BATCH REJECTION PASS ",mode," visible=",PREFIX," durable=",durable)
		quit()
		return
	var result:=_record_batch(co,ticket,model.frames.slice(PREFIX),mode)
	if mode=="mismatch":
		var replay:=co.resume_battle(ticket)
		if result.get("error")!="readback_failed" or replay.get("error")!="battle_progress_checksum" \
				or FileAccess.get_file_as_string(observation)!=str(PREFIX):
			_fail("readback mismatch published or allowed silent truncation")
			return
		print("WAL BATCH MISMATCH PASS cap=",cap," visible=",PREFIX)
		quit()
		return
	if not result.ok:
		_fail("fault batch failed without process stop "+str(result))
		return
	_snapshot_ack(observation,co) # test observer writes only *after* full readback and unlock
	print("BATCH CUT after-ack")
	OS.kill(OS.get_process_id())

func _verify(dir: String, fault: String, cap: int, observation: String) -> void:
	var model:=_fixture(PREFIX+cap)
	var co:=Co.new()
	var open:=co.open_session(dir,Catalog.copy_v1(),"batch_diag")
	if not open.ok:
		_fail("verification open "+str(open))
		return
	var ticket:=co.challenge_ticket()
	var r:=co.resume_battle(ticket)
	@warning_ignore("integer_division")
	var durable:=PREFIX+(cap/2 if fault=="partial" else cap)
	var seen:=PREFIX+cap if fault=="acked" else PREFIX
	var observer:=FileAccess.get_file_as_string(observation)
	if observer!=str(seen) or not r.ok or r.frames!=model.frames.slice(0,durable) or r.state!=model.states[durable-1] or durable<seen:
		_fail("crash boundary seen/durable expected %d/%d, read %s/%s" % [seen,durable,observer,str(r.get("state",{}))])
		return
	# A missing fractional row is allowed; do not overwrite any full row.
	var p:=co.record_battle_frame(_input_at(r.state),ticket)
	if not p.ok or co._battle.state.tick!=durable+1:
		_fail("continue strictly after last full row")
		return
	print("WAL BATCH FAULT PASS ",fault," cap=",cap," visible=",seen," durable=",durable)
	quit()

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<4 or not args[2].is_valid_int() or int(args[2]) not in [1,2,4]:
		_fail("usage: dir mode cap output [samples]")
		return
	var cap:=int(args[2])
	match args[1]:
		"timing","ordinary":
			var n:=int(args[4]) if args.size()==5 else 600
			if n<120 or n+WARM>=C.MAX_TICK:
				_fail("samples bound")
				return
			_timing(args[0],cap,n,args[3],args[1]=="ordinary")
		"partial","flushed","acked","mismatch","invalid","stale":
			_crash(args[0],args[1],cap,args[3])
		"verify_partial","verify_flushed","verify_acked":
			_verify(args[0],args[1].trim_prefix("verify_"),cap,args[3])
		"verify_locked":
			var co:=Co.new()
			if co.open_session(args[0],Catalog.copy_v1(),"batch_diag").get("error")!="route_locked":
				_fail("orphaned lock was incorrectly stolen")
				return
			print("WAL BATCH LOCK PASS")
			quit()
		_:
			_fail("unknown mode")
