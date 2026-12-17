extends SceneTree
const C:=preload("res://core/combat/fixture_combat.gd")
const D:=preload("res://training/intent_drills/drills.gd")
var n:=0
var bad:=0

func ck(v:bool,msg:String)->void:
	n+=1
	if not v:
		bad+=1
		printerr("FAIL: ",msg)

func frame(s:Dictionary,mx:=0,my:=0,a:=0,ax:=1,ay:=0)->Dictionary:
	return {"tick":s.duel.tick+1,"actor_id":C.PLAYER,"move_x":mx,"move_y":my,"action_bits":a,"aim_x":ax,"aim_y":ay}
func step(s:Dictionary,mx:=0,my:=0,a:=0,use:=false,ax:=1,ay:=0)->Dictionary:
	var r:=D.step(s,frame(s,mx,my,a,ax,ay),use)
	ck(r.ok,"valid fixed frame")
	return r.state

func _initialize():
	call_deferred("_test")
func _test():
	ck(D.init("counter","quarry_boss").is_empty(),"no boss immunity/AI rule imported")
	var s:=D.init("counter")
	var neutral:=C.initial_state("counter")
	while s.duel.phase!="warning":
		var f:=frame(s)
		neutral=C.step(neutral,f).state
		s=step(s)
	ck(var_to_bytes(neutral)==var_to_bytes(s.duel),"no-button branch byte-neutral")
	var empty:=D.step(s,frame(s),true)
	ck(empty.lab=="unavailable" and not empty.state.bank,"must earn successful parry before banking")
	while s.duel.tick<s.duel.warn_tick+17:
		s=step(s)
	s=step(s,0,0,C.GUARD)
	var pay:=step(s,0,0,C.LIGHT)
	var collect:=D.step(s,frame(s),true)
	ck(pay.duel.enemy_hp==6 and collect.state.duel.enemy_hp==12 and collect.lab=="banked","sacrifices six damage, does not mint a second riposte")
	s=collect.state
	var locked:=D.step(s,frame(s),true)
	ck(locked.lab=="unavailable" and locked.state.bank and C.hazard(locked.state.duel)==C.hazard(s.duel),"cannot cancel an already committed strike")
	while s.duel.phase!="approach":
		s=step(s)
	while s.duel.enemy_x-s.duel.x>240:
		s=step(s)
	var old:=s.duplicate(true)
	var uninterrupted:=step(s)
	var first:=D.step(s,frame(s),true)
	ck(first.lab=="held" and first.state.duel.enemy_x==old.duel.enemy_x and first.state.duel.x==old.duel.x,"stops pursuit without displacement of either actor")
	ck(old==s and var_to_bytes(first)==var_to_bytes(D.step(old,frame(old),true)),"input not mutated and deterministic")
	var held:Dictionary=first.state
	for i in 11:
		held=step(held)
		uninterrupted=step(uninterrupted)
	ck(uninterrupted.duel.phase=="warning" and held.duel.phase=="approach" and held.duel.hp==uninterrupted.duel.hp,"postpones the next lock instead of erasing an attack/damaging someone")
	var after:=step(held)
	ck(after.duel.enemy_x<held.duel.enemy_x,"hold expires after exactly 12 movement steps, inclusive start/exclusive end")
	for return_to_decoy in [false,true]:
		s=D.init("trapper")
		var other:=D.init("trapper")
		var planted:=D.step(s,frame(s,0,0,0,0,1),true)
		ck(planted.lab=="planted" and planted.state.decoy_y==216,"aim selects actual decoy point")
		s=planted.state
		other=step(other)
		var warning_event:Dictionary={}
		while s.duel.phase!="warning":
			var r:=D.step(s,frame(s),false)
			for e:Dictionary in r.events:
				if e.kind=="warning": warning_event=e
			s=r.state
			other=step(other)
		var z:=C.hazard(s.duel)
		var other_zone:=C.hazard(other.duel)
		ck(warning_event.zone==z and z.y==216 and other_zone.y==0 and z.from_tick==other_zone.from_tick and z.until_tick==other_zone.until_tick and s.expires==0,"one new lock redirects; no time, radius or damage inflation")
		for i in 9:
			s=step(s,0,1 if return_to_decoy else 0)
			other=step(other,0,1 if return_to_decoy else 0)
		while s.duel.tick<z.from_tick:
			s=step(s)
			other=step(other)
		ck(s.duel.hp==(6 if return_to_decoy else 12) and other.duel.hp==(12 if return_to_decoy else 6),"placing in escape lane is worse than not spending the action")
	s=D.init("trapper")
	while s.duel.phase!="warning": s=step(s)
	var fixed:=C.hazard(s.duel)
	var late:=D.step(s,frame(s,0,0,0,0,-1),true)
	ck(late.lab=="planted" and C.hazard(late.state.duel)==fixed,"late decoy cannot bend an existing attack")
	ck(not D.preview(late.state,Vector2i.UP).usable and not D.preview(D.init("trapper"),Vector2i.ZERO).usable,"placement cooldown and ambiguous aim")
	print("INTENT DRILLS checks=%d failures=%d"%[n,bad])
	quit(1 if bad else 0)
