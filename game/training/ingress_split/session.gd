extends "res://core/expedition/coordinator.gd"
const Rule:=preload("rules.gd")
const Cat:=preload("res://core/items/item_resource.gd")
var _complete:=false
func start()->void:
	_raw=Cat.copy_v1()
	_state=A.blank(M.new_pair(_raw,"private_ingress_calibration",[]))
	_battle={}
func _reset_nonce()->void:
	_state.attempt+=1
	_state.open_battle=""
	_state.challenge=A.digest([Rule.version_for(_state.archetype),_state.node,A._challenge(_state)])
	_battle={}
func resume_battle(ticket:Dictionary)->Dictionary:
	if not _typed_equal(ticket,challenge_ticket()) or ticket.is_empty() or not Rule.admitted(ticket.node): return _bad("wrong_challenge")
	if _battle.is_empty():
		var opened:=A.reduce(_raw,_state,{"kind":"battle_open","run_id":ticket.run_id,"node":ticket.node,"challenge":ticket.challenge})
		if not opened.ok: return opened
		_state=opened.state
		_battle={"ticket":ticket.duplicate(true),"frames":[],"state":A.C.initial_state(ticket.origin,"fixture")}
	if not _typed_equal(ticket,_battle.ticket) or _battle.state.outcome!="running":return _bad("private_ingress_closed")
	return {"ok":true,"frames":_battle.frames.duplicate(true),"state":_battle.state.duplicate(true)}
func record_battle_frame(frame:Dictionary,ticket:Dictionary)->Dictionary:
	if _battle.is_empty() or not _typed_equal(ticket,challenge_ticket()) or not _typed_equal(ticket,_battle.ticket): return _bad("wrong_challenge")
	var step:=Rule.advance(ticket.node,_battle.state,frame)
	if not step.ok:return step
	_battle.state=step.state
	_battle.frames.append(frame.duplicate(true))
	return {"ok":true}
func _finish_ingress(c:Dictionary)->Dictionary:
	var t:=challenge_ticket()
	if not A._shape(c,["kind","run_id","node","challenge","frames"]) or t.is_empty() or _battle.is_empty() or not Rule.admitted(t.node) or c.run_id!=t.run_id or c.node!=t.node or c.challenge!=t.challenge or not _typed_equal(t,_battle.ticket) or not c.frames is Array or c.frames.is_empty() or c.frames.size()>A.C.MAX_TICK or not _typed_equal(c.frames,_battle.frames): return _bad("wrong_challenge")
	var s:=A.C.initial_state(t.origin,"fixture")
	for frame in c.frames:
		var replay:=Rule.advance(t.node,s,frame)
		if not replay.ok:return replay
		s=replay.state
	if s.outcome=="running" or not _typed_equal(s,_battle.state):return _bad("private_ingress_incomplete")
	if s.outcome!="victory":
		_state.last_battle=s.outcome
		_reset_nonce()
		return _bad("private_ingress_try_again")
	_state.last_battle="victory"
	_state.phase="choose"
	_state.challenge=""
	_state.open_battle=""
	_battle={}
	return view()
func dispatch(cmd:Dictionary)->Dictionary:
	if _complete:return _bad("private_ingress_complete")
	var c:=cmd.duplicate(true)
	match c.get("kind"):
		"battle":return _finish_ingress(c)
		"launch":
			if c.get("run_id")!="quarry-05000000000000000000000000000000" or c.get("seed")!=5 or c.get("archetype") not in ["counter","trapper"] or c.get("selection")!={} or c.get("insured")!="" or c.has("threat"):return _bad("private_ingress_launch")
		"enter":
			if not ((_state.node=="landing" and Rule.admitted(str(c.get("to")))) or (Rule.admitted(_state.node) and c.get("to")=="beacon")):return _bad("private_ingress_edge")
		"secure":
			if _state.node!="beacon":return _bad("private_ingress_beacon")
		_:return _bad("private_ingress_command")
	var out:=A.reduce(_raw,_state,c)
	if not out.ok:return out
	_state=out.state
	if c.kind=="enter" and Rule.admitted(_state.node):
		_state.challenge=A.digest([Rule.version_for(_state.archetype),_state.node,_state.challenge])
	if c.kind=="secure":_complete=true
	return view()

func is_complete()->bool:return _complete
