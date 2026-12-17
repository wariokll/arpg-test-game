extends SceneTree
const C:=preload("res://core/combat/fixture_combat.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const ThreadRule:=preload("res://training/boss_thread/thread_replay.gd")
const Trail:=preload("res://training/boss_false_trail/trail_replay.gd")
const Debt:=preload("res://training/boss_debt/debt_replay.gd")
var failures:=0
var checks:=0

func need(ok:bool,label:String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("SKILL CHOICE FAIL: ",label)
	return ok

class Running:
	var rules:Script
	var args:Array
	var lock:V.Lock
	var s:Dictionary={}
	var tape:=PackedByteArray()
	var events:Array=[]
	var effects:Array=[]
	var error:=""

	func _init(which:Script,origin:String,tier:int,optional:String,other:String="") -> void:
		rules=which
		var marker:Dictionary=B.new_profile("skill_choice_engineering",B.CREATE_MODE).marker
		var access:={"profile_id":"skill_choice_engineering","origin":origin,"manifest_sha":rules.manifest(),
			"graph_sha":"c".repeat(64),"eligible_ids":V.REGISTRY_WHITELIST[origin]}
		var kit:=[other,"mine" if origin=="trapper" else "guard","",optional]
		var launch:=B.freeze_launch(marker,access,{"run_id":"skill_choice_quarry","slots":kit})
		if not launch.ok:
			error=launch.error
			return
		var trial:={"run_id":"skill_choice_quarry","node":"heart","attempt":1,"route_head_sha":"a".repeat(64),
			"encounter":"quarry_boss","threat":tier}
		var issued:=B.issue(marker,launch.launch,launch.launch_sha,rules.manifest(),trial)
		if not issued.ok:
			error=issued.error
			return
		args=[marker,launch.launch,launch.launch_sha,trial,issued.ticket]
		var ready:Dictionary=rules.start(args[0],args[1],args[2],args[3],args[4])
		if not ready.ok:
			error=ready.error
			return
		lock=ready.lock
		s=ready.state

	func go(command:int=0,movement:Vector2i=Vector2i.ZERO,direction:Vector2i=Vector2i.RIGHT) -> bool:
		if not error.is_empty(): return false
		var f:Dictionary={"version":2,"tick":s.boss.tick+1,"actor_id":1,"move_x":movement.x,"move_y":movement.y,
			"aim_x":direction.x,"aim_y":direction.y,"action_slot":command,"edge":V.PRESS if command else V.NONE}
		if s.pressed!=0:
			f.action_slot=s.pressed
			f.edge=V.HOLD if command==s.pressed else V.RELEASE
		var raw:=V.encode(f,lock,f.tick,s.pressed)
		var step:Dictionary=rules.advance(s,lock,raw)
		if not step.ok:
			error=step.error
			return false
		s=step.state
		tape.append_array(raw)
		events=step.events
		for e in step.effects: effects.append([s.boss.tick,e])
		return true

	func verified() -> bool:
		if not error.is_empty() or tape.is_empty(): return false
		var r:Dictionary=rules.replay(args[0],args[1],args[2],args[3],args[4],tape,false)
		return r.ok and r.state==s and r.effects==effects

	func seen(e:String) -> bool:
		return effects.any(func(x):return x[1]==e)

	func charges_used() -> int: return 6-int(s.energy)

func play(arms:Array,slots:Array,move:Vector2i=Vector2i.ZERO,aim:Vector2i=Vector2i.RIGHT) -> bool:
	for i in arms.size():
		if not need(arms[i].go(slots[i],move,aim),"legal common-tick staged tape: "+str(arms[i].error)): return false
	return true

func same_prefix(arms:Array) -> bool:
	for a in arms:
		if not need(a.error=="" and a.s.boss==arms[0].s.boss and a.tape==arms[0].tape,
			"same lawful byte-exact prefix and actual boss state before command"): return false
	return true

func verify_all(arms:Array) -> bool:
	for a in arms:
		if not need(a.verified(),"separate actual replay bound by "+str(a.rules.manifest())): return false
	return true

func expose(arms:Array,until_tick:int,move:Vector2i=Vector2i.ZERO) -> bool:
	var commands:=[]
	for _a in arms: commands.append(0)
	while arms[0].s.boss.tick<until_tick:
		if not play(arms,commands,move): return false
	return true

func pick_traps(tier:int) -> Array:
	return [Running.new(ThreadRule,"trapper",tier,""),Running.new(ThreadRule,"trapper",tier,"return_thread"),
		Running.new(Trail,"trapper",tier,"false_trail")]

func open_mark(tier:int,walk:bool) -> bool:
	var trio:=pick_traps(tier)
	if not same_prefix(trio) or not expose(trio,4) or not same_prefix(trio): return false
	if not play(trio,[0,6,6]): return false
	var plain:Running=trio[0]
	var thread:Running=trio[1]
	var trail:Running=trio[2]
	if not need(plain.s.boss==thread.s.boss and thread.s.boss==trail.s.boss and thread.s.anchor.at==Vector2i.ZERO
		and trail.s.marker.at==Vector2i(216,0),"same t5 motion; exact paid points"): return false
	while plain.s.boss.phase!="warning" and plain.s.boss.tick<95:
		if not play(trio,[0,0,0]): return false
	var blank:=C.hazard(plain.s.boss)
	var anchor:=C.hazard(thread.s.boss)
	var decoy:=C.hazard(trail.s.boss)
	if not need(blank==anchor and not blank.is_empty() and decoy.shape==blank.shape and blank.from_tick==decoy.from_tick
		and blank.until_tick==decoy.until_tick and decoy.x==216 and trail.seen("trail_redirected"),"new published mark only retargets original timing"): return false
	if walk:
		for i in 9:
			if not play(trio,[0,0,0],Vector2i.RIGHT): return false
	if not expose(trio,blank.from_tick-1): return false
	if not play(trio,[0,6,0]): return false
	var loss:=[12-plain.s.boss.hp,12-thread.s.boss.hp,12-trail.s.boss.hp]
	var cash:=[plain.charges_used(),thread.charges_used(),trail.charges_used()]
	if not need(loss==([0,6,6] if walk else [6,6,0]) and cash==[0,2,2] and thread.seen("thread_recalled") and
		thread.s.boss.enemy_hp==plain.s.boss.enemy_hp and trail.s.boss.enemy_hp==plain.s.boss.enemy_hp,
		"front-loaded retarget has a usage benefit and avoidable vice"): return false
	if not verify_all(trio): return false
	print("SKILL CHOICE phase1 tier=",tier," walk=",walk," tick=",blank.from_tick,
		" damage empty/thread/trail=",loss," charge=",cash)
	return true

func mine_plan(s:Dictionary) -> Dictionary:
	var m:=Vector2i.ZERO
	var slot:=0
	var aim:=Vector2i(signi(s.enemy_x-s.x),signi(s.enemy_y-s.y))
	if aim==Vector2i.ZERO: aim=Vector2i.RIGHT
	if s.phase=="approach" and s.mine_placed<0 and maxi(absi(s.enemy_x-s.x),absi(s.enemy_y-s.y))>340 and s.tick+1>=s.mine_ready:
		slot=4
	var z:=C.hazard(s)
	if s.phase in ["recover","relocate"]:
		m=Vector2i(-signi(s.x),-signi(s.y))
	elif not z.is_empty() and C.contains(z,s.x,s.y):
		m=Vector2i.LEFT if z.shape=="strip" and z.half_x<z.half_y else Vector2i.DOWN
	return {"slot":slot,"move":m,"aim":aim}

func lunge(tier:int) -> bool:
	var trio:=pick_traps(tier)
	if not same_prefix(trio): return false
	var plain:Running=trio[0]
	var thread:Running=trio[1]
	var trail:Running=trio[2]
	while plain.s.boss.tick<1000 and plain.s.boss.outcome=="running":
		if plain.s.boss.boss_phase==1 and plain.s.boss.phase=="relocate" and plain.s.pressed==0: break
		var f:=mine_plan(plain.s.boss)
		if not play(trio,[f.slot,f.slot,f.slot],f.move,f.aim): return false
	if not need(plain.s.boss.phase=="relocate" and plain.s.boss.boss_phase==1,"genuine phase transition, not synthetic snapshot"): return false
	if not same_prefix(trio): return false
	var start:int=plain.s.boss.tick
	if not play(trio,[0,6,6]): return false
	for i in 6:
		if not play(trio,[0,0,0],Vector2i.RIGHT): return false
	while plain.s.boss.tick<start+65 and plain.s.boss.phase!="warning":
		if not play(trio,[0,0,0]): return false
	var z:=C.hazard(plain.s.boss)
	if not need(z.get("behavior")=="lunge" and trail.seen("trail_resisted") and z==C.hazard(thread.s.boss)
		and z==C.hazard(trail.s.boss) and plain.s.boss==trail.s.boss and plain.s.boss==thread.s.boss,
		"armed real False Trail cannot affect committed lunge or its warning"): return false
	if not expose(trio,z.from_tick-1): return false
	var head:int=plain.s.boss.hp
	if not play(trio,[0,6,0]): return false
	var loss:=[head-plain.s.boss.hp,head-thread.s.boss.hp,head-trail.s.boss.hp]
	if not need(loss==[6,0,6] and thread.seen("thread_recalled") and plain.s.boss==trail.s.boss and C.hazard(thread.s.boss)==z
		and thread.s.boss.enemy_x==plain.s.boss.enemy_x and thread.s.boss.enemy_y==plain.s.boss.enemy_y,
		"only changed player location avoids actual lunging impact"): return false
	while plain.s.boss.tick<z.until_tick-1 and plain.s.boss.outcome=="running" and thread.s.boss.outcome=="running":
		if not play(trio,[0,0,0]): return false
		if not need(plain.s.boss==trail.s.boss,"full unaffected lunge collision/pose retained by trail"): return false
	if not verify_all(trio): return false
	print("SKILL CHOICE phase2 tier=",tier," shared_prefix=",start," tick=",z.from_tick,
		" damage empty/thread/trail=",loss," charge=",[plain.charges_used(),thread.charges_used(),trail.charges_used()])
	return true

func debt_case(tier:int,walk_early:bool) -> bool:
	var ordinary:=Running.new(Debt,"counter",tier,"")
	var stored:=Running.new(Debt,"counter",tier,"stone_debt")
	var denied:=Running.new(Debt,"counter",tier,"stone_debt")
	var arms:=[ordinary,stored,denied]
	if not same_prefix(arms): return false
	while ordinary.s.boss.phase!="warning" and ordinary.s.boss.tick<95:
		if not play(arms,[0,0,0]): return false
	var first_zone:=C.hazard(ordinary.s.boss)
	if not need(not first_zone.is_empty(),"real first guardable strike"): return false
	if not expose(arms,first_zone.from_tick-1) or not play(arms,[4,4,4]) or not play(arms,[0,0,0]): return false
	if not same_prefix(arms) or not need(Debt.preview(stored.s).available,"true earned bank possibility"): return false
	var incoming_frame:int=ordinary.s.boss.tick+1
	if not play(arms,[V.SHARED_LIGHT,6,6]) or not play(arms,[0,0,0]): return false
	var lost_damage:int=stored.s.boss.enemy_hp-ordinary.s.boss.enemy_hp
	if not need(lost_damage==6 and stored.charges_used()==2 and ordinary.charges_used()==0 and
		Debt.preview(denied.s).reason=="already_committed","one paid bank relinquishes six landed damage; locked phase"): return false
	if not play(arms,[0,0,6],Vector2i.DOWN): return false
	if not need(denied.s.boss==stored.s.boss and denied.s.bank_until==stored.s.bank_until and denied.seen("debt_unavailable"),
		"rejected committed-phase spend preserves accepted movement and original boss state"): return false
	if not verify_all([denied]): return false
	var paired:=[ordinary,stored]
	while not Debt.preview(stored.s).available and stored.s.boss.tick<190:
		if not play(paired,[0,0]): return false
	var eligibility:=Debt.preview(stored.s)
	if not need(eligibility.available and eligibility.mode=="spend" and
		ordinary.s.boss.phase=="approach" and ordinary.s.boss.enemy_x==stored.s.boss.enemy_x and
		ordinary.s.boss.enemy_y==stored.s.boss.enemy_y,"same later approach geometry and actual within reach"): return false
	var hold_at:int=stored.s.boss.tick+1
	if not play(paired,[0,6]): return false
	while (stored.s.boss.phase!="warning" or ordinary.s.boss.phase!="warning") and stored.s.boss.tick<200:
		if not play(paired,[0,0]): return false
	var unheld:=C.hazard(ordinary.s.boss)
	var held:=C.hazard(stored.s.boss)
	if not need(not unheld.is_empty() and not held.is_empty() and held.from_tick-unheld.from_tick==Debt.Hold
			and held.until_tick-unheld.until_tick==Debt.Hold and held.x==unheld.x and held.y==unheld.y
			and held.shape==unheld.shape,"same fresh threat, elapsed hold only"): return false
	var from_tick:int=unheld.from_tick-(10 if walk_early else 0)
	if from_tick<stored.s.boss.tick:
		# A missing common horizon is not a loss and may not be repaired after inspection.
		if not verify_all(paired): return false
		print("SKILL CHOICE debt tier=",tier," early_walk=UNAVAILABLE frozen_start=",from_tick,
			" both_tells_by=",stored.s.boss.tick," active_ticks=",[unheld.from_tick,held.from_tick])
		return true
	if not expose(paired,from_tick): return false
	var away:=Vector2i.LEFT if held.shape=="strip" and held.half_x<held.half_y else Vector2i.DOWN
	for i in 10:
		if not play(paired,[0,0],away): return false
	if not expose(paired,held.from_tick): return false
	var loss:=[12-ordinary.s.boss.hp,12-stored.s.boss.hp]
	if not need(loss==([0,0] if walk_early else [6,0]) and stored.s.boss.enemy_hp-ordinary.s.boss.enemy_hp==6
			and ordinary.charges_used()==0 and stored.charges_used()==2,
			"late movement can use bought time; early movement disproves mandatory banking"): return false
	if not verify_all(paired): return false
	print("SKILL CHOICE debt tier=",tier," early_walk=",walk_early," banked_on=",incoming_frame,
		" hold_on=",hold_at," active_ticks=",[unheld.from_tick,held.from_tick],
		" incoming plain/debt=",loss," boss damage relinquished=",lost_damage," charge=",
		[ordinary.charges_used(),stored.charges_used()])
	return true

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or FileAccess.get_sha256(args[0])!="11613d3026e5619b1844c78233e8ba12891e3d79f837dc0b7e29b0b52fb88254":
		printerr("protocol checksum required; this comparative run has no match seeds")
		quit(2); return
	var mixed_thread:=Running.new(ThreadRule,"trapper",0,"return_thread","false_trail")
	var mixed_trail:=Running.new(Trail,"trapper",0,"false_trail","return_thread")
	if not need(mixed_thread.error=="unsupported_boss_skill" and mixed_trail.error=="unsupported_boss_skill",
			"mutually unavailable in either staged manifest, even when placed on different physical slots"):
		quit(1); return
	for tier in [0,1]:
		if not open_mark(tier,false) or not open_mark(tier,true) or not lunge(tier) or not debt_case(tier,false) or not debt_case(tier,true):
			quit(1); return
	print("QUARRY STAGED CHOICES checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)

func _initialize() -> void:
	call_deferred("_run")
