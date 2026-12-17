extends SceneTree
const D:=preload("res://training/action_registry/replay_dispatcher.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")

var checks:=0
var failures:=0

func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",label)

func v1_frame(t:int,a:int=0) -> Dictionary:
	return {"tick":t,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":a}

func v1_prefix(kit: Dictionary, expert: bool) -> Array:
	var s:=C.initial_state(kit.origin,kit.encounter,kit.threat,kit.rule_ids)
	var frames:=[]
	while s.outcome=="running" and s.tick<240:
		var action:=0
		if expert:
			if s.phase=="warning" and C.hazard(s).from_tick==s.tick+1:
				action=C.GUARD
			elif s.tick+1<s.riposte_until:
				action=C.LIGHT
		var f:=v1_frame(s.tick+1,action)
		frames.append(f)
		var accepted:=C.step(s,f)
		if not accepted.ok:
			check(false,"legacy generator must issue only legal frames")
			return []
		s=accepted.state
	return frames

func bytes_identical(a:Dictionary,b:Dictionary) -> bool:
	return var_to_bytes(a)==var_to_bytes(b)

func raw_frame(t:int, slot:int=V.NONE, edge:int=V.NONE, mx:int=0,my:int=0) -> Dictionary:
	return {"version":V.VERSION,"tick":t,"actor_id":V.ACTOR,"move_x":mx,"move_y":my,
		"aim_x":1,"aim_y":0,"action_slot":slot,"edge":edge}

func trusted(origin:String,scope:String) -> Dictionary:
	return {"profile_id":"training_local","origin":origin,"ticket_scope":scope.repeat(64),
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":R.rules_sha()}

func frames_v2(lock:V.Lock) -> Array:
	var frames:=[]
	var pressed:=0
	for tick in range(1,38):
		var f:=raw_frame(tick)
		if tick==31:
			f=raw_frame(tick,4,V.PRESS)
		elif tick==32:
			f=raw_frame(tick,4,V.HOLD)
		elif tick==33:
			f=raw_frame(tick,4,V.RELEASE)
		var bytes:=V.encode(f,lock,tick,pressed)
		var d:=V.decode(bytes,lock,tick,pressed)
		if not d.ok:
			check(false,"test issued invalid V2 bytes")
			return []
		pressed=d.frame.next_pressed
		frames.append(bytes)
	return frames

func closed(result:Dictionary, reason:String) -> bool:
	return result=={"ok":false,"state":{},"trace":[],"error":reason}

func _initialize() -> void:
	var v1:={"origin":"counter","encounter":"fixture","threat":0,"rule_ids":[]}
	var idle:=v1_prefix(v1,false)
	var winning:=v1_prefix(v1,true)
	var routed:=D.replay(D.V1,v1,idle)
	check(routed.ok and routed.state.outcome=="death","legacy terminal defeat is unchanged")
	check(bytes_identical(routed,C.replay("counter",idle)),"original V1 InputFrames give byte-identical result")
	routed=D.replay(D.V1,v1,winning)
	check(routed.ok and routed.state.outcome=="victory" and bytes_identical(routed,C.replay("counter",winning)),
		"legacy guarded win and entire trace byte-identical, including events")
	for kit in [{"origin":"trapper","encounter":"quarry_elite","threat":0,"rule_ids":[]},
		{"origin":"counter","encounter":"quarry_boss","threat":1,"rule_ids":["counterpulse"]},
		{"origin":"trapper","encounter":"quarry_boss","threat":1,"rule_ids":["trap_fan"]}]:
		var f:=v1_prefix(kit,false)
		check(bytes_identical(D.replay(D.V1,kit,f),C.replay(kit.origin,f,kit.encounter,kit.threat,kit.rule_ids)),
			"existing V1 variant has no wrapper, conversion, or digest change")
	var missing_tick: Array=idle.slice(0,4)
	missing_tick[3]=v1_frame(5)
	var malformed:=D.replay(D.V1,v1,missing_tick)
	check(not malformed.ok and malformed.error=="frame_identity" and malformed.state.tick==3
		and bytes_identical(malformed,C.replay("counter",missing_tick)),"exact legacy failure and accepted prefix preserved")

	var ctx:=trusted("counter","a")
	var stamp:=V.make_stamp(ctx,["guard","shove","stone_debt","break_stride"])
	var sha:String=stamp.sha # Held separately, never recomputed on receipt.
	var locked:=R.bind(stamp,ctx,sha)
	check(locked!=null,"real training allowlist and manifest bind the lock")
	var v2:={"stamp":stamp,"trusted_context":ctx,"expected_sha":sha}
	var binary:=frames_v2(locked)
	var r:=D.replay(D.V2,v2,binary)
	var direct:=R.replay("counter",locked,binary)
	check(r.ok and bytes_identical(r,direct) and bytes_identical(r,D.replay(D.V2,v2,binary)),"V2 exactly matches genuine deterministic training registry")
	check(r.trace[30].effects==["pushed"] and r.trace[31].effects.is_empty(),"optional ordinal executes actual registry, hold does not recast")
	check(binary[0]==PackedByteArray([2,1,0,1,49,0,0]),"same canonical binary codec")
	var wrong:=D.replay(D.V1,v1,binary)
	check(not wrong.ok and wrong.error=="frame_shape" and wrong.trace.is_empty() and wrong.state.tick==0,"V2 bytes are rejected as V1")
	wrong=D.replay(D.V2,v2,idle)
	check(not wrong.ok and wrong.error=="frame_size" and wrong.trace.is_empty() and wrong.state.duel.tick==0,"V1 maps are rejected as V2")
	check(not D.replay(D.V2,v2,[raw_frame(1)]).ok,"V2 accepts packed bytes only, not a transport-looking map")
	var hybrid_v1:=D.replay(D.V1,v1,[idle[0],binary[1]])
	check(not hybrid_v1.ok and hybrid_v1.state.tick==1 and hybrid_v1.trace.size()==1,"mixed V1 stream stops at mismatch without fallback")
	var hybrid_v2:=D.replay(D.V2,v2,[binary[0],idle[1]])
	check(not hybrid_v2.ok and hybrid_v2.state.duel.tick==1 and hybrid_v2.trace.size()==1,"mixed V2 stream stops at mismatch without fallback")
	var poisoned: PackedByteArray=binary[1].duplicate()
	poisoned[0]=1
	var wrong_tag:=D.replay(D.V2,v2,[binary[0],poisoned,binary[2]])
	check(not wrong_tag.ok and wrong_tag.error=="frame_version" and wrong_tag.trace.size()==1,"incorrect inner version does not move protocol")
	for unknown: Variant in [null,1,2,true,"","COMBAT_V1","combat_v3",V.RULESET,StringName(D.V1)]:
		check(closed(D.replay(unknown,v1,idle),"unsupported_protocol"),"unknown selector is one closed outward verdict")
	check(closed(D.replay(D.V1,v1,binary[0]),"frames_shape"),"no single-frame coercion")
	check(closed(D.replay(D.V1,v2,idle),"protocol_context") and closed(D.replay(D.V2,v1,binary),"protocol_context"),
		"outer context domains cannot be swapped")
	var forged_stamp:=V.make_stamp(ctx,["shove","guard","stone_debt","break_stride"])
	var forged:=v2.duplicate(true)
	forged.stamp=forged_stamp
	check(closed(D.replay(D.V2,forged,binary),"protocol_lock"),"self-hashed forged reorder with old expected SHA cannot bind")
	forged=v2.duplicate(true)
	forged.trusted_context.ticket_scope="b".repeat(64)
	check(closed(D.replay(D.V2,forged,binary),"protocol_lock"),"wrong external ticket scope cannot bind")
	forged=v2.duplicate(true)
	forged.trusted_context.ruleset_sha="b".repeat(64)
	check(closed(D.replay(D.V2,forged,binary),"protocol_lock"),"wrong manifest cannot bind")
	check(ctx.ticket_scope=="a".repeat(64) and stamp.slots[0]=="guard","inputs stay untouched")
	if failures==0:
		print("REPLAY DISPATCHER PASS checks=",checks)
	quit(0 if failures==0 else 1)
