extends SceneTree
const T:=preload("res://training/boss_thread/thread_replay.gd")
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const Old:=preload("res://training/expedition_v2_stage/boss_replay.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
var checks:=0
var failed:=0

func expect(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL: ",what)
func _initialize()->void: call_deferred("_test")
func ticket(tier:int, kit:Array=["","mine","","return_thread"], manifest:String="")->Array:
	if manifest=="": manifest=T.manifest()
	var mark:Dictionary=B.new_profile("thread_gate",B.CREATE_MODE).marker
	var entitled:={"profile_id":"thread_gate","origin":"trapper","manifest_sha":manifest,
		"graph_sha":"c".repeat(64),"eligible_ids":V.REGISTRY_WHITELIST.trapper}
	var launch:=B.freeze_launch(mark,entitled,{"run_id":"quarry_thread","slots":kit})
	var attempt:={"run_id":"quarry_thread","node":"heart","attempt":1,"route_head_sha":"a".repeat(64),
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
		var opened:=T.start(args[0],args[1],args[2],args[3],args[4])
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
		var next:=T.advance(s,lock,raw)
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

func verify(r:Sim)->Dictionary:
	return T.replay(r.args[0],r.args[1],r.args[2],r.args[3],r.args[4],r.data,false)

func first(tier:int,move_before:bool)->void:
	var a:=Sim.new(ticket(tier))
	expect(a.tick(6) and a.s.anchor.at==Vector2i.ZERO and a.s.energy==4,"placed real thread via V2 slot, charge once")
	var axis:=Vector2i.DOWN if tier==0 else Vector2i.LEFT
	for i in range(7): a.tick(0,axis if move_before else Vector2i.ZERO)
	for i in range(80):
		if a.s.boss.phase=="warning": break
		a.tick()
	var zone:=C.hazard(a.s.boss)
	expect(not zone.is_empty(),"original boss warns")
	if zone.is_empty(): return
	if not move_before:
		for i in 7: a.tick(0,axis)
	while a.s.boss.tick<zone.from_tick-1: a.tick()
	var p:=Vector2i(a.s.boss.x,a.s.boss.y)
	var shown:=T.preview(a.s)
	expect(shown.available and shown.landing==Vector2i.ZERO,"detached actual landing")
	expect(C.contains(zone,p.x,p.y)==move_before and C.contains(zone,shown.landing.x,shown.landing.y)!=move_before,"current and anchor are on opposite hazard sides")
	var control:=a.clone()
	var h:int=a.s.boss.hp
	expect(a.tick(6) and control.tick(),"paired actual active tick executes")
	var delta:int=h-a.s.boss.hp
	var ordinary:int=h-control.s.boss.hp
	expect((delta==0 and ordinary>0) if move_before else (delta>0 and ordinary==0),"same active boss frame: well placed thread dodges, bad location eats real damage")
	expect(C.hazard(a.s.boss)==C.hazard(control.s.boss) and a.s.boss.enemy_hp==control.s.boss.enemy_hp
		and a.s.boss.dash_until==control.s.boss.dash_until and a.s.energy==4 and a.s.anchor.is_empty(),"exact zone, no new boss damage or iframes, no recast cost")
	expect(a.effects.back()[1]=="thread_recalled" and a.s.thread_ready==zone.from_tick+T.Cooldown,"cooldown uses the real active tick")
	var proof:=verify(a)
	expect(proof.ok and proof.state==a.s and proof==verify(a),"same genuine V2 prefix replays bit-exact")
	print("THREAD MATCH tier=%d phase=I shape=%s setup=%s recall=%d control=%d at=%d"%[tier,zone.shape,str(move_before),delta,ordinary,zone.from_tick])

func mine_plan(s:Dictionary)->Dictionary:
	var move:=Vector2i.ZERO
	var intended:=0
	var aim:=Vector2i(signi(s.enemy_x-s.x),signi(s.enemy_y-s.y))
	if aim==Vector2i.ZERO: aim=Vector2i.RIGHT
	var span:=maxi(absi(s.enemy_x-s.x),absi(s.enemy_y-s.y))
	var z:=C.hazard(s)
	if s.phase=="approach" and s.mine_placed<0 and span>340 and s.tick+1>=s.mine_ready:
		intended=4
	if s.phase in ["recover","relocate"]:
		move=Vector2i(-signi(s.x),-signi(s.y))
	elif not z.is_empty() and C.contains(z,s.x,s.y):
		move=Vector2i.LEFT if z.shape=="strip" and z.half_x<z.half_y else Vector2i.DOWN
	return {"slot":intended,"move":move,"aim":aim}

func baseline(tier:int)->Sim:
	var a:=Sim.new(ticket(tier))
	while a.s.boss.outcome=="running" and a.s.boss.tick<1000:
		if a.s.boss.boss_phase==1 and a.s.boss.phase=="relocate" and a.s.pressed==0:
			return a
		var f:=mine_plan(a.s.boss)
		if not a.tick(f.slot,f.move,f.aim): break
	return a

func second(tier:int)->void:
	var seed:=baseline(tier)
	expect(seed.error=="" and seed.s.boss.boss_phase==1 and seed.s.boss.phase=="relocate","normal mines reach real phase II")
	if seed.s.boss.boss_phase!=1 or seed.s.boss.phase!="relocate": return
	# Frozen vector, independently reproducible without searching in the test:
	# anchor on first relocation step; release + six steps right; wait for lunge.
	var c:=seed.clone()
	expect(c.tick(6),"fixed real phase-II arm")
	for i in 6: c.tick(0,Vector2i.RIGHT)
	for i in 60:
		if c.s.boss.phase=="warning" or c.s.boss.outcome!="running": break
		c.tick()
	var zone:=C.hazard(c.s.boss)
	var is_lunge:bool=zone.get("behavior")=="lunge"
	expect(is_lunge and not c.s.anchor.is_empty(),"original phase-II lunge after fixed movement")
	if not is_lunge or c.s.anchor.is_empty(): return
	while c.s.boss.tick<zone.from_tick-1: c.tick()
	var shown:=T.preview(c.s)
	expect(shown.available and not C.contains(zone,shown.landing.x,shown.landing.y) and C.contains(zone,c.s.boss.x,c.s.boss.y),
		"frozen witness lands outside original committed phase-II lunge")
	var w:=c.clone()
	var before:int=c.s.boss.hp
	expect(c.tick(6) and w.tick() and c.s.boss.hp==before and w.s.boss.hp==before-6,"fixed phase-II branch avoids six actual damage")
	expect(c.s.boss.enemy_x==w.s.boss.enemy_x and c.s.boss.enemy_y==w.s.boss.enemy_y
		and C.hazard(c.s.boss)==C.hazard(w.s.boss),"real boss lunge movement and committed strip remain identical")
	var first_proof:=verify(c)
	expect(first_proof.ok and first_proof==verify(c),"real phase-II prefix deterministic")
	print("THREAD LUNGE tier=%d tick=%d avoided=%d"%[tier,c.s.boss.tick,c.s.boss.hp-w.s.boss.hp])
	while c.s.boss.outcome=="running" and c.s.boss.tick<1200:
		var f:=mine_plan(c.s.boss)
		if not c.tick(f.slot,f.move,f.aim): break
	var proof:=T.replay(c.args[0],c.args[1],c.args[2],c.args[3],c.args[4],c.data)
	expect(proof.ok and proof.state.boss.outcome=="victory" and proof.state==c.s,"new thread branch continues under original boss rules to a full victory")
	var expected_hash: String = ["4905f53a501ade557be4fa09fcea5c8934d65042613d5631055c1f0c866ef613",
		"9095ab3f8d150086e19193679854ebb0b280b6e0011d9ec2b153e1ebde5ac79e"][tier]
	var raw_golden: String=["45662af30ecebb894ef7c514c3cdb946f376e5aad65ff18015c42776f5ba6f27",
		"55c7a63c2b6f0bc00455e1589be07555925717dd35b5519f5d0c26dc79caf8ac"][tier]
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(c.data)
	expect(h.finish().hex_encode()==raw_golden,"actual framed action tape remains byte-for-byte first prototype")
	expect(proof.ok and c.s.boss.tick==[599,613][tier] and proof.proof_sha==expected_hash,"frozen full V2 battle evidence golden")
	if proof.ok: print("THREAD TERMINAL tier=%d tick=%d sha=%s"%[tier,proof.state.boss.tick,proof.proof_sha])
	expect(T.replay(c.args[0],c.args[1],c.args[2],c.args[3],c.args[4],c.data+PackedByteArray([2,0,0,1,40,0,0])).error=="post_terminal_frame",
		"post-terminal command fails closed")

func blocked_moves(a:Sim, why:String)->void:
	var before:=a.s.duplicate(true)
	var plan:=T.preview(a.s)
	expect(not plan.available and plan.reason==why and a.s==before,"blocked preflight is read-only: "+why)
	var neutral:=a.clone()
	expect(a.tick(6,Vector2i.DOWN) and neutral.tick(0,Vector2i.DOWN),"both valid physical frames: "+why)
	expect(a.s.boss==neutral.s.boss and a.s.boss.y==before.boss.y+24 and a.s.energy==before.energy
		and a.effects.back()[1]=="thread_unavailable","blocked PRESS leaves real movement and resource intact: "+why)

func boundaries(tier:int)->void:
	var a:=Sim.new(ticket(tier))
	var no_special:=a.clone()
	expect(a.tick(6,Vector2i.DOWN) and no_special.tick(0,Vector2i.DOWN)
		and a.s.boss==no_special.s.boss and a.s.anchor.at==Vector2i.ZERO and a.s.boss.y==24,
		"successful plant records start point and preserves movement")
	a.tick()
	blocked_moves(a,"recast_wait")
	a.tick()
	var recall:=a.clone()
	while recall.s.boss.tick<8: recall.tick()
	var no_recall:=recall.clone()
	expect(recall.tick(6,Vector2i.DOWN) and no_recall.tick(0,Vector2i.DOWN)
		and recall.s.boss.y==0 and no_recall.s.boss.y==72,
		"successful recall alone replaces the requested walk, not the preceding setup")
	# Reach the exact expiry on the unchanged boss, without attacking.
	while a.s.boss.tick<77:
		var f:=mine_plan(a.s.boss)
		a.tick(0,f.move,f.aim)
	var last:=T.preview(a.s)
	expect(last.tick==78 and last.mode=="recall" and last.available and not last.expired and last.cooldown_until==1,
		"t78 is the last recall and old cooldown is visible")
	var before:=a.s.duplicate(true)
	expect(a.tick() and a.s.boss.tick==78 and a.s.anchor==before.anchor,"no expiry before the exclusive boundary")
	before=a.s.duplicate(true)
	var expired:=T.preview(a.s)
	expect(a.s==before and expired.tick==79 and expired.mode=="plant" and not expired.available and expired.expired
		and expired.reason=="cooldown" and expired.cooldown_until==154,"t79 read-only preview uses projected expiry and new cooldown")
	blocked_moves(a,"cooldown")
	expect(a.s.boss.tick==79 and a.s.anchor.is_empty() and a.s.thread_ready==expired.cooldown_until
		and a.effects[-2]==[79,"thread_expired"],"t79 commit equals the preflight rules without swallowing movement")
	a.tick()
	while a.s.boss.tick<152:
		var f:=mine_plan(a.s.boss)
		a.tick(0,f.move,f.aim)
	var held:=a.clone()
	var end:=T.preview(a.s)
	expect(end.tick==153 and not end.available and end.reason=="cooldown" and end.cooldown_until==154,"last cooldown tick 153")
	blocked_moves(a,"cooldown")
	held.tick()
	var ready:=T.preview(held.s)
	expect(ready.tick==154 and ready.available and ready.reason=="ready" and ready.cooldown_until==154,
		"first ready tick 154")
	expect(held.tick(6,Vector2i.DOWN) and held.s.boss.tick==154 and held.s.anchor.at==ready.landing
		and held.s.boss.y==ready.landing.y+24 and held.s.energy==2,"ready commit plants at projected point without consuming movement")

func charges(tier:int)->void:
	var a:=Sim.new(ticket(tier))
	for t in range(1,250):
		var f:=mine_plan(a.s.boss)
		var special:=6 if t in [1,9,84,92,167,175] else 0
		if not a.tick(special,f.move,f.aim):
			expect(false,"charge test fixture failed at "+str(t)+": "+a.error)
			return
	expect(a.s.boss.tick==249 and a.s.energy==0 and a.s.anchor.is_empty() and a.s.thread_ready==250,
		"three actual plants exhaust the original resource while surviving original attacks")
	blocked_moves(a,"no_charge")

func _test()->void:
	if OS.get_cmdline_user_args().has("--catalog-must-fail"):
		expect(T.manifest()=="" and T.start({}, {}, "", {}, {}).error=="rules_or_catalog_unavailable",
			"mounted pack with a semantically modified catalog fails before binding")
		print("STAGED BOSS THREAD CATALOG REJECTION checks=%d failures=%d"%[checks,failed])
		quit(1 if failed else 0)
		return
	expect(T.manifest().length()==64 and T.manifest()!=Old.MANIFEST_SHA,"separate ruleset pinned manifest")
	var args:=ticket(0)
	var opened:=T.start(args[0],args[1],args[2],args[3],args[4])
	var old:=ticket(0,["","mine","",""],Old.MANIFEST_SHA)
	expect(opened.ok and T.start(old[0],old[1],old[2],old[3],old[4]).error=="manifest_unavailable","old manifest cannot silently enable a new skill")
	var substituted:=args.duplicate(true)
	substituted[1].slots=["","return_thread","","mine"]
	expect(T.start(substituted[0],substituted[1],substituted[2],substituted[3],substituted[4]).error=="frozen_launch_mismatch","changed slot order rejected")
	var forbidden:=ticket(0,["","mine","","slip_knot"])
	expect(T.start(forbidden[0],forbidden[1],forbidden[2],forbidden[3],forbidden[4]).error=="unsupported_boss_skill","other lab abilities stay fenced")
	var wrong_threat:=args.duplicate(true)
	wrong_threat[3].threat=1
	expect(T.start(wrong_threat[0],wrong_threat[1],wrong_threat[2],wrong_threat[3],wrong_threat[4]).error=="ticket_mismatch","loadout cannot move across boss threats")
	var timing:=Sim.new(args)
	expect(timing.tick(6) and timing.tick(6) and timing.s.energy==4 and timing.effects.size()==1,
		"HOLD cannot place or spend twice")
	timing.tick()
	expect(timing.tick(6) and timing.effects.back()[1]=="thread_unavailable" and not timing.s.anchor.is_empty(),"premature recast neither moves nor clears the anchor")
	timing.tick()
	while timing.s.boss.tick<1+T.Life-1: timing.tick()
	expect(timing.s.boss.tick==78 and not T.preview(timing.s).available and not timing.s.anchor.is_empty(),"anchor preview honors exclusive deadline")
	expect(timing.tick() and timing.effects.back()[1]=="thread_expired" and timing.s.anchor.is_empty()
		and timing.s.thread_ready==79+T.Cooldown,"expiry starts a real cooldown without any receipt")
	expect(T.replay(args[0],args[1],args[2],args[3],args[4],timing.data).error=="nonterminal","unfinished test cannot issue final proof")
	var neutral:=Sim.new(args)
	var native:=C.initial_state("trapper","quarry_boss",0)
	for i in range(1,31):
		neutral.tick()
		native=C.step(native,{"tick":i,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}).state
	expect(var_to_bytes(neutral.s.boss)==var_to_bytes(native),"no new skill: exact neutral core bytes")
	for tier in [0,1]:
		boundaries(tier)
		charges(tier)
		first(tier,true)
		first(tier,false)
		second(tier)
	print("STAGED BOSS THREAD checks=%d failures=%d"%[checks,failed])
	quit(1 if failed else 0)
