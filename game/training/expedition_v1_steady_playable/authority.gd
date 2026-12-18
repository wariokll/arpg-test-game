extends RefCounted
## One disposable private adjudicator. No ordinary command/route writer.
const Source:=preload("ordinary_source.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const A:=preload("res://core/expedition/authority.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")
const Study:=preload("res://training/expedition_v1_steady_wear/study.gd")
const VERSION:="quarry-private-steady-fixture/1"

class Fight extends RefCounted:
	var _current:Dictionary
	var _first:Dictionary
	var _stamp:Dictionary
	var _ticket:Dictionary
	var _frames:Array=[]
	var _accepted:Dictionary={}

	func _init(issued:Dictionary)->void:
		_first=issued.initial.duplicate(true)
		_current=_first.duplicate(true)
		var proof:Dictionary=issued.record.duplicate(true)
		_stamp={"version":VERSION,"record":proof,"rules_sha":Study.rule_hash(),
			"source_sha":R.digest(VERSION+"/committed-opening",proof)}
		_ticket=proof.ticket.duplicate(true)
		_ticket.challenge=R.digest(VERSION+"/challenge",_stamp)

	func ticket()->Dictionary:return _ticket.duplicate(true)
	func context()->Dictionary:return _stamp.duplicate(true)
	func view()->Dictionary:return _current.duplicate(true)

	func _advance(state:Dictionary,frame:Variant)->Dictionary:
		# Use the known isolated rule, not a local ad-hoc cooldown calculation.
		# Bound is created entirely from the already verified committed loadout.
		var stepper:=Study.Bound.new(state,{},int(_stamp.record.effective))
		return stepper.step(frame)

	func preview_step(state:Dictionary,frame:Variant)->Dictionary:
		if not _accepted.is_empty() or not R.Typed._typed_equal(state,_current):
			return R.bad("steady_live_view_mismatch")
		return _advance(_current,frame)

	func record(frame:Dictionary,asserted_ticket:Variant)->Dictionary:
		if not _accepted.is_empty() or not R.Typed._typed_equal(asserted_ticket,_ticket):
			return R.bad("steady_record_scope")
		if _frames.size()>=C.MAX_TICK:return R.bad("steady_record_bound")
		var out:=_advance(_current,frame)
		if not out.ok:return out
		_current=out.state
		_frames.append(frame.duplicate(true))
		return {"ok":true}

	func finish(command:Variant)->Dictionary:
		if not _accepted.is_empty():return R.bad("steady_already_accepted")
		var expected:={"kind":"battle","run_id":_ticket.run_id,"node":_ticket.node,
			"challenge":_ticket.challenge,"frames":_frames}
		if _frames.is_empty() or _frames.size()>C.MAX_TICK or not R.Typed._typed_equal(command,expected):
			return R.bad("steady_finish_scope")
		if _current.outcome=="running":return R.bad("steady_finish_nonterminal")
		var replayed:=_first.duplicate(true)
		for f in command.frames:
			var r:=_advance(replayed,f)
			if not r.ok:return r
			replayed=r.state
		if not R.Typed._typed_equal(replayed,_current):return R.bad("steady_finish_diverged")
		_accepted={"ok":true,"version":VERSION,"source_sha":_stamp.source_sha,"rules_sha":_stamp.rules_sha,
			"challenge":_ticket.challenge,"outcome":replayed.outcome,"tick":replayed.tick,"hp":replayed.hp,
			"state_sha":A.digest(replayed),"frames_sha":A.digest(_frames),"ordinary_settlement":false,"rewards":[]}
		return _accepted.duplicate(true)

	func transcript()->Dictionary:
		if _accepted.is_empty():return {}
		return {"version":VERSION,"context":context(),"ticket":ticket(),"receipt":_accepted.duplicate(true),
			"frames":_frames.duplicate(true)}

static func issue(dir:String,scratch:String,pin:Variant,version:Variant)->Dictionary:
	if not version is String or version!=VERSION:return R.bad("steady_version_required")
	var opened:=Source.open(dir,scratch,pin)
	if not opened.ok:return opened
	# Source's fixed material is a real steady 1 and either worn 0 or repaired 1.
	if opened.record.rules_sha!=Study.rule_hash() or opened.record.can_settle \
		or not opened.record.effective is int or opened.record.effective not in [0,1] \
		or opened.record.initial_sha!=A.digest(opened.initial):
		return R.bad("steady_source_not_bound")
	return {"ok":true,"fight":Fight.new(opened)}

static func audit(dir:String,scratch:String,pin:Variant,transcript:Variant)->Dictionary:
	if not R.exact_keys(transcript,["version","context","ticket","receipt","frames"]) \
		or not transcript.version is String or transcript.version!=VERSION or not transcript.frames is Array \
		or transcript.frames.is_empty() or transcript.frames.size()>C.MAX_TICK:
		return R.bad("steady_audit_version_or_shape")
	var opened:=issue(dir,scratch,pin,transcript.version)
	if not opened.ok:return opened
	var check:Fight=opened.fight
	var t:=check.ticket()
	if not R.Typed._typed_equal(transcript.context,check.context()) or not R.Typed._typed_equal(transcript.ticket,t):
		return R.bad("steady_audit_binding")
	for frame in transcript.frames:
		if not frame is Dictionary:return R.bad("steady_audit_frame")
		var step:=check.record(frame,t)
		if not step.ok:return step
	var receipt:=check.finish({"kind":"battle","run_id":t.run_id,"node":t.node,"challenge":t.challenge,"frames":transcript.frames})
	return receipt if receipt.ok and R.Typed._typed_equal(receipt,transcript.receipt) else R.bad("steady_audit_receipt")
