extends "res://training/expedition_v2_route/route_trial.gd"
## Bound per-frame acknowledgements in RAM only; not a save,
## durability promise, remote protocol, or player entry point.
const StreamDomain := "arpg/quarry-route-rehearsal-stream/1\n"
const STREAM_SHA := "b5c71c44d6f97744da3a2440bb464805d6f386f73995b51576a82d6df71d9ef4"
var _cursor:Dictionary={}

func _start_cursor()->Dictionary:
	var k:V.Lock
	var stage:Dictionary
	var mode:="base"
	if _boss_packet.is_empty():
		k=V.validate_lock(_scope.stamp,_base_context(_scope),_scope.stamp.sha)
		stage={"boss":C.initial_state(_origin,_scope.encounter),"pressed":V.NONE}
	else:
		var b:=_boss_packet
		var candidate:=Debt.start(b.marker,b.launch,b.launch_sha,b.attempt,b.ticket) if _origin=="counter" \
			else ThreadReplay.start(b.marker,b.launch,b.launch_sha,b.attempt,b.ticket)
		if not candidate.ok:
			return _bad(candidate.error)
		k=candidate.lock
		stage=candidate.state
		mode="debt" if _origin=="counter" else "thread"
	if k==null or stage.boss.is_empty():
		return _bad("invalid_stream_start")
	var seed:String=(StreamDomain+STREAM_SHA+"\n"+_scope.challenge+"\n").sha256_text()
	return {"ok":true,"mode":mode,"lock":k,"stage":stage,"head":seed,"prev":"","last":PackedByteArray(),
		"raw":PackedByteArray(),"challenge":_scope.challenge}

func _step_base(stage:Dictionary,k:V.Lock,raw:PackedByteArray)->Dictionary:
	var d:=V.decode(raw,k,stage.boss.tick+1,stage.pressed)
	if not d.ok:
		return _bad(d.error)
	var f:V.Frame=d.frame
	var bits:=0
	if f.edge==V.PRESS or (f.edge==V.HOLD and f.skill_id=="light"):
		bits={"light":C.LIGHT,"dash":C.DASH,"guard":C.GUARD,"mine":C.PLACE}.get(f.skill_id,-1)
		if bits<0:
			return _bad("unexpected_skill")
	var stepped:=C.step(stage.boss,{"tick":f.tick,"actor_id":f.actor_id,"move_x":f.move.x,"move_y":f.move.y,
		"aim_x":f.aim.x,"aim_y":f.aim.y,"action_bits":bits})
	if not stepped.ok:
		return _bad(stepped.error)
	return {"ok":true,"state":{"boss":stepped.state,"pressed":f.next_pressed}}

func _append_candidate(cursor:Dictionary, expected:String, raw:PackedByteArray)->Dictionary:
	if expected!=cursor.head:
		return _bad("frontier_conflict")
	if cursor.stage.boss.outcome!="running":
		return _bad("post_terminal_frame")
	var next:Dictionary
	match cursor.mode:
		"thread": next=ThreadReplay.advance(cursor.stage,cursor.lock,raw)
		"debt": next=Debt.advance(cursor.stage,cursor.lock,raw)
		"base": next=_step_base(cursor.stage,cursor.lock,raw)
		_: return _bad("unknown_stream_kernel")
	if not next.ok:
		return next
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update((StreamDomain+cursor.challenge+"\n"+cursor.head+"\n").to_utf8_buffer())
	h.update(raw)
	# Commit only after the actual combat reducer has accepted this typed frame.
	cursor.stage=next.state
	cursor.prev=cursor.head
	cursor.head=h.finish().hex_encode()
	cursor.last=raw.duplicate()
	cursor.raw.append_array(raw)
	return {"ok":true}

func _ack(duplicate:=false)->Dictionary:
	return {"ok":true,"kind":"memory_ack","durable":false,"head":_cursor.head,
		"tick":_cursor.stage.boss.tick,"pressed":_cursor.stage.pressed,
		"boss":_cursor.stage.boss.duplicate(true),"duplicate":duplicate}

func begin_stream(ticket:Variant)->Dictionary:
	if _phase!="battle" or _scope.is_empty() or not _same(ticket,_scope):
		return _bad("wrong_attempt")
	if not _cursor.is_empty():
		return _ack(true) if _cursor.challenge==_scope.challenge else _bad("misbound_stream")
	var fresh:=_start_cursor()
	if not fresh.ok:
		return fresh
	_cursor=fresh
	return _ack()

func append_frame(ticket:Variant,expected:Variant,raw:Variant)->Dictionary:
	if _phase!="battle" or _cursor.is_empty() or _cursor.challenge!=_scope.challenge or not _same(ticket,_scope):
		return _bad("wrong_attempt")
	if not B._sha(expected) or not raw is PackedByteArray or raw.size()!=V.WIDTH:
		return _bad("frame_shape")
	if expected==_cursor.prev and raw==_cursor.last:
		return _ack(true)
	var r:=_append_candidate(_cursor,expected,raw)
	return _ack() if r.ok else r

## Caller must hold a trusted acquired acknowledgement. The hash by itself
## does NOT authenticate external persistence or a caller-owned tape.
func simulate_restart(ticket:Variant, trusted_head:Variant, raw:Variant)->Dictionary:
	if _phase!="battle" or _scope.is_empty() or not _same(ticket,_scope) or not _cursor.is_empty():
		return _bad("wrong_attempt")
	if not B._sha(trusted_head) or not raw is PackedByteArray or raw.size()%V.WIDTH!=0 or raw.size()>V.MAX_TICK*V.WIDTH:
		return _bad("prefix_shape")
	var scratch:=_start_cursor()
	if not scratch.ok:
		return scratch
	for idx in range(0,raw.size(),V.WIDTH):
		var got:=_append_candidate(scratch,scratch.head,raw.slice(idx,idx+V.WIDTH))
		if not got.ok:
			return got
	if scratch.head!=trusted_head:
		return _bad("ack_mismatch")
	_cursor=scratch
	return _ack()

func settle(_ticket:Variant,_raw_tape:Variant)->Dictionary:
	return _bad("stream_requires_close")

func close_stream(ticket:Variant,final_head:Variant)->Dictionary:
	if _cursor.is_empty() or not B._sha(final_head) or final_head!=_cursor.head \
		or _scope.is_empty() or _cursor.challenge!=_scope.challenge or not _same(ticket,_scope):
		return _bad("wrong_frontier")
	if _cursor.stage.boss.outcome=="running":
		return _bad("nonterminal")
	if _phase=="battle":
		# Independent whole replay through the accepted route view before the
		# inherited terminal transition; verify RAM incremental state matches.
		var verify:=super.observe(ticket,_cursor.raw)
		if not verify.ok or verify.state!=_cursor.stage.boss or verify.pressed!=_cursor.stage.pressed:
			return _bad("independent_replay_mismatch")
	return super.settle(ticket,_cursor.raw)

func enter(expected_head:Variant,next:Variant)->Dictionary:
	var result:=super.enter(expected_head,next)
	if result.ok:
		_cursor={}
	return result

func retry_draw(expected_head:Variant)->Dictionary:
	var result:=super.retry_draw(expected_head)
	if result.ok:
		_cursor={}
	return result
