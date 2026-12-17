extends SceneTree
const D:=preload("res://training/boss_ward/ward_replay.gd")
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const Old:=preload("res://training/expedition_v2_stage/boss_replay.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
var checks:=0
var failed:=0

func expect(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL: ",why)
func _initialize()->void: call_deferred("_test")
func ticket(tier:int, kit:Array=["","guard","","ward_post"], manifest:String="")->Array:
	if manifest=="": manifest=D.manifest()
	var mark:Dictionary=B.new_profile("ward_gate",B.CREATE_MODE).marker
	var entitled:={"profile_id":"ward_gate","origin":"counter","manifest_sha":manifest,
		"graph_sha":"c".repeat(64),"eligible_ids":V.REGISTRY_WHITELIST.counter}
	var launch:=B.freeze_launch(mark,entitled,{"run_id":"quarry_ward","slots":kit})
	var attempt:={"run_id":"quarry_ward","node":"heart","attempt":1,"route_head_sha":"a".repeat(64),
		"encounter":"quarry_boss","threat":tier}
	var issued:=B.issue(mark,launch.launch,launch.launch_sha,manifest,attempt)
	return [mark,launch.launch,launch.launch_sha,attempt,issued.ticket]

class Sim:
	var args:Array
	var lock:V.Lock
	var s:Dictionary
	var data:=PackedByteArray()
	var effects:Array=[]
	var events:Array=[]
	var error:=""
	func _init(packet:Array):
		args=packet
		var opened:=D.start(args[0],args[1],args[2],args[3],args[4])
		if not opened.ok:
			error=opened.error
			return
		lock=opened.lock
		s=opened.state
	func tick(command:=0, move:=Vector2i.ZERO, aim:=Vector2i.RIGHT)->bool:
		var f:Dictionary={"version":2,"tick":s.boss.tick+1,"actor_id":1,"move_x":move.x,"move_y":move.y,
			"aim_x":aim.x,"aim_y":aim.y,"action_slot":command,"edge":V.PRESS if command else V.NONE}
		if s.pressed:
			f.action_slot=s.pressed
			f.edge=V.HOLD if command==s.pressed else V.RELEASE
		var raw:=V.encode(f,lock,f.tick,s.pressed)
		var next:=D.advance(s,lock,raw)
		if not next.ok:
			error=next.error
			return false
		s=next.state
		data.append_array(raw)
		for e in next.effects: effects.append([s.boss.tick,e])
		events=next.events
		return true
	func clone()->Sim:
		var out:=Sim.new(args)
		out.s=s.duplicate(true)
		out.data=data.duplicate()
		out.effects=effects.duplicate(true)
		out.events=events.duplicate(true)
		return out

func verify(r:Sim,terminal_only:=false)->Dictionary:
	return D.replay(r.args[0],r.args[1],r.args[2],r.args[3],r.args[4],r.data,terminal_only)

func wait_phase(s:Sim,phase:String,limit:=145)->bool:
	for i in limit:
		if s.s.boss.phase==phase: return true
		if not s.tick(): return false
	return false

func policy(a:Sim, attack:=true)->bool:
	var s:Dictionary=a.s.boss
	var zone:=C.hazard(s)
	var next:int=s.tick+1
	var intended:=0
	if s.phase=="warning" and next==zone.from_tick and C.contains(zone,s.x,s.y):
		intended=4
	elif attack and next<s.riposte_until and s.phase!="active":
		intended=V.SHARED_LIGHT
	var aim:=Vector2i(signi(s.enemy_x-s.x),signi(s.enemy_y-s.y))
	if aim==Vector2i.ZERO: aim=Vector2i.RIGHT
	return a.tick(intended,Vector2i.ZERO,aim)


func to(a:Sim,tick:int)->bool:
	while a.s.boss.tick<tick:
		if not a.tick(): return false
	return true
func has(a:Sim,id:String)->bool:
	for e in a.effects:
		if e[1]==id: return true
	return false

func first(tier:int)->Sim:
	var baseline:=Sim.new(ticket(tier))
	expect(wait_phase(baseline,"warning"),"normal Quarry tells once")
	var z:=C.hazard(baseline.s.boss)
	var warning:int=baseline.s.boss.warn_tick
	var survivor=baseline
	for scenario in ["correct","reverse","unarmed","late","guard"]:
		var a:=Sim.new(ticket(tier))
		var c:=Sim.new(ticket(tier))
		var cast:=1
		if scenario=="unarmed": cast=warning-D.Arm+1
		if scenario=="late": cast=warning+1
		to(a,cast-1)
		to(c,cast-1)
		var aim:=Vector2i.LEFT if scenario=="reverse" else Vector2i.RIGHT
		var snap:=a.s.duplicate(true)
		var cue:=D.preview(a.s,aim)
		expect(cue.available and cue.center==aim*D.Reach and a.s==snap and cue.locked==(scenario=="late"),"same-world read-only cue: "+scenario)
		expect(a.tick(6,Vector2i.ZERO,aim) and c.tick() and a.s.energy==4 and a.s.ward.center==cue.center
			and a.s.ward.arms==cue.arms and a.s.ward.expires==cue.expires,"paid deployment follows exact projection: "+scenario)
		to(a,z.from_tick-1)
		to(c,z.from_tick-1)
		expect(a.s.boss==c.s.boss and C.hazard(a.s.boss)==z,"paired identical commitment and position: "+scenario)
		a.tick(4 if scenario=="guard" else 0)
		c.tick(4 if scenario in ["late","guard"] else 0)
		var own_hp:int=12 if scenario in ["correct","guard"] else 6
		var control_hp:int=12 if scenario in ["late","guard"] else 6
		expect(a.s.boss.hp==own_hp and c.s.boss.hp==control_hp and has(a,"ward_block")== (scenario=="correct"),
			"actual opportunity cost and side-specific mitigation: "+scenario)
		expect(C.hazard(a.s.boss)==C.hazard(c.s.boss) and a.s.boss.enemy_hp==c.s.boss.enemy_hp
			and a.s.boss.x==c.s.boss.x and a.s.boss.y==c.s.boss.y and a.s.boss.enemy_x==c.s.boss.enemy_x,
			"panel cannot change timing, target, damage to boss, or positions")
		if scenario=="correct":
			expect(a.s.ward.is_empty() and a.s.boss.riposte_until==0
				and a.events.any(func(e):return e.kind=="ward_block"),"single ward contact consumed, never grants ordinary riposte")
			survivor=a
		if scenario=="guard":
			expect(not a.s.ward.is_empty() and a.s.boss.riposte_until>0 and a.s.boss==c.s.boss,"ordinary parry has priority and does not spend ward")
		var replay:=verify(a)
		expect(replay.ok and replay.state==a.s and replay==verify(a),"every counterexample reproduces byte-stable: "+scenario)
		print("WARD phase=I tier=%d shape=%s case=%s hit=%d control_hit=%d at=%d"%[tier,z.shape,scenario,12-a.s.boss.hp,12-c.s.boss.hp,z.from_tick])
	return survivor

func timing(tier:int)->void:
	var base:=Sim.new(ticket(tier))
	wait_phase(base,"warning")
	var warn:int=base.s.boss.warn_tick
	var at:int=C.hazard(base.s.boss).from_tick
	var exact:=Sim.new(ticket(tier))
	to(exact,warn-D.Arm-1)
	expect(exact.tick(6) and exact.s.ward.arms==warn,"arm exact warning tick")
	to(exact,at)
	expect(has(exact,"ward_block") and exact.s.boss.hp==12,"inclusive arm time protects, preceding unarmed case does not")
	var a:=Sim.new(ticket(tier))
	var neutral:=a.clone()
	var expected:=D.preview(a.s,Vector2i.LEFT)
	expect(a.tick(6,Vector2i.DOWN,Vector2i.LEFT) and neutral.tick(0,Vector2i.DOWN)
		and a.s.boss==neutral.s.boss and a.s.ward.center==expected.center,"successfully placing keeps an ordinary walk")
	expect(a.tick(6) and a.s.energy==4 and a.effects.size()==1,"HOLD can't re-place or spend")
	a.tick()
	while a.s.boss.tick<expected.expires-2:
		if not policy(a,false):break
	var last:=D.preview(a.s,Vector2i.RIGHT)
	expect(last.tick==expected.expires-1 and last.reason=="ward_present" and not last.expired,"last active panel tick")
	policy(a,false)
	var snap:=a.s.duplicate(true)
	var expired:=D.preview(a.s,Vector2i.RIGHT)
	expect(expired.tick==expected.expires and expired.reason=="cooldown" and expired.expired and a.s==snap,
		"expiry preview projects the same phase and is immutable")
	var twin:=a.clone()
	expect(a.tick(6,Vector2i.DOWN) and twin.tick(0,Vector2i.DOWN) and a.s.boss==twin.s.boss
		and a.s.ward.is_empty() and a.effects[-2]==[expected.expires,"ward_expired"],"expiry commit/hard rejection preserve actual movement")
	a.tick()
	while a.s.boss.tick<expected.tick+D.Cooldown-2:
		if not policy(a,false):break
	var cooldown:=D.preview(a.s,Vector2i.RIGHT)
	expect(cooldown.tick==expected.tick+D.Cooldown-1 and cooldown.reason=="cooldown","last cooldown tick disallows")
	policy(a,false)
	var ready:=D.preview(a.s,Vector2i.RIGHT)
	expect(ready.tick==expected.tick+D.Cooldown and ready.available and a.tick(6) and a.s.ward.center==ready.center,
		"first available tick places same point")

func second(tier:int,a:Sim)->void:
	while a.s.boss.outcome=="running" and a.s.boss.tick<1250:
		if a.s.boss.boss_phase==1 and a.s.boss.phase=="relocate" and a.s.pressed==0:break
		if not policy(a):break
	expect(a.s.boss.boss_phase==1 and a.s.boss.phase=="relocate","ordinary hits reach genuine phase II")
	if a.s.boss.boss_phase!=1 or a.s.boss.phase!="relocate":return
	var unmodified:=a.clone()
	expect(a.tick(6) and unmodified.tick() and a.s.energy==2,"real pre-lunge panel placed")
	expect(wait_phase(a,"warning") and to(unmodified,a.s.boss.tick),"same next warning each way")
	var z:=C.hazard(a.s.boss)
	expect(z.get("behavior")=="lunge" and z==C.hazard(unmodified.s.boss) and not D.preview(a.s,Vector2i.RIGHT).attack_eligible,
		"cue explicitly refuses lunge")
	if z.get("behavior")!="lunge":return
	var hp:int=a.s.boss.hp
	to(a,z.until_tick-1)
	to(unmodified,z.until_tick-1)
	expect(a.s.boss.hp==hp-6 and var_to_bytes(a.s.boss)==var_to_bytes(unmodified.s.boss) and not a.s.ward.is_empty()
		and not a.effects.has([z.from_tick,"ward_block"]),"actual lunge motion and HP are identical; shield not consumed")
	while a.s.boss.outcome=="running" and a.s.boss.tick<1600:
		if not policy(a):break
	var proof:=verify(a,true)
	expect(proof.ok and proof.state==a.s and proof.state.boss.outcome=="victory","original actual two-phase fight goes to terminal victory")
	if proof.ok:
		var h:=HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(a.data)
		var wire:=h.finish().hex_encode()
		expect(proof.state.boss.tick==[569,576][tier]
			and proof.proof_sha==["f3b3a02be4fff9a20bd9fba3bbe9c63d33692442b77ff4236726be38dd4fa307",
				"7e81ebbb3c5d1f45eaaa917069276c654ddcca1f759a08dede6000801b020145"][tier]
			and wire==["670e93861c774340d9e0be5254f812d2a33e347273d205e39a1e645cd4b21b76",
				"75eab8ec52cb80cf2b3f0fad0b9b9a1d46fcaa4ba0d9dc37edcefc5f896c6511"][tier],
			"manifest-bound terminal and canonical tape are pinned")
		print("WARD TERMINAL tier=%d tick=%d proof=%s wire=%s"%[tier,proof.state.boss.tick,proof.proof_sha,wire])
	expect(D.replay(a.args[0],a.args[1],a.args[2],a.args[3],a.args[4],
		a.data+PackedByteArray([2,0,0,1,40,0,0])).error=="post_terminal_frame","post-terminal input rejected")

func _test()->void:
	if OS.get_cmdline_user_args().has("--catalog-must-fail"):
		expect(D.manifest()=="" and D.start({}, {}, "", {}, {}).error=="rules_or_catalog_unavailable","modified package refuses before binding")
		print("STAGED BOSS WARD CATALOG REJECTION checks=%d failures=%d"%[checks,failed])
		quit(1 if failed else 0)
		return
	expect(D.manifest().length()==64 and D.manifest()!=Old.MANIFEST_SHA,"separate frozen scope")
	var x:=ticket(0)
	var old:=ticket(0,["","guard","",""],Old.MANIFEST_SHA)
	expect(D.start(old[0],old[1],old[2],old[3],old[4]).error=="manifest_unavailable","old manifest cannot turn on ward")
	var changed:=x.duplicate(true)
	changed[1].slots=["","ward_post","","guard"]
	expect(D.start(changed[0],changed[1],changed[2],changed[3],changed[4]).error=="frozen_launch_mismatch","changed slot order rejected")
	var foreign:=ticket(0,["","guard","","stone_debt"])
	expect(D.start(foreign[0],foreign[1],foreign[2],foreign[3],foreign[4]).error=="unsupported_boss_skill","no creep between independent staged abilities")
	expect(D.covers(Vector2i(0,72),Vector2i(144,72),Vector2i(72,0),Vector2i.RIGHT)
		and not D.covers(Vector2i(0,73),Vector2i(144,73),Vector2i(72,0),Vector2i.RIGHT)
		and not D.covers(Vector2i(72,0),Vector2i(144,0),Vector2i(72,0),Vector2i.RIGHT),"exact finite width and side geometry")
	var a:=Sim.new(x)
	var neutral:=C.initial_state("counter","quarry_boss",0)
	for i in range(1,31):
		a.tick()
		neutral=C.step(neutral,{"tick":i,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}).state
	expect(var_to_bytes(a.s.boss)==var_to_bytes(neutral),"unchanged ordinary V1 input path")
	for tier in [0,1]:
		var survived:=first(tier)
		timing(tier)
		second(tier,survived)
	print("STAGED BOSS WARD checks=%d failures=%d"%[checks,failed])
	quit(1 if failed else 0)
