extends SceneTree
const T:=preload("res://training/boss_false_trail/trail_replay.gd")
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
func ticket(tier:int, kit:Array=["","mine","","false_trail"], manifest:String="")->Array:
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

func wait_phase(a:Sim,phase:String,limit:=95)->bool:
	for i in limit:
		if a.s.boss.phase==phase: return true
		if not a.tick(): return false
	return false

func to(a:Sim,tick:int,move:=Vector2i.ZERO)->bool:
	while a.s.boss.tick<tick:
		if not a.tick(0,move): return false
	return true

func has(a:Sim,id:String)->bool:
	for e in a.effects:
		if e[1]==id:return true
	return false

func first(tier:int,walk_to_decoy:bool)->Sim:
	var r:=Sim.new(ticket(tier))
	var c:=Sim.new(ticket(tier))
	var snap:=r.s.duplicate(true)
	var start_plan:=T.preview(r.s,Vector2i.RIGHT)
	expect(start_plan.available and start_plan.point==Vector2i(216,0) and r.s==snap,"detached pose describes true delayed mark")
	expect(r.tick(6) and c.tick() and r.s.energy==4 and r.s.marker.at==start_plan.point
		and r.s.marker.arms==start_plan.arms_at and r.s.marker.expires==start_plan.expires_at,"actual marker consumes two and observes original coordinates")
	expect(wait_phase(r,"warning") and to(c,r.s.boss.tick),"unmodified approach arrives at same warning tick")
	var marked:=C.hazard(r.s.boss)
	var normal:=C.hazard(c.s.boss)
	expect(marked.x==216 and normal.x==0 and marked.shape==normal.shape and marked.from_tick==normal.from_tick
		and marked.until_tick==normal.until_tick and r.s.boss.enemy_x==c.s.boss.enemy_x and r.s.boss.enemy_y==c.s.boss.enemy_y,
		"target changes at fresh warning only; actual enemy pose, duration, and kind do not")
	expect(r.events.size()==1 and r.events[0].kind=="warning" and r.events[0].zone==marked and has(r,"trail_redirected")
		and r.s.marker.is_empty(),"one announced threat, final geometry emitted, mark consumed")
	if walk_to_decoy:
		for i in 9:
			r.tick(0,Vector2i.RIGHT)
			c.tick(0,Vector2i.RIGHT)
	expect(to(r,marked.from_tick) and to(c,normal.from_tick),"controlled real active tick")
	expect(r.s.boss.hp==(6 if walk_to_decoy else 12) and c.s.boss.hp==(12 if walk_to_decoy else 6)
		and r.s.boss.enemy_hp==c.s.boss.enemy_hp and r.s.boss.dash_until==c.s.boss.dash_until,"paid mark can avoid or cause six actual damage; no damage/dash bonus")
	var proved:=verify(r)
	expect(proved.ok and proved.state==r.s and proved==verify(r),"fixture inputs replay with same frozen ordinal")
	print("FALSE TRAIL tier=%d kind=%s walk=%s marked=%d control=%d at=%d"%[tier,marked.shape,str(walk_to_decoy),12-r.s.boss.hp,12-c.s.boss.hp,marked.from_tick])
	return r

func timing(tier:int)->void:
	var ref:=Sim.new(ticket(tier))
	expect(wait_phase(ref,"warning"),"baseline warning supplies exact time")
	var warn:int=ref.s.boss.warn_tick
	for on_threshold in [true,false]:
		var a:=Sim.new(ticket(tier))
		var t:int=warn-T.Arm+(0 if on_threshold else 1)
		to(a,t-1)
		var pre:=T.preview(a.s,Vector2i.RIGHT)
		expect(pre.arms_at==warn+(0 if on_threshold else 1) and a.tick(6),"paid marker on chosen readiness boundary")
		to(a,warn)
		var zone:=C.hazard(a.s.boss)
		expect(has(a,"trail_redirected")==on_threshold and zone.x==(216 if on_threshold else 0),
			"reachability is inclusive at arm tick and does not retroactively redirect an older tell")
		to(a,warn+1)
		expect(C.hazard(a.s.boss)==zone,"later prepared marker cannot alter committed zone")
	for wide in [false,true]:
		var ranged:=Sim.new(ticket(tier))
		expect(ranged.tick(6,Vector2i.ZERO,Vector2i.LEFT) and ranged.tick(0,Vector2i.RIGHT if wide else Vector2i.ZERO),
			"same far marker, one real movement step to test radius boundary")
		expect(wait_phase(ranged,"warning"),"actual boss acquires a fresh target near radius limit")
		var z:=C.hazard(ranged.s.boss)
		expect((has(ranged,"trail_out_of_range") and z.x==24 and ranged.s.boss.enemy_x+216==384) if wide else
			(has(ranged,"trail_redirected") and z.x==-216 and ranged.s.boss.enemy_x+216==360),
			"radius 360 inclusive, next legal crossing beyond 360 cannot redirect")
	var late:=ref.clone()
	var already:=C.hazard(late.s.boss)
	var before:=late.s.duplicate(true)
	var projected:=T.preview(late.s,Vector2i.RIGHT)
	expect(projected.locked and late.s==before and late.tick(6,Vector2i.DOWN),"late placement preview records a committed tell; movement preserved")
	expect(C.hazard(late.s.boss)==already and late.s.boss.y==before.boss.y+24 and late.s.marker.at==projected.point,
		"placing does not eat walk and never moves an old warning")
	var expiry:int=projected.expires_at
	late.tick(6,Vector2i.DOWN)
	expect(late.s.energy==4 and late.effects.size()==1,"HOLD cannot pay twice or overwrite point")
	late.tick()
	while late.s.boss.tick<expiry-2:
		var f:=mine_plan(late.s.boss)
		if not late.tick(0,f.move,f.aim): break
	var last:=T.preview(late.s,Vector2i.RIGHT)
	expect(last.tick==expiry-1 and not last.expired and last.reason=="marker_present","exclusive final active mark tick")
	var f:=mine_plan(late.s.boss)
	late.tick(0,f.move,f.aim)
	var pending:=T.preview(late.s,Vector2i.RIGHT)
	expect(pending.tick==expiry and pending.expired and pending.reason=="cooldown" and pending.ready_at==warn+1+T.Cooldown,"pure expiry projects cooldown at same commit tick")
	var twin:=late.clone()
	expect(late.tick(6,Vector2i.DOWN) and twin.tick(0,Vector2i.DOWN) and late.s.boss==twin.s.boss
		and late.s.marker.is_empty() and late.effects[-2]==[expiry,"trail_expired"],"expiry and unavailable placement preserve genuine walk")
	late.tick()
	while late.s.boss.tick<pending.ready_at-2:
		var w:=mine_plan(late.s.boss)
		if not late.tick(0,w.move,w.aim): break
	var final_closed:=T.preview(late.s,Vector2i.RIGHT)
	expect(final_closed.tick==pending.ready_at-1 and not final_closed.available and final_closed.reason=="cooldown","cooldown's last tick remains closed")
	late.tick()
	var ready:=T.preview(late.s,Vector2i.RIGHT)
	expect(ready.tick==pending.ready_at and ready.available and late.tick(6) and late.s.marker.at==ready.point,
		"first ready tick really places same point")

func lunge_and_finish(tier:int,safe_prefix:Sim)->void:
	var a:=safe_prefix
	while a.s.boss.outcome=="running" and a.s.boss.tick<1000:
		if a.s.boss.boss_phase==1 and a.s.boss.phase=="relocate" and a.s.pressed==0: break
		var f:=mine_plan(a.s.boss)
		if not a.tick(f.slot,f.move,f.aim):break
	expect(a.s.boss.boss_phase==1 and a.s.boss.phase=="relocate","ordinary mines still reach actual Phase II")
	if a.s.boss.boss_phase!=1 or a.s.boss.phase!="relocate":return
	var c:=a.clone()
	expect(a.tick(6) and c.tick(),"mark before actual lunge lock")
	while a.s.boss.phase!="warning" and a.s.boss.outcome=="running" and a.s.boss.tick<1000:
		var f:=mine_plan(a.s.boss)
		if not a.tick(0,f.move,f.aim) or not c.tick(0,f.move,f.aim):break
	var zone:=C.hazard(a.s.boss)
	expect(zone.get("behavior")=="lunge" and zone==C.hazard(c.s.boss) and has(a,"trail_resisted")
		and not a.s.marker.is_empty() and not T.preview(a.s,Vector2i.RIGHT).static_targetable,"actual Phase-II lunge visibly resists even an armed mark; no old target rewrite")
	if zone.get("behavior")!="lunge": return
	while a.s.boss.tick<zone.until_tick-1:
		var f:=mine_plan(a.s.boss)
		if not a.tick(0,f.move,f.aim) or not c.tick(0,f.move,f.aim):break
	expect(var_to_bytes(a.s.boss)==var_to_bytes(c.s.boss),"whole actual lunge movement and collision trace remain byte-identical")
	while a.s.boss.outcome=="running" and a.s.boss.tick<1900:
		var f:=mine_plan(a.s.boss)
		if not a.tick(f.slot,f.move,f.aim): break
	var final:=T.replay(a.args[0],a.args[1],a.args[2],a.args[3],a.args[4],a.data)
	expect(final.ok and final.state==a.s and final.state.boss.outcome=="victory","original two-phase fight still reaches actual terminal victory")
	if final.ok:
		var h:=HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(a.data)
		var wire:=h.finish().hex_encode()
		expect(final.state.boss.tick==[564,571][tier]
			and final.proof_sha==["586fa99e30215d69836dadde902a23fee03d6a5e3af639f9821ad91ba0023837",
				"8dc4d9872e4ff9005e0c1c1c30859217a68d9e8fc47c03de4e620939e946956c"][tier]
			and wire==["f94e4816b5f125ef9783e1fae4b99a411d25733bae6d018b77e2fcc083a4a50a",
				"84301340dd2e65755ec0bd5fca2953ad25a471f21955a4e98383aacdf5cf32cf"][tier],
			"exact canonical tape and terminal proof golden")
		print("FALSE TRAIL TERMINAL tier=%d tick=%d proof=%s wire=%s"%[tier,final.state.boss.tick,final.proof_sha,wire])
	expect(T.replay(a.args[0],a.args[1],a.args[2],a.args[3],a.args[4],
		a.data+PackedByteArray([2,0,0,1,40,0,0])).error=="post_terminal_frame","reject input after real terminal")

func _test()->void:
	if OS.get_cmdline_user_args().has("--catalog-must-fail"):
		expect(T.manifest()=="" and T.start({}, {}, "", {}, {}).error=="rules_or_catalog_unavailable","semantically drifted pack fails closed")
		print("STAGED BOSS FALSE TRAIL CATALOG REJECTION checks=%d failures=%d"%[checks,failed])
		quit(1 if failed else 0)
		return
	expect(T.manifest().length()==64 and T.manifest()!=Old.MANIFEST_SHA,"different pinned scope")
	var x:=ticket(0)
	var old:=ticket(0,["","mine","",""],Old.MANIFEST_SHA)
	expect(T.start(old[0],old[1],old[2],old[3],old[4]).error=="manifest_unavailable","cannot reinterpret previous battle manifest")
	var tampered:=x.duplicate(true)
	tampered[1].slots=["","false_trail","","mine"]
	expect(T.start(tampered[0],tampered[1],tampered[2],tampered[3],tampered[4]).error=="frozen_launch_mismatch","swapped ordered slots rejected")
	var foreign:=ticket(0,["","mine","","return_thread"])
	expect(T.start(foreign[0],foreign[1],foreign[2],foreign[3],foreign[4]).error=="unsupported_boss_skill","unrelated staged capability does not leak")
	var neutral:=Sim.new(x)
	var original:=C.initial_state("trapper","quarry_boss",0)
	for i in range(1,31):
		neutral.tick()
		original=C.step(original,{"tick":i,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}).state
	expect(var_to_bytes(neutral.s.boss)==var_to_bytes(original),"neutral framed inputs do not change original boss bytes")
	for tier in [0,1]:
		var heal:=first(tier,false)
		first(tier,true)
		timing(tier)
		lunge_and_finish(tier,heal)
	print("STAGED BOSS FALSE TRAIL checks=%d failures=%d"%[checks,failed])
	quit(1 if failed else 0)
