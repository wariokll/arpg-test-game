extends SceneTree
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
var n:=0
var bad:=0

func ck(v:bool,msg:String)->void:
	n+=1
	if not v:
		bad+=1
		printerr("FAIL: ",msg)

func frame(tick:=1, action:=0, edge:=0)->Dictionary:
	return {"version":2,"tick":tick,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_slot":action,"edge":edge}

func context(origin:="counter")->Dictionary:
	return {"profile_id":"local_player","origin":origin,"ticket_scope":"a".repeat(64),"ruleset_id":V.RULESET,"ruleset_sha":"b".repeat(64)}

func _initialize()->void:
	call_deferred("_test")

func _test()->void:
	var ctx:=context()
	var slots:Array=["guard","shove","","stone_debt"]
	var stamp:=V.make_stamp(ctx,slots)
	var hash:String=stamp.sha
	ck(hash=="3e336844daf8e9bcf44077d4849c7b892bf6e61416fa01e8f6e02bd9ad8d2787","independent canonical digest golden")
	var same:Dictionary={}
	for k in ["ruleset_sha","ruleset_id","ticket_scope","origin","profile_id"]:
		same[k]=ctx[k]
	ck(V.make_stamp(same,slots).sha==hash,"digest ignores dictionary insertion order")
	var lock:=V.validate_lock(stamp, ctx, hash)
	ck(lock!=null and lock.digest()==hash and lock.skill_at(0)=="guard" and lock.skill_at(2)=="","map locked with reserved empty slot")
	ck(lock.skill_at(-1)=="" and lock.skill_at(4)=="","all invalid indices rejected")
	slots[0]=""
	ck(stamp.slots[0]=="guard","issuance detached from original loadout")
	stamp.slots[1]=""
	ck(lock.skill_at(1)=="shove","validated lock detached from incoming mutable stamp")
	ck(V.validate_lock(stamp,ctx,hash)==null,"tampered stale self digest rejected")
	slots=["guard","shove","","stone_debt"]
	stamp=V.make_stamp(ctx,slots)
	var reordered:=V.make_stamp(ctx,["shove","guard","","stone_debt"])
	ck(reordered.sha!=hash and V.validate_lock(reordered,ctx,hash)==null,"reordered/self-rehashed replacement rejected")
	for k in V.CONTEXT_KEYS:
		var changed:=ctx.duplicate()
		changed[k]={"profile_id":"other","origin":"trapper","ticket_scope":"c".repeat(64),"ruleset_id":"other","ruleset_sha":"e".repeat(64)}[k]
		ck(V.validate_lock(stamp,changed,hash)==null,"trusted scope mismatch "+k)
		var proposal:=stamp.duplicate(true)
		proposal[k]=changed[k]
		ck(V.validate_lock(proposal,ctx,hash)==null,"client changes "+k)
	for proposal in [
		["guard","guard","",""],["mine","","",""],["light","","",""],["Shove","","",""],
		["shove"],["guard","shove","","stone_debt",""],["guard",null,"",""],["guard","stone|debt","",""],
		["guard","shove\nrules","",""],PackedStringArray(["guard","shove","","stone_debt"])
	]:
		ck(V.make_stamp(ctx,proposal).is_empty(),"malformed, duplicate, reserved or ineligible slot rejected")
	for change in [{"version":1},{"version":2.0},{"extra":true},{"sha":"0".repeat(64)},{"slots":false},{"origin":0}]:
		var forged:=stamp.duplicate(true)
		forged.merge(change,true)
		ck(V.validate_lock(forged,ctx,hash)==null,"invalid stamp shape/type")
	var trap:=context("trapper")
	var tr:=V.make_stamp(trap,["","mine","return_thread","false_trail"])
	var trap_lock:=V.validate_lock(tr,trap,tr.sha)
	ck(trap_lock!=null and trap_lock.skill_at(1)=="mine" and V.validate_lock(tr,ctx,tr.sha)==null,"qualified actions only for the right origin")
	var empty:=V.make_stamp(ctx,["","","",""])
	ck(V.validate_lock(empty,ctx,empty.sha)!=null,"empty optional kit is valid")
	var fake:=V.Lock.new()
	ck(V.parse(frame(),fake,1,0).error=="missing_authorized_lock","unvalidated object is not a lock")

	# All cardinal/diagonal/neutral axis combinations x 4 tick boundaries, golden packed bytes.
	for tick in [1,255,256,3600]:
		for mx in [-1,0,1]:
			for my in [-1,0,1]:
				for ax in [-1,0,1]:
					for ay in [-1,0,1]:
						var f:=frame(tick)
						f.move_x=mx
						f.move_y=my
						f.aim_x=ax
						f.aim_y=ay
						var raw:=V.encode(f,lock,tick,0)
						var r:=V.decode(raw,lock,tick,0)
						ck(raw.size()==7 and r.ok and r.frame.to_map()==f,"canonical binary round trip")
	ck(V.encode(frame(),lock,1,0)==PackedByteArray([2,1,0,1,49,0,0]),"binary golden")
	for action in [1,2,3,4,6]:
		var next:=0
		for edge in [V.PRESS,V.HOLD,V.RELEASE,V.NONE]:
			var v:=V.parse(frame(1,action if edge!=V.NONE else 0,edge),lock,1,next)
			ck(v.ok and v.frame.next_pressed==(action if edge in [V.PRESS,V.HOLD] else 0),"press, hold, release, idle")
			if v.ok: next=v.frame.next_pressed
	var resolved:=V.parse(frame(1,4,V.PRESS),lock,1,0)
	ck(resolved.ok and resolved.frame.skill_id=="shove" and not resolved.frame.to_map().has("skill_id"),"ordinal resolved, never serialized as skill id")
	ck(V.parse(frame(1,4,V.PRESS),trap_lock,1,0).frame.skill_id=="mine","same physical slot resolves profile-specific kit")
	ck(V.parse(frame(1,5,V.PRESS),lock,1,0).error=="empty_slot","unbound slot rejected")
	for combo in [[3,V.HOLD,0],[3,V.RELEASE,0],[3,V.PRESS,3],[4,V.PRESS,3],[3,V.NONE,3],[0,V.NONE,3],[0,V.PRESS,0],[4,V.HOLD,3],[4,V.RELEASE,3],[0,V.HOLD,0],[0,V.RELEASE,0],[6,V.PRESS,5]]:
		ck(not V.parse(frame(1,combo[0],combo[1]),lock,1,combo[2]).ok,"invalid input transition or prefix")
	for change in [
		{"version":1},{"version":2.0},{"wrong":"guard"},{"skill_id":"guard"},{"action_bits":4},{"tick":0},{"tick":2},
		{"actor_id":2},{"move_x":2},{"move_x":true},{"aim_x":-2},{"edge":4},{"action_slot":7},{"action_slot":-1},
	]:
		var corrupt:=frame()
		corrupt.merge(change,true)
		ck(V.encode(corrupt,lock,1,0).is_empty(),"reject malformed field, no binary output")
	var old:Dictionary={"tick":1,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}
	var prev:=C.replay("counter",[old])
	ck(prev.ok and not V.parse(old,lock,1,0).ok and not C.replay("counter",[frame()]).ok and prev==C.replay("counter",[old]),"v1 and v2 cannot cross; old engine untouched")
	for raw in [
		PackedByteArray(),PackedByteArray([2,1,0,1,49,0,0,0]),PackedByteArray([1,1,0,1,49,0,0]),
		PackedByteArray([2,1,0,1,81,0,0]),PackedByteArray([2,1,0,1,255,0,0]),
		PackedByteArray([2,1,0,2,49,0,0]),[2,1,0,1,49,0,0],PackedByteArray([2,1,0,1,49,255,0])
	]:
		ck(not V.decode(raw,lock,1,0).ok,"invalid binary and wrong version rejected")
	var copy:=frame(1,1,V.PRESS)
	copy.aim_x=0
	ck(V.parse(copy,lock,1,0).error=="missing_aim","aim-required press fails")
	copy.action_slot=3
	ck(V.parse(copy,lock,1,0).ok,"directionless guard accepts neutral aim")
	var ambiguous:=context("trapper")
	ambiguous.profile_id=V.REGISTRY_RULESET
	var prototype:=V.make_stamp(ambiguous,["mine","","",""])
	var pinned:=V.validate_lock(prototype,ambiguous,prototype.sha)
	var neutral_mine:=frame(1,3,V.PRESS)
	neutral_mine.aim_x=0
	ck(pinned.ruleset_id()==V.RULESET and V.parse(neutral_mine,pinned,1,0).ok,"profile name cannot change the prototype ruleset")
	print("SKILL FRAME V2 checks=%d failures=%d"%[n,bad])
	quit(1 if bad else 0)
