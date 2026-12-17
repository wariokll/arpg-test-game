extends "res://training/expedition_v2_route/route_stream.gd"
## Screen-facing adapter. The accepted RAM stream remains the only authority.
## No caller snapshot, mutable Lock, raw tape or claimed result crosses this API.

func present_battle(ticket: Dictionary) -> Dictionary:
	if _phase!="battle" or _cursor.is_empty() or _cursor.challenge!=_scope.challenge or not _same(ticket,_scope):
		return _bad("wrong_attempt")
	return _present([],[])

func _present(events:Array,effects:Array)->Dictionary:
	return {"ok":true,"mode":_cursor.mode,"head":_cursor.head,"stage":_cursor.stage.duplicate(true),
		"events":events.duplicate(true),"effects":effects.duplicate()}

func accept_controls(ticket:Dictionary,head:String,controls:Dictionary)->Dictionary:
	if _phase!="battle" or _cursor.is_empty() or _cursor.challenge!=_scope.challenge or not _same(ticket,_scope):
		return _bad("wrong_attempt")
	# Require a fresh frontier. The accepted stream still owns all wire checks.
	if head!=_cursor.head: return _bad("frontier_conflict")
	var before:Dictionary=_cursor.stage
	var raw:=V.encode(controls,_cursor.lock,before.boss.tick+1,before.pressed)
	if raw.is_empty(): return _bad("invalid_controls")
	var applied:=append_frame(ticket,head,raw)
	if not applied.ok: return applied
	# Recover cosmetic evidence from this already accepted frame; the
	# detached replay never moves the frontier or issues a receipt.
	var shown:Dictionary={}
	if _cursor.mode=="debt": shown=Debt.advance(before,_cursor.lock,raw)
	elif _cursor.mode=="thread": shown=ThreadReplay.advance(before,_cursor.lock,raw)
	elif _cursor.mode=="base": shown=_base_evidence(before,_cursor.lock,raw)
	if shown.get("ok",false) and shown.state==_cursor.stage:
		return _present(shown.events,shown.effects)
	return _present([],[])

func _base_evidence(before:Dictionary,lock:V.Lock,raw:PackedByteArray)->Dictionary:
	var decoded:=V.decode(raw,lock,before.boss.tick+1,before.pressed)
	if not decoded.ok: return {}
	var f:V.Frame=decoded.frame
	var action:=0
	if f.edge==V.PRESS or (f.edge==V.HOLD and f.skill_id=="light"):
		action={"light":C.LIGHT,"dash":C.DASH,"guard":C.GUARD,"mine":C.PLACE}.get(f.skill_id,-1)
		if action<0: return {}
	# Call the real kernel, then require full state-and-edge parity in the
	# caller. Never infer an event from HP differences or from GUI intent.
	var step:=C.step(before.boss,{"tick":f.tick,"actor_id":f.actor_id,"move_x":f.move.x,
		"move_y":f.move.y,"aim_x":f.aim.x,"aim_y":f.aim.y,"action_bits":action})
	if not step.ok: return {}
	return {"ok":true,"state":{"boss":step.state,"pressed":f.next_pressed},"events":step.events,"effects":[]}
