extends RefCounted
## Single profile, local trusted private directory. Route log is the authority; the
## existing Meta checkpoint store is a verified projection, never a second truth.
const A = preload("res://core/expedition/authority.gd")
const S = preload("res://core/expedition/signature_policy.gd")
const M = preload("res://core/meta/expedition.gd")
const T = preload("res://core/meta/threat_policy.gd")
const Progress = preload("res://core/expedition/battle_progress.gd")
const Store = preload("res://core/meta/checkpoint_store.gd")
const Catalog = preload("res://core/items/item_catalog.gd")
const WardStudy := preload("res://training/ward_v1_trial/ward_kernel.gd")
const FORMAT := "expedition_journal_v2"
const MAX_EVENT := 4 * 1024 * 1024
const MAX_RECORDS := 4096
var _root := ""
var _ward_study:=false
var _raw := {}
var _profile_id := ""
var _starting := []
var _state := {}
var _battle := {}
var _route_seq := 0
var _tip_file_sha := ""
# Non-production fault injection; never accepts a UI command or declares a win.
var _stop_after_event_for_test := false
var _stop_mid_boss_for_test := false
var _phase_for_test := Callable()

func _bad(reason: String) -> Dictionary:
	return {"ok":false,"error":reason}

func open_session(dir:String,item_catalog:Dictionary,profile_id:String,starting_items:Array=[],ward_study:=false)->Dictionary:
	_state={}
	_battle={}
	if (ward_study and (not WardStudy.profile_id_valid(profile_id) or not starting_items.is_empty()
		or dir.simplify_path().get_file()!=profile_id)):
		return _bad("ward_study_new_profile_required")
	if Store._root(dir)==null: return _bad("private_directory_required")
	if not Catalog.prepare(item_catalog).ok: return _bad("invalid_catalog")
	if not M.new_pair(item_catalog,profile_id,starting_items).ok: return _bad("invalid_genesis")
	_root=dir
	_ward_study=ward_study
	_raw=item_catalog.duplicate(true)
	_profile_id=profile_id
	_starting=starting_items.duplicate(true)
	return _locked({},true)

func view() -> Dictionary:
	return _bad("not_open") if _state.is_empty() else A.view(_state)

func threat_preview(selection: Dictionary) -> Dictionary:
	if _state.is_empty(): return _bad("not_open")
	return T.from_verified_state(_raw,_state,selection,1)

func challenge_ticket() -> Dictionary:
	return {} if _state.is_empty() else A.ticket(_state)

func resume_battle(ticket: Dictionary) -> Dictionary:
	if _state.is_empty() or ticket.is_empty() or not _typed_equal(challenge_ticket(),ticket):
		return _bad("wrong_challenge")
	_battle={}
	var command := {"kind":"battle_open","run_id":ticket.run_id,"node":ticket.node,"challenge":ticket.challenge}
	var opened := _locked(command,false)
	if not opened.ok: return opened
	if not _typed_equal(challenge_ticket(),ticket):
		return _bad("wrong_challenge")
	var d := Store._root(_root)
	if d == null: return _bad("private_directory_required")
	_battle = Progress.read(d,ticket)
	if not _battle.ok: return _battle.duplicate(true)
	return {"ok":true,"frames":_battle.frames.duplicate(true),"state":_battle.state.duplicate(true)}

func record_battle_frame(frame: Dictionary, ticket: Dictionary) -> Dictionary:
	if not _battle.get("ok",false) or not _typed_equal(challenge_ticket(),ticket):
		return _bad("wrong_challenge")
	var d := Store._root(_root)
	if d == null or d.make_dir("route.lock") != OK: return _bad("route_locked")
	var next_event := _entry(_route_seq+1,"event")
	var next_tip := _entry(_route_seq+1,"tip")
	var last_tip := _entry(_route_seq,"tip")
	var result := _bad("battle_route_stale")
	if not d.file_exists(next_event) and not d.file_exists(next_tip) and not d.is_link(next_event) \
			and not d.is_link(next_tip) and not d.file_exists("route.pending") and not d.is_link(last_tip) \
			and d.file_exists(last_tip) and FileAccess.get_sha256(_root.path_join(last_tip)) == _tip_file_sha:
		result = Progress.append(d,ticket,_battle,frame,_phase_for_test)
	if d.remove("route.lock") != OK:
		result = _bad("route_unlock_unconfirmed")
	if not result.ok:
		_battle={}
		return result
	_battle.frames.append(frame.duplicate(true))
	_battle.state=result.state
	_battle.chain=result.chain
	return {"ok":true}

func dispatch(command: Dictionary) -> Dictionary:
	if _state.is_empty(): return _bad("not_open")
	if command.get("kind") == "battle_open": return _bad("internal_battle_open")
	if command.has("boss_rules"): return _bad("unexpected_boss_rules")
	if command.has("threat_stamp"): return _bad("unexpected_threat_stamp")
	if command.has(S.STAMP_KEY): return _bad("unexpected_signature_stamp")
	if command.has(WardStudy.STAMP_KEY): return _bad("unexpected_ward_study_stamp")
	if command.has("threat") and (command.get("kind") != "launch" or T.normalize(command.threat) < 0):
		return _bad("invalid_requested_threat")
	# Reject oversized frames before hashing or writing; snapshots are never inputs.
	if command.get("kind")=="battle" and (not command.get("frames") is Array or command.frames.size()>3600):
		return _bad("invalid_replay_size")
	if var_to_bytes(command).size()>MAX_EVENT/2: return _bad("command_too_large")
	return _locked(command.duplicate(true),false,true)

func _locked(cmd: Dictionary, opening: bool, live_dispatch: bool = false) -> Dictionary:
	var d:=Store._root(_root)
	if d==null or d.make_dir("route.lock")!=OK: return _bad("route_locked")
	_state={}
	var res:=_work(d,cmd,opening,live_dispatch)
	if d.remove("route.lock")!=OK:
		_state={}
		return _bad("route_unlock_unconfirmed")
	return res

func _read(d: DirAccess, name: String) -> Dictionary:
	if d.is_link(name): return {}
	var f:=FileAccess.open(_root.path_join(name),FileAccess.READ)
	if f==null or f.get_length()>MAX_EVENT or f.get_length()<1: return {}
	var bytes:=f.get_buffer(f.get_length())
	f.close()
	var v: Variant=bytes_to_var(bytes)
	if not v is Dictionary or v.size()!=2 or not v.get("data") is Dictionary or v.get("digest")!=A.digest(v.data) or var_to_bytes(v)!=bytes: return {}
	return v

func _fault(phase: String, target: String) -> bool:
	return _phase_for_test.is_valid() and _phase_for_test.call(phase,target)

func _write(d: DirAccess, name: String, data: Dictionary) -> bool:
	# Windows Godot may remove existing targets before rename. Both caller and
	# the namespace lock enforce absent destinations; no replace/delete path.
	if d.file_exists(name) or d.dir_exists(name) or d.is_link(name) \
			or d.file_exists("route.pending") or d.dir_exists("route.pending") or d.is_link("route.pending"):
		return false
	var bytes:=var_to_bytes({"digest":A.digest(data),"data":data})
	if bytes.size()>MAX_EVENT: return false
	var f:=FileAccess.open(_root.path_join("route.pending"),FileAccess.WRITE)
	if f==null: return false
	if _fault("opened",name):
		f.close()
		return false
	f.store_buffer(bytes)
	f.flush()
	f.close()
	if _fault("flushed",name): return false
	if not _typed_equal(_read(d,"route.pending").get("data"),data): return false
	if _fault("verified",name): return false
	if d.rename("route.pending",name)!=OK: return false
	return not _fault("renamed",name)

func _entry(seq: int, suffix: String) -> String:
	return "%06d.%s" % [seq,suffix]

func _heads(s: Dictionary) -> Array:
	return [s.profile.content_id,s.run.content_id]

func _tip(s: Dictionary, seq: int, event_digest: String) -> Dictionary:
	return {"seq":seq,"event":event_digest,"heads":_heads(s)}

func _work(d: DirAccess, cmd: Dictionary, opening: bool, live_dispatch: bool) -> Dictionary:
	var files:=d.get_files()
	var format:=WardStudy.JOURNAL if _ward_study else FORMAT
	if not d.file_exists("genesis"):
		if not opening or not files.is_empty() or d.get_directories().size()!=1 or d.is_link("genesis"): return _bad("unrecognized_directory")
		var gen:={"format":format,"adapter":A.ADAPTER,"profile_id":_profile_id,"items":_starting,"catalog":A.digest(_raw)}
		if not _write(d,"genesis",gen): return _bad("genesis_write")
	var gen:=_read(d,"genesis")
	if gen.is_empty() or gen.data.get("format")!=format or gen.data.get("adapter")!=A.ADAPTER or gen.data.get("profile_id")!=_profile_id or gen.data.get("catalog")!=A.digest(_raw) or not gen.data.get("items") is Array:
		return _bad("genesis_mismatch")
	if (_ward_study and not gen.data.items.is_empty()) or (not _starting.is_empty() and _starting!=gen.data.items): return _bad("genesis_items")
	var init:=M.new_pair(_raw,_profile_id,gen.data.items)
	if not init.ok: return _bad("invalid_genesis")
	var s:=A.blank(init)
	if _ward_study:
		# Only the already read, canonical, committed genesis can admit the
		# experience. This ID is neither a scene hint nor a caller field.
		if not A._shape(gen.data,["format","adapter","profile_id","items","catalog"]):
			return _bad("ward_study_genesis_shape")
		var binding:=WardStudy.genesis_binding(gen.data.profile_id,gen.digest)
		if binding.is_empty(): return _bad("ward_study_genesis_binding")
		s[WardStudy.ADMISSION_KEY]=binding
	for dir in d.get_directories():
		if dir not in ["ledger","route.lock",Progress.FOLDER] or d.is_link(dir): return _bad("foreign_directory")
	var events:={}
	var tips:={}
	for file in d.get_files():
		if file=="genesis": continue
		var parts:=file.split(".")
		if parts.size()!=2 or not parts[0].is_valid_int() or parts[1] not in ["event","tip"] or d.is_link(file):
			return _bad("route_chain_gap_or_pending")
		var seq:=parts[0].to_int()
		if seq<0 or seq>MAX_RECORDS or file!=_entry(seq,parts[1]):
			return _bad("route_filename")
		if parts[1]=="event":
			if seq==0: return _bad("route_filename")
			events[seq]=file
		else:
			tips[seq]=file
	if not tips.has(0):
		if not events.is_empty() or not tips.is_empty() or d.dir_exists("ledger"):
			return _bad("missing_genesis_tip")
		if not _write(d,_entry(0,"tip"),_tip(s,0,gen.digest)): return _bad("genesis_tip_unconfirmed")
		tips[0]=_entry(0,"tip")
	if not _typed_equal(_read(d,tips[0]).get("data"),_tip(s,0,gen.digest)):
		return _bad("invalid_genesis_tip")
	if not d.dir_exists("ledger"):
		if not events.is_empty() or tips.size()!=1: return _bad("missing_ledger")
		if d.make_dir("ledger")!=OK: return _bad("ledger_mkdir")
	var ops:=[]
	var by_command:={}
	var prev: String=gen.digest
	var seq:=events.size()
	var unmarked:=false
	var before_tail:=[]
	for number in range(1,seq+1):
		if not events.has(number): return _bad("route_chain_gap_or_pending")
		var event:=_read(d,events[number])
		if event.is_empty() or event.data.size()!=3 or event.data.get("prev")!=prev or not event.data.get("seq") is int or event.data.seq!=number or not event.data.get("command") is Dictionary:
			return _bad("broken_route_record")
		var saved: Dictionary=event.data.command
		var id:=A.digest(saved)
		if by_command.has(id): return _bad("repeated_journal_entry")
		var step:=_reduce_route(s,saved)
		if not step.ok: return _bad("historical_command_rejected")
		before_tail=_heads(s)
		ops.append_array(step.ops)
		s=step.state
		by_command[id]=saved
		prev=event.digest
		if tips.has(number):
			if not _typed_equal(_read(d,tips[number]).get("data"),_tip(s,number,prev)):
				return _bad("route_tip_diverged")
		elif number==seq:
			unmarked=true
		else:
			return _bad("route_tip_gap")
	# Extra tip is independent evidence of a missing event, never a valid rollback.
	if tips.size()!=seq+1-int(unmarked):
		return _bad("route_head_incomplete")
	if unmarked:
		var projection:=Store.load(_root.path_join("ledger"))
		# Projection cannot have seen the new command yet; only mark an intent
		# against the exact previous confirmed pair, not another valid prefix.
		if not projection.ok or projection.head!=before_tail:
			return _bad("unmarked_event_projection_mismatch")
		if not _write(d,_entry(seq,"tip"),_tip(s,seq,prev)): return _bad("tip_recovery_unconfirmed")
	var res:=_sync(init,ops,s,seq==0)
	if not res.ok:
		_state={}
		return res
	_state=s
	_route_seq=seq
	_tip_file_sha=FileAccess.get_sha256(_root.path_join(_entry(seq,"tip")))
	if s.phase == "battle" and s.get("open_battle","") == s.challenge and not Progress.exists(d,A.ticket(s)):
		_state={}
		return _bad("battle_progress_missing")
	if opening: return view()
	# Tier 0 (explicit or omitted) retains the exact legacy normalized command.
	# Tier 1 exists only as a server stamp and is checked in Authority against
	# replayed state. An exact retry is accepted before re-evaluation.
	var key := A.digest(cmd)
	if live_dispatch and cmd.get("kind") == "launch":
		var tier: int = cmd.get("threat",0)
		cmd.erase("threat")
		key = A.digest(cmd)
		if tier == 1 or not by_command.has(key):
			cmd["boss_rules"] = A.BOSS_RULES
			if tier == 1:
				cmd["threat_stamp"] = {"policy":T.VERSION,"tier":1}
			key = A.digest(cmd)
			if not by_command.has(key):
				# Prefer exact old canonical commands and exact already-stamped
				# retries, regardless of inventory changed since that launch.
				var proposed := cmd.duplicate(true)
				proposed[S.STAMP_KEY] = S.stamp()
				var candidate := A.digest(proposed)
				var mode:=WardStudy.choice(cmd.get("archetype"))
				if _ward_study and tier==0 and not mode.is_empty() and not by_command.has(candidate):
					var trial:=proposed.duplicate(true)
					trial[WardStudy.STAMP_KEY]=WardStudy.stamp(mode)
					var trial_key:=A.digest(trial)
					# Never recompute capability for an exact already-admitted
					# intent after its ownership/revision context has moved on.
					if by_command.has(trial_key):
						cmd=trial
						key=trial_key
					elif A.wants_signature_stamp(_raw,s,cmd) and WardStudy.eligible(s,proposed[S.STAMP_KEY],mode) and not WardStudy.earned_selection(s,cmd.get("selection"),mode).is_empty():
						cmd=trial
						key=trial_key
				if not by_command.has(key) and not cmd.has(WardStudy.STAMP_KEY) and (by_command.has(candidate) or A.wants_signature_stamp(_raw,s,cmd)):
					cmd = proposed
					key = candidate

	if by_command.has(key):
		if not _typed_equal(by_command[key],cmd): return _bad("command_digest_conflict")
		# A replayed repair never spends again or masquerades as a new repair.
		if cmd.get("kind")=="repair":
			return _bad("repair_already_applied" if s.phase=="finished" and cmd.run_id==s.graph.run_id else "repair_stale")
		res=view()
		res.retry=true
		return res
	# Reserve the terminal route event before issuing a durable live ticket.
	if seq>=MAX_RECORDS or (cmd.get("kind") == "battle_open" and seq+2 > MAX_RECORDS):
		return _bad("journal_full")
	var ward_terminal:bool=cmd.get("kind")=="battle" and s.phase=="battle" and A._ward_boss(s)
	if ward_terminal:
		var ticket:=A.ticket(s)
		if cmd.get("run_id")!=ticket.run_id or cmd.get("node")!=ticket.node or cmd.get("challenge")!=ticket.challenge:
			return _bad("wrong_challenge")
		if s.get("open_battle","")!=ticket.challenge:
			return _bad("ward_study_battle_not_open")
		# Require the exact already accepted terminal tape BEFORE proposing
		# route/result operations. No unauthenticated full-tape shortcut.
		var proved:=_verify_terminal_tape(d,ticket,cmd.get("frames"))
		if not proved.ok:return proved
	var step:=_reduce_route(s,cmd,seq+1)
	if not step.ok: return step
	if cmd.get("kind") == "battle_open" and not Progress.prepare(d,A.ticket(s)):
		return _bad("battle_progress_prepare")
	if not ward_terminal and cmd.get("kind") == "battle" and s.get("open_battle","") == s.challenge:
		var proved:=_verify_terminal_tape(d,A.ticket(s),cmd.frames)
		if not proved.ok:return proved
	_state={} # only publish a view after the required Meta checkpoint(s)
	var event:={"prev":prev,"seq":seq+1,"command":cmd}
	if not _write(d,_entry(seq+1,"event"),event): return _bad("intent_unconfirmed")
	if not _write(d,_entry(seq+1,"tip"),_tip(step.state,seq+1,A.digest(event))):
		return _bad("route_head_unconfirmed")
	if _stop_after_event_for_test: return _bad("injected_after_route_commit")
	res=_sync({"profile":s.profile,"run":s.run},step.ops,step.state,false)
	if not res.ok: return res
	_state=step.state
	_route_seq=seq+1
	_tip_file_sha=FileAccess.get_sha256(_root.path_join(_entry(seq+1,"tip")))
	res=view()
	res.retry=false
	return res

## Same pure reducer on both paths. Only a new append receives its verified index;
## historical replay is never subject to new admission policy.
func _reduce_route(prev: Dictionary, cmd: Dictionary, _append_seq := 0) -> Dictionary:
	return A.reduce(_raw,prev,cmd)

func _verify_terminal_tape(d:DirAccess,ticket:Dictionary,frames:Variant)->Dictionary:
	var persisted:=Progress.read(d,ticket)
	if not persisted.ok:return persisted
	if persisted.state.outcome=="running" or not _typed_equal(persisted.frames,frames):
		return _bad("battle_progress_mismatch")
	return {"ok":true}

func _typed_equal(a: Variant,b: Variant) -> bool:
	if typeof(a)!=typeof(b): return false
	if a is Dictionary:
		if a.size()!=b.size(): return false
		for k in a:
			if not b.has(k) or not _typed_equal(a[k],b[k]): return false
		return true
	if a is Array:
		if a.size()!=b.size(): return false
		for i in a.size():
			if not _typed_equal(a[i],b[i]): return false
		return true
	return a==b

func _sync(init: Dictionary, ops: Array, s: Dictionary, can_initialize: bool) -> Dictionary:
	var path:=_root.path_join("ledger")
	var db:=Store.load(path)
	if not db.ok and db.error=="empty" and can_initialize:
		db=Store.initialize(path,init)
	if not db.ok: return _bad("ledger_"+str(db.error))
	var first:=[init.profile.content_id,init.run.content_id]
	var index:=0
	if db.head!=first:
		# Recover only an already verified prefix (including mid-boss found).
		index=-1
		for i in ops.size():
			if db.head==ops[i].after: index=i+1
		if index<0: return _bad("ledger_diverged")
	for i in range(index,ops.size()):
		var step: Dictionary=ops[i]
		db=Store.commit(path,_raw,step.op,step.head)
		if not db.ok or db.head!=step.after: return _bad("ledger_commit_unconfirmed")
		if _stop_mid_boss_for_test and step.op.kind=="found" and i+1<ops.size(): return _bad("injected_mid_projection")
	if db.head!=[s.profile.content_id,s.run.content_id]: return _bad("ledger_head_mismatch")
	return {"ok":true}
