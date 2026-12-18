extends "res://core/expedition/coordinator.gd"
## Opt-in only. Uses the existing verified route chain and existing loss settlement.
const WITHDRAW := "draw_withdraw"
const NEW_BATTLE_SLOTS := 3 # opening, one accepted outcome, possible withdrawal

# The production cap remains in Coordinator. A smaller cap can be used by
# a test subclass to drive actual fixtures through the same admission rule.
func _draw_record_limit() -> int:
	return MAX_RECORDS

func _has_draw_room(next_seq: int, slots: int) -> bool:
	return next_seq > 0 and next_seq <= mini(_draw_record_limit(),MAX_RECORDS) - (slots-1)

func _after_verified_draw(s: Dictionary) -> Dictionary:
	if s.get("phase") != "battle" or s.get("last_battle") != "draw" or not s.get("attempt") is int or s.attempt < 1:
		return {}
	var retry: String = s.challenge
	var drawn: String = s.get("open_battle","")
	if drawn.is_empty() or retry.is_empty() or drawn == retry:
		return {} # A newly opened retry at tick 0 already excludes exiting from the last draw.
	var prior := s.duplicate(false)
	prior.attempt -= 1
	# Do not mistake an unrelated previous battle's open marker for this draw.
	if A._challenge(prior) != drawn or A._challenge(s) != retry:
		return {}
	return {"kind":WITHDRAW,"run_id":s.graph.run_id,"node":s.node,
		"drawn_challenge":drawn,"retry_challenge":retry}

func view() -> Dictionary:
	var out := super.view()
	if not out.get("ok",false): return out
	if out.phase == "battle" and not out.battle_resumable:
		var next_seq := _route_seq + 1
		if not _has_draw_room(next_seq,NEW_BATTLE_SLOTS):
			out.battle_open_blocked = true
		var command := _after_verified_draw(_state)
		if not command.is_empty():
			if _has_draw_room(next_seq,1):
				var p: Dictionary = _state.run.payload
				out.draw_exit = {"command":command,"beacon":p.landmark_choice,"wear":p.risk.duplicate(true)}
			else:
				out.draw_exit_full = true
	return out

func dispatch(command: Dictionary) -> Dictionary:
	var r := super.dispatch(command)
	if command.get("kind")==WITHDRAW and r.get("retry",false):
		return _bad("withdraw_already_confirmed" if r.get("outcome")=="withdrew_after_draw" \
			and r.get("run_id")==command.get("run_id") and r.get("node")==command.get("node") else "draw_withdraw_stale")
	return r

func _reduce_route(prev: Dictionary, cmd: Dictionary, append_seq := 0) -> Dictionary:
	var kind: Variant = cmd.get("kind")
	# Under the route lock, after cold verification and exact retry lookup,
	# before creating a progress sidecar or writing the route/Meta records.
	if append_seq > 0 and not _has_draw_room(append_seq,NEW_BATTLE_SLOTS):
		if kind == "battle_open":
			return _bad("draw_exit_slot_reserved")
		# Legacy ordinary callers can submit a replay without opening a WAL.
		# Don't let that path consume a preserved exit from an opted-in draw.
		if kind == "battle" and not _after_verified_draw(prev).is_empty():
			return _bad("draw_exit_slot_reserved")
	if kind != WITHDRAW:
		return super._reduce_route(prev,cmd,append_seq)
	if append_seq > 0 and not _has_draw_room(append_seq,1):
		return _bad("journal_full")
	var expected := _after_verified_draw(prev)
	if not A._shape(cmd,["kind","run_id","node","drawn_challenge","retry_challenge"]):
		return _bad("draw_withdraw_shape")
	for k in cmd:
		if typeof(cmd[k]) != TYPE_STRING: return _bad("draw_withdraw_shape")
	if expected.is_empty() or not _typed_equal(expected,cmd): return _bad("draw_withdraw_stale")
	var s := prev.duplicate(true)
	s.last_receipts = []
	var ops := []
	# A retreat outside the lift inherits the exact ordinary loss, not an evacuation.
	var settled := A._meta(s,_raw,A.digest(cmd),"die",{},ops)
	if not settled.ok: return settled
	s.phase = "finished"
	s.outcome = "withdrew_after_draw"
	s.challenge = ""
	return {"ok":true,"state":s,"ops":ops}
