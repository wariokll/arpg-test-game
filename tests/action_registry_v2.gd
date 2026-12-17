extends SceneTree
const C:=preload("res://core/combat/fixture_combat.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")
const ArenaLab:=preload("res://training/action_registry/lab.tscn")
var n:=0
var bad:=0

class Sim:
	var lock:V.Lock
	var s:Dictionary
	var frames:Array=[]
	var log:Array=[]
	var origin:String
	func _init(id:String, supplied:V.Lock):
		lock=supplied
		origin=id
		s=R.initial(origin,lock)
	func tick(slot:=0, edge:=0, mx:=0, my:=0, ax:=1, ay:=0)->bool:
		var t:int=s.duel.tick+1
		var wire:Dictionary={"version":2,"tick":t,"actor_id":1,"move_x":mx,"move_y":my,"aim_x":ax,"aim_y":ay,"action_slot":slot,"edge":edge}
		var raw:=V.encode(wire,lock,t,s.pressed)
		var r:=R.advance(s,lock,raw)
		if not r.ok: return false
		frames.append(raw)
		s=r.state
		log.append_array(r.effects)
		return true

func ck(v:bool,msg:String)->void:
	n+=1
	if not v:
		bad+=1
		printerr("FAIL: ",msg)

func lock_of(origin:String,kit:Array,scope:="a",ruleset:=V.REGISTRY_RULESET,digest:="")->V.Lock:
	var ctx:Dictionary={"profile_id":"local_player","origin":origin,"ticket_scope":scope.repeat(64),
		"ruleset_id":ruleset,"ruleset_sha":R.rules_sha() if digest=="" else digest}
	var stamp:=V.make_stamp(ctx,kit)
	if stamp.is_empty(): return null
	return R.bind(stamp,ctx,stamp.sha)

func checked(sim:Sim,slot:=0,edge:=0,mx:=0,my:=0,ax:=1,ay:=0)->void:
	ck(sim.tick(slot,edge,mx,my,ax,ay),"valid registry tick "+str(sim.s.duel.tick+1))

func rest(sim:Sim,nframes:int,mx:=0,my:=0)->void:
	for i in nframes: checked(sim,0,0,mx,my)

func wait_phase(sim:Sim,phase:String,limit:=150)->void:
	for i in limit:
		if sim.s.duel.phase==phase: return
		checked(sim)
	ck(false,"bounded phase "+phase)

func release(sim:Sim,slot:int,mx:=0,my:=0)->void: checked(sim,slot,V.RELEASE,mx,my)

func confirm_replay(sim:Sim)->void:
	var r:=R.replay(sim.origin,sim.lock,sim.frames)
	var rr:=R.replay(sim.origin,sim.lock,sim.frames)
	ck(r.ok and var_to_bytes(r)==var_to_bytes(rr) and r.state==sim.s,"identical canonical replay and live result")
	if r.ok:
		var flattened:Array=[]
		for f in r.trace: flattened.append_array(f.effects)
		ck(flattened==sim.log,"each discrete effect replayed on the same prefix")

func _initialize()->void: call_deferred("_test")
func _test()->void:
	var counter:=lock_of("counter",["guard","shove","stone_debt","break_stride"])
	var trapper:=lock_of("trapper",["mine","return_thread","false_trail","draw_snare"])
	if counter==null or trapper==null:
		ck(false,"registry locks issued")
		quit(1)
		return
	ck(counter.skill_at(3)=="break_stride" and trapper.skill_at(3)=="draw_snare","last slots resolve actual techniques")
	ck(lock_of("counter",["guard","shove","stone_debt","break_stride"],"a",V.RULESET)==null,"no leakage into retired prototype ruleset")
	ck(lock_of("counter",["guard","shove","stone_debt","break_stride"],"a",V.REGISTRY_RULESET,"b".repeat(64))==null,"registry rejects stale data SHA")
	ck(R.initial("trapper",counter).is_empty(),"lock's origin must be exact")
	var one:=Sim.new("counter",counter)
	var ordinary:=C.initial_state("counter")
	for i in 30:
		ordinary=C.step(ordinary,{"tick":i+1,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}).state
		checked(one)
	ck(var_to_bytes(one.s.duel)==var_to_bytes(ordinary),"V1 state byte-for-byte unchanged on neutral frames")
	var other:=lock_of("counter",["guard","shove","stone_debt","break_stride"],"b")
	ck(not R.advance(one.s,other,one.frames[0]).ok and not R.advance(one.s,counter,one.frames[0]).ok,"cross-ticket replay and stale frame rejected")
	checked(one,4,V.PRESS)
	ck(one.log==["pushed"] and one.s.energy==3 and one.s.duel.enemy_hp==12,"shove is implemented at registry ordinal with charge")
	checked(one,4,V.HOLD)
	ck(one.s.energy==3 and one.log.size()==1,"physical hold does not re-spend")
	release(one,4)
	checked(one,4,V.PRESS)
	ck(one.log.back()=="shove_unavailable" and one.s.energy==3,"cooldown consumes no energy")
	release(one,4)
	wait_phase(one,"warning")
	while one.s.duel.tick<one.s.duel.warn_tick+17: checked(one)
	checked(one,3,V.PRESS)
	ck(one.s.energy==5,"verified parry alone replenishes the shared charge")
	release(one,3)
	checked(one,5,V.PRESS)
	ck(one.log.back()=="debt_bank" and one.s.energy==3 and one.s.duel.riposte_until==0,"bank really sacrifices unused riposte")
	release(one,5)
	wait_phase(one,"approach")
	checked(one,5,V.PRESS)
	ck(one.log.back()=="debt_spend" and one.s.energy==3 and one.s.hold>one.s.duel.tick,"release of stored debt does not double charge")
	confirm_replay(one)

	var anchor:=Sim.new("trapper",trapper)
	checked(anchor,4,V.PRESS)
	ck(anchor.log.back()=="anchor" and anchor.s.energy==4,"anchor costs a single debit")
	release(anchor,4,-1)
	checked(anchor,4,V.PRESS)
	ck(anchor.log.back()=="return_thread_unavailable" and anchor.s.energy==4,"recast cannot skip minimum interval")
	release(anchor,4,-1)
	rest(anchor,7,-1)
	checked(anchor,4,V.PRESS)
	ck(anchor.log.back()=="recall" and anchor.s.duel.x==0 and anchor.s.energy==4 and anchor.s.duel.dash_until==0,"returns to the stored position without iframes or another energy debit")
	confirm_replay(anchor)

	var decoy:=Sim.new("trapper",trapper)
	checked(decoy,5,V.PRESS,0,0,0,1)
	release(decoy,5)
	wait_phase(decoy,"warning")
	var z:=C.hazard(decoy.s.duel)
	ck(decoy.log.has("decoy_lure") and z.y==216 and decoy.s.decoy.is_empty(),"real warning redirects once in the live test fixture")
	confirm_replay(decoy)

	for start in [10,22]:
		var stride:=Sim.new("counter",counter)
		rest(stride,start)
		checked(stride,6,V.PRESS)
		ck(stride.s.energy==4 and stride.log.back()=="stride_windup","delayed interrupt pays on first edge")
		release(stride,6)
		rest(stride,7)
		var prior_x:int=stride.s.duel.enemy_x
		checked(stride)
		if start==22:
			ck(stride.log.back()=="stride_intercept" and stride.s.duel.enemy_x==prior_x and stride.s.duel.enemy_hp==12,"moving foe is interrupted without damage")
		else:
			ck(stride.log.back()=="stride_miss" and stride.s.duel.enemy_x<prior_x and stride.s.energy==4,"too-early intercept fails and the paid foe keeps moving")
		confirm_replay(stride)

	for aim in [-1,1]:
		var snare:=Sim.new("trapper",trapper)
		checked(snare,6,V.PRESS,0,0,aim)
		ck(snare.s.snare.center.x==aim*192 and snare.s.energy==4,"directional line planted at exact location")
		release(snare,6,-1)
		while snare.s.duel.tick<56: checked(snare,0,0,-1)
		ck(snare.log.has("snare_trip")==(aim==-1) and snare.s.duel.enemy_hp==12,"actual foe crosses one direction only; no damage")
		confirm_replay(snare)
	ck(R.crosses_outward(Vector2i(-1,84),Vector2i(1,84),Vector2i.ZERO,Vector2i.RIGHT,84),"line boundary inclusive")
	ck(not R.crosses_outward(Vector2i(-1,85),Vector2i(1,85),Vector2i.ZERO,Vector2i.RIGHT,84),"beyond end never trips")
	ck(not R.crosses_outward(Vector2i(1,0),Vector2i(-1,0),Vector2i.ZERO,Vector2i.RIGHT,84),"reverse direction does not trip")
	var vault_lock:=lock_of("counter",["guard","shove","stone_debt","shoulder_vault"])
	for recover in [true,false]:
		var vault:=Sim.new("counter",vault_lock)
		wait_phase(vault,"warning")
		if recover:
			while vault.s.duel.tick<vault.s.duel.warn_tick+17: checked(vault)
			checked(vault,3,V.PRESS)
			release(vault,3)
			wait_phase(vault,"recover")
		var before_hp:int=vault.s.duel.hp
		checked(vault,6,V.PRESS)
		ck(vault.s.energy==4 and vault.s.duel.hp==before_hp and vault.s.duel.dash_until==0,"vault consumes charge without damage or dodge state")
		if recover:
			ck(vault.log.back()=="vault" and vault.s.duel.x>vault.s.duel.enemy_x,"vault crosses to the rear during recovery")
		else:
			ck(vault.log.back()=="vault_miss" and vault.s.duel.x==0 and vault.s.duel.phase=="warning","same close geometry fails during committed windup")
		confirm_replay(vault)
	var pull_lock:=lock_of("trapper",["mine","return_thread","false_trail","retract_mine"])
	for early in [true,false]:
		var pull:=Sim.new("trapper",pull_lock)
		var ordinary_trap:=Sim.new("trapper",pull_lock)
		for trial in [pull,ordinary_trap]:
			checked(trial,3,V.PRESS)
			release(trial,3,0,1 if early else 0)
			rest(trial,5 if early else 29,0,1 if early else 0)
		var old_mine_tick:int=pull.s.duel.mine_placed
		checked(pull,6,V.PRESS)
		checked(ordinary_trap)
		ck(pull.log.back()=="mine_rearmed" and pull.s.duel.mine_placed>old_mine_tick and pull.s.energy==3,"retract moves the same mine and restarts its arm time")
		release(pull,6,-1 if early else 0)
		checked(ordinary_trap,0,0,-1 if early else 0)
		for trial in [pull,ordinary_trap]:
			rest(trial,10 if early else 0,-1 if early else 0)
			while trial.s.duel.tick<49: checked(trial)
		ck(pull.s.duel.enemy_hp==(6 if early else 12) and ordinary_trap.s.duel.enemy_hp==(12 if early else 6),"moving the armed footprint helps a redirected chase but ruins a timed original hit")
		confirm_replay(pull)
	var ward_lock:=lock_of("counter",["guard","shove","stone_debt","ward_post"])
	for scenario in ["forward","reverse","late","guarded"]:
		var ward:=Sim.new("counter",ward_lock)
		if scenario!="late":
			checked(ward,6,V.PRESS,0,0,-1 if scenario=="reverse" else 1)
			release(ward,6)
		wait_phase(ward,"warning")
		var intent:=C.hazard(ward.s.duel)
		if scenario=="late":
			checked(ward,6,V.PRESS)
			release(ward,6)
		ck(ward.log.has("ward_placed") and ward.s.energy==4,"a real braced panel paid on placement")
		while ward.s.duel.tick<intent.from_tick-1: checked(ward)
		if scenario=="guarded": checked(ward,3,V.PRESS)
		else: checked(ward)
		var hp:int=12 if scenario in ["forward","guarded"] else 6
		ck(ward.s.duel.hp==hp and ward.log.has("ward_block")== (scenario=="forward"),
			"correct side blocks; reverse/late fails; ordinary guard takes priority")
		ck(C.hazard(ward.s.duel)==intent,"cover never shrinks the announced circle or changes its timing")
		confirm_replay(ward)

	var slip_lock:=lock_of("trapper",["mine","return_thread","false_trail","slip_knot"])
	for bad_route in [false,true]:
		var slip:=Sim.new("trapper",slip_lock)
		var no_line:=Sim.new("trapper",slip_lock)
		checked(slip,6,V.PRESS)
		release(slip,6,1)
		checked(no_line)
		checked(no_line,0,0,1)
		for trial in [slip,no_line]:
			rest(trial,5,1)
			if bad_route: rest(trial,6,0,1)
			wait_phase(trial,"warning")
		var kept:=C.hazard(slip.s.duel)
		ck(kept==C.hazard(no_line.s.duel),"placement has no effect on future enemy target choice")
		for trial in [slip,no_line]:
			if bad_route: rest(trial,6,0,-1)
			while trial.s.duel.tick<kept.from_tick-1: checked(trial)
			checked(trial,0,0,1)
		ck(slip.log.has("slip_tied") and slip.log.has("slip_side") and slip.s.slip.is_empty()
			and slip.s.energy==4 and slip.s.duel.y==144 and slip.s.duel.dash_until==0,"one directional crossing makes actual lateral displacement; no iframes")
		ck(slip.s.duel.hp==(6 if bad_route else 12) and no_line.s.duel.hp==(12 if bad_route else 6),
			"same knot on same tick either escapes the disk or pushes the caster back inside")
		confirm_replay(slip)
	var playground:=ArenaLab.instantiate()
	root.size=Vector2i(800,600)
	root.add_child(playground)
	playground.set_physics_process(false)
	var right:=InputEventJoypadButton.new()
	right.button_index=JOY_BUTTON_RIGHT_SHOULDER
	right.pressed=true
	playground.route(right)
	ck(playground.advance() and playground.latest=="stride_windup" and not playground.s.intercept.is_empty(),"gamepad RB starts actual counter manoeuvre")
	right.pressed=false
	playground.route(right)
	ck(playground.advance() and playground.s.pressed==V.NONE,"gamepad release reaches V2 as release")
	var change:=InputEventKey.new()
	change.physical_keycode=KEY_2
	change.pressed=true
	playground.route(change)
	var key:=InputEventKey.new()
	key.physical_keycode=KEY_V
	key.pressed=true
	playground.route(key)
	ck(playground.advance() and playground.origin=="trapper" and playground.latest=="snare_line" and playground.guide.text.contains("Растяжка"),"keyboard V places actual trapper manoeuvre")
	key.pressed=false
	playground.route(key)
	ck(playground.advance() and playground.s.pressed==V.NONE,"keyboard release reaches the V2 registry")
	# Gamepad can replace the default skill and pin a new kit, without changing the prior snapshot.
	var start:=InputEventJoypadButton.new()
	start.button_index=JOY_BUTTON_START
	start.pressed=true
	playground.route(start)
	var old_lock:V.Lock=playground.lock
	var old_state:Dictionary=playground.s.duplicate(true)
	var left:=InputEventJoypadButton.new()
	left.button_index=JOY_BUTTON_DPAD_UP
	left.pressed=true
	playground.route(left) # wrap up from X to RB
	var a_btn:=InputEventJoypadButton.new()
	a_btn.button_index=JOY_BUTTON_A
	a_btn.pressed=true
	playground.route(a_btn) # replaces RB's directional snare with the only unused technique
	ck(playground.planning and playground.draft[3]=="retract_mine" and old_lock.skill_at(3)=="draw_snare"
		and not playground.advance() and playground.s==old_state,"gamepad draft is separate and freezes current fight")
	var clean_draft:Array=playground.draft.duplicate()
	playground.draft[1]=playground.draft[0]
	playground.route(start)
	ck(playground.planning and playground.lock==old_lock and playground.s==old_state,"duplicate draft cannot mint new lock or erase old state")
	playground.draft=clean_draft
	playground.route(start)
	ck(not playground.planning and playground.lock.skill_at(3)=="retract_mine" and playground.lock.digest()!=old_lock.digest()
		and playground.s.duel.tick==0 and playground.guide.text.contains("Перетяжка"),"confirm fixes four new ordinals before starting another fight")
	var x_btn:=InputEventJoypadButton.new()
	x_btn.button_index=JOY_BUTTON_X
	x_btn.pressed=true
	playground.route(x_btn)
	ck(playground.advance() and playground.s.duel.mine_placed==1,"X plants retained basic mine")
	x_btn.pressed=false
	playground.route(x_btn)
	ck(playground.advance(),"X release")
	right.pressed=true
	playground.route(right)
	ck(playground.advance() and playground.latest=="mine_rearmed" and playground.s.duel.mine_placed==3,"RB activates Retract via configured ordinal")
	right.pressed=false
	playground.route(right)
	ck(playground.advance(),"RB release")
	playground.route(start)
	playground.route(left)
	playground.route(a_btn)
	var cancel:=InputEventJoypadButton.new()
	cancel.button_index=JOY_BUTTON_B
	cancel.pressed=true
	var confirmed:V.Lock=playground.lock
	playground.route(cancel)
	ck(not playground.planning and playground.lock==confirmed and playground.lock.skill_at(3)=="retract_mine","abandon draft cannot replace already locked kit")
	playground.launch("counter")
	playground.route(start)
	playground.route(left)
	playground.route(a_btn)
	playground.route(start)
	ck(playground.lock.skill_at(3)=="shoulder_vault" and playground.guide.text.contains("Плечевой"),"gamepad can configure new counter action as well")
	right.pressed=true
	playground.route(right)
	ck(playground.advance() and playground.latest=="vault_miss" and playground.s.energy==4,"RB is actual configured vault, not former intercept or a menu-only binding")
	# Second spare option is also controller-selectable, and physical RB routes to it.
	for id in ["counter","trapper"]:
		playground.launch(id)
		playground.route(start)
		playground.route(left)
		playground.route(a_btn)
		playground.route(start)
		var expected: String="ward_post" if id=="counter" else "slip_knot"
		ck(playground.lock.skill_at(3)==expected and not playground.planning,"sixth skill selectable into the locked fourth slot")
		right.pressed=true
		playground.route(right)
		ck(playground.advance() and playground.latest==("ward_placed" if id=="counter" else "slip_tied"),"RB operates the new registry effect after menu acceptance")
		right.pressed=false
		playground.route(right)
		ck(playground.advance(),"effect releases normally")
	playground.queue_free()
	await process_frame
	print("ACTION REGISTRY V2 checks=%d failures=%d"%[n,bad])
	quit(1 if bad else 0)
