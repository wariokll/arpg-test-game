extends SceneTree
const S:=preload("res://training/pathfinder_shot/shot_lab.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
var checks:=0
var bad:=0

func _initialize()->void:
	call_deferred("_test")

func ck(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		printerr("FAIL pathfinder: ",what)
	return ok

func f(t:int, m:=Vector2i.ZERO, aim:=Vector2i.RIGHT, action:=0, fire:=false)->Dictionary:
	return {"lab_version":1,"tick":t,"actor_id":C.PLAYER,"move_x":m.x,"move_y":m.y,"aim_x":aim.x,"aim_y":aim.y,"action_bits":action,"shoot":fire}

func idle(count:int)->Array:
	var out:Array=[]
	for i:int in range(1,count+1):out.append(f(i))
	return out

func damage(r:Dictionary,skill:String)->Array[int]:
	var out:Array[int]=[]
	for e:Dictionary in r.get("events",[]):
		if e.kind=="damage" and e.target==C.ENEMY and e.skill_id==skill:out.append(e.tick)
	return out

func run_same(tape:Array, label:String)->Dictionary:
	var r:=S.replay(tape)
	ck(r.ok and r==S.replay(tape),"reconstruct exact accepted trace: "+label)
	return r

func common_control(tape:Array)->void:
	var native:=C.initial_state("trapper","quarry_elite",0)
	var study:=S.start()
	for old:Dictionary in tape:
		var frame:Dictionary=old.duplicate()
		frame.erase("lab_version")
		frame.erase("shoot")
		var same:=C.step(native,frame)
		var tested:=S.step(study,old)
		if not ck(same.ok and tested.ok and same.state==tested.state.body and same.events==tested.events,			"without shot, every ordinary Core frame remains identical"):
			return
		native=same.state
		study=tested.state

func ranged()->void:
	var head:=idle(20)
	var retreat:=head.duplicate()
	var light:=head.duplicate()
	var dash_light:=head.duplicate()
	for t:int in range(21,42):
		retreat.append(f(t,Vector2i.LEFT,Vector2i.RIGHT,0,t==21))
		light.append(f(t,Vector2i.LEFT,Vector2i.RIGHT,C.LIGHT))
		dash_light.append(f(t,Vector2i.LEFT if t>=25 else Vector2i.ZERO,Vector2i.RIGHT,C.DASH if t==21 else (C.LIGHT if t==24 else 0)))
	var a:=run_same(retreat,"moving shot away from pursuit")
	var b:=run_same(light,"same retreat with ordinary Light held")
	var c:=run_same(dash_light,"strong free Dash in, Light, then retreat")
	if not ck(a.ok and b.ok and c.ok,"all matched input lanes are legal"):return
	ck(damage(a,"pathfinder_shot")==[26] and damage(b,"light").is_empty() and damage(c,"light")==[24],		"shot can tag while retreating; ordinary Dash + Light is a real successful alternate policy")
	var launch:=S.replay(retreat.slice(0,21))
	var dash_state:=S.replay(dash_light.slice(0,26))
	var shot_state:=S.replay(retreat.slice(0,26))
	ck(launch.ok and launch.state.shot.at==Vector2i(-24,0) and launch.state.shot.delta==Vector2i(72,0) 		and launch.state.body.enemy_hp==18 and launch.state.body.light_ready==37,		"simultaneous retreat precedes launch, travel is not instant, same weapon recovery")
	ck(shot_state.state.body.x==-144 and shot_state.state.body.dash_ready==1 		and dash_state.state.body.x==228 and dash_state.state.body.dash_ready==46,		"the accepted ways to hit buy different positions and Dash readiness, not a damage bonus")
	ck(a.state.body.hp==12 and b.state.body.hp==12 and c.state.body.hp==12 		and a.state.body.enemy_hp==17 and c.state.body.enemy_hp==17 and b.state.body.enemy_hp==18,		"same HP; neither successful response increases base damage beyond one")
	var contact:Array=c.events.filter(func(e:Dictionary)->bool: return e.kind=="active" and e.skill_id=="sentinel_slam")
	ck(contact.size()==1 and contact[0].tick==41 and a.state.body.enemy_x-a.state.body.x==480,		"real pursuing enemy in one lane; real committed first disk in the closer control")
	common_control(dash_light)
	print("PATHFINDER RANGED hit_shot=26 hit_dash_light=24 retreat_light=none hp=12/12/12 gap_shot=480")

func close_angle()->void:
	var head:=idle(34)
	for t:int in range(35,38):head.append(f(t,Vector2i(-1,-1)))
	var ready:=S.replay(head)
	if not ck(ready.ok and ready.state.body.phase=="warning" and ready.state.body.warn_tick==34 		and Vector2i(ready.state.body.x,ready.state.body.y)==Vector2i(-51,-51) 		and Vector2i(ready.state.body.enemy_x,ready.state.body.enemy_y)==Vector2i(144,0),		"legal real warning prefix and off-axis target; no snapshot setters"):return
	var simple:=head+[f(38,Vector2i.ZERO,Vector2i.RIGHT,C.LIGHT)]
	var light:=run_same(simple,"ordinary half-plane close hit")
	if not ck(light.ok and damage(light,"light")==[38] and light.state.body.enemy_hp==17,		"same close state: ordinary Light hits immediately without changing positions"):return
	for aim:Vector2i in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN,Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var tape:=head+[f(38,Vector2i.ZERO,aim,0,true)]
		for t:int in range(39,47):tape.append(f(t))
		var shot:=run_same(tape,"frozen close aim "+str(aim))
		if not ck(shot.ok and damage(shot,"pathfinder_shot").is_empty() and shot.state.shot.is_empty() 			and shot.state.body.enemy_hp==18 and shot.state.body.hp==12 and shot.state.body.light_ready==54,			"moving shot loses all eight legal lanes without repositioning; commits the shared recovery"):return
	var paid:=head+[f(38,Vector2i.ZERO,Vector2i.RIGHT,0,true),f(39,Vector2i.ZERO,Vector2i.RIGHT,C.LIGHT)]
	var blocked:=run_same(paid,"cannot stack fast ordinary hit with the shot")
	ck(blocked.ok and damage(blocked,"light").is_empty() and blocked.state.body.light_ready==54,"ordinary hit cannot bypass the actual shared recovery")
	print("PATHFINDER CLOSE ordinary_hit=38 shot_miss_angles=8/8 hp=12 shared_ready=54")

func negatives()->void:
	var pair:=S.start()
	var before:=pair.duplicate(true)
	ck(S.step(pair,f(1,Vector2i.ZERO,Vector2i.RIGHT,C.PLACE)).get("error")=="unsupported_lab_action",		"carrier does not expose Trapper's Mine")
	ck(not S.step(pair,f(1,Vector2i.ZERO,Vector2i.RIGHT,C.GUARD)).ok,"Counter guard cannot be called")
	ck(S.step(pair,f(1,Vector2i.ZERO,Vector2i.RIGHT,C.LIGHT,true)).get("error")=="weapon_action_conflict",		"no same-frame weapon double attack")
	ck(S.step(pair,f(1,Vector2i.ZERO,Vector2i.ZERO,0,true)).get("error")=="shot_needs_aim",		"invalid physical aim rejects")
	var wrong:=f(1,Vector2i.ZERO,Vector2i.RIGHT,0,true)
	wrong.shoot=1
	ck(S.step(pair,wrong).get("error")=="wire_shape" and pair==before,"bad typed tape leaves original state unchanged")
	var held:=idle(20)
	for t:int in range(21,42):held.append(f(t,Vector2i.LEFT,Vector2i.RIGHT,0,true))
	var r:=run_same(held,"button held through weapon recovery")
	var launches:Array=r.get("events",[]).filter(func(e:Dictionary)->bool: return e.kind=="launch" and e.skill_id=="pathfinder_shot")
	ck(launches.size()==1 and damage(r,"pathfinder_shot")==[26],"held act does not shoot again after full recovery")
	ck(S._contact(Vector2i(-40,24),Vector2i(40,24),Vector2i.ZERO,Vector2i.ZERO) 		and not S._contact(Vector2i(-40,25),Vector2i(40,25),Vector2i.ZERO,Vector2i.ZERO),		"exact inclusive swept contact and a genuine one-unit miss")
	ck(S._contact(Vector2i(-80,0),Vector2i(40,0),Vector2i(50,0),Vector2i(-50,0)),		"crossing actor and projectile are both swept; no end-only tunnelling")

func edge_prefix()->Array:
	var tape:Array=[]
	for t:int in range(1,122):
		tape.append(f(t,Vector2i.RIGHT if t<=85 else Vector2i.DOWN))
	return tape

func lab_events(r:Dictionary, kind:String, effect:String)->Array[int]:
	var out:Array[int]=[]
	for e:Dictionary in r.get("events",[]):
		if e.kind==kind and e.skill_id=="pathfinder_shot" and e.effect_id==effect:out.append(e.tick)
	return out

func edges()->void:
	# Two physically reachable shots against the stock frozen crosscut. No
	# patched body, enemy movement or hand-authored ability state.
	var hit:=edge_prefix()
	for t:int in range(122,132):
		hit.append(f(t,Vector2i.UP,Vector2i(1,1),0,t==130))
	var start_hit:=run_same(hit.slice(0,130),"near-edge hit setup")
	var after_hit:=run_same(hit,"near-edge hit full tape")
	if not ck(start_hit.ok and after_hit.ok and start_hit.state.shot.at==Vector2i(2040,648)
		and Vector2i(start_hit.state.body.enemy_x,start_hit.state.body.enemy_y)==Vector2i(2040,674)
		and start_hit.state.body.warn_tick==123 and C.hazard(start_hit.state.body).from_tick==147,
		"legal edge hit setup: stationary real crosscut during the shot"):
		return
	print("PATHFINDER EDGE HIT observed=",damage(after_hit,"pathfinder_shot")," expires=",lab_events(after_hit,"expire","arena_edge"))
	ck(damage(after_hit,"pathfinder_shot")==[131] and lab_events(after_hit,"expire","arena_edge").is_empty()
		and after_hit.state.body.enemy_hp==start_hit.state.body.enemy_hp-1 and after_hit.state.shot.is_empty(),
		"contact before the first edge counts on a tick whose nominal end is outside")
	var miss:=edge_prefix()
	for t:int in range(122,129):miss.append(f(t,Vector2i.UP))
	for t:int in range(129,133):miss.append(f(t))
	miss.append(f(133,Vector2i.LEFT))
	miss.append(f(134,Vector2i(1,1),Vector2i(1,-1),0,true))
	miss.append(f(135))
	var start_miss:=run_same(miss.slice(0,134),"legal exit-only edge setup")
	var after_miss:=run_same(miss,"edge exit full tape")
	if not ck(start_miss.ok and after_miss.ok and start_miss.state.shot.at==Vector2i(2033,713)
		and Vector2i(start_miss.state.body.enemy_x,start_miss.state.body.enemy_y)==Vector2i(2040,674)
		and start_miss.state.body.warn_tick==123,"same genuine enemy and warning at the alternative angle"):
		return
	ck(S._contact(Vector2i(2033,713),Vector2i(2084,662),Vector2i(2040,674),Vector2i(2040,674)),
		"the unchecked whole segment would contact only after leaving the arena")
	print("PATHFINDER EDGE EXIT observed=",damage(after_miss,"pathfinder_shot")," expires=",lab_events(after_miss,"expire","arena_edge"))
	ck(damage(after_miss,"pathfinder_shot").is_empty() and lab_events(after_miss,"expire","arena_edge")==[135]
		and after_miss.state.body.enemy_hp==start_miss.state.body.enemy_hp and after_miss.state.shot.is_empty(),
		"clean exit expires once; no contact beyond the edge")

func fractional_edges()->void:
	var a:=Vector2i(2040,648)
	var b:=Vector2i(2091,699)
	var cut:=S._edge_fraction(a,b)
	var e0:=Vector2i(2040,688)
	var e1:=Vector2i(2040,664)
	ck(cut==Vector2i(8,51) and not S._contact(a,b,e0,e1,cut.x,cut.y)
		and S._contact(a,b,e0,e1) and S._contact(a,Vector2i(2048,656),e0,e1),
		"both moving participants are truncated at the same fractional time; clipping only the projectile makes a false hit")
	var tangent:=Vector2i(2048,672)
	ck(S._contact(a,Vector2i(2091,648),tangent,tangent,8,51)
		and not S._contact(a,Vector2i(2091,648),tangent+Vector2i.DOWN,tangent+Vector2i.DOWN,8,51),
		"exact inclusive tangent at first edge; one unit outside misses")
	ck(S._edge_fraction(Vector2i(2043,2046),Vector2i(2094,2097))==Vector2i(2,51)
		and S._edge_fraction(Vector2i(-2045,-2042),Vector2i(-2096,-2093))==Vector2i(3,51)
		and S._edge_fraction(Vector2i(2048,0),Vector2i(2120,0))==Vector2i(0,72),
		"first axis wins at either corner; outward shot from edge has zero interval")

func _test()->void:
	ranged()
	close_angle()
	negatives()
	edges()
	fractional_edges()
	print("PATHFINDER SHOT LAB checks=%d failures=%d"%[checks,bad])
	quit(0 if bad==0 else 1)
