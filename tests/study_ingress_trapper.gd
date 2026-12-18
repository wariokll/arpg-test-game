extends SceneTree
const Trial:=preload("res://training/ingress_split/host.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const R:=preload("res://training/ingress_split/rules.gd")
var host:Trial
func _initialize()->void: call_deferred("_main")
func button(code:int)->void:
	for down:bool in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.pressed=down
		e.button_index=code
		root.push_input(e,true)
func axis(code:int,val:int)->void:
	var e:=InputEventJoypadMotion.new()
	e.axis=code
	e.axis_value=val
	root.push_input(e,true)
func pick(id:String)->bool:
	var b:Button=host.desk._buttons.get(id)
	if not is_instance_valid(b) or b.disabled:
		printerr("Missing live button ",id);return false
	b.grab_focus();button(JOY_BUTTON_A)
	return true
static func policy(s:Dictionary,mode:String)->Dictionary:
	var t:int=s.tick+1
	var m:=Vector2i.ZERO
	var aim:=Vector2i.RIGHT
	var a:=0
	var z:=C.hazard(s)
	if mode=="axis":
		if s.x<0:m.x=1
		if s.mine_placed<0 and t>=s.mine_ready and s.x==0:a=C.PLACE
	else:
		var mounting:bool=s.mine_placed<0 and t>=s.mine_ready
		var goal:=Vector2i(144,-48) if mounting else Vector2i(0,-192)
		# Retreat north before crossing the pillar, then use the side path.
		if s.y!=goal.y:m.y=signi(goal.y-s.y)
		elif s.x!=goal.x:m.x=signi(goal.x-s.x)
		else:
			if mounting:a=C.PLACE
		aim=Vector2i.UP
	if not z.is_empty() and s.phase=="warning" and t==z.from_tick and C.contains(z,s.x,s.y):
		m=Vector2i.ZERO
		aim=Vector2i.LEFT
		a=C.DASH
	return {"tick":t,"actor_id":1,"move_x":m.x,"move_y":m.y,"aim_x":aim.x,"aim_y":aim.y,"action_bits":a}

var count:=0
var bad:=0
func check(ok:bool,why:String)->bool:
	count+=1
	if not ok:
		bad+=1
		printerr("FAIL ",why)
	return ok
func event(events:Array,kind:String,skill:String)->bool:
	return events.any(func(e:Dictionary)->bool: return e.kind==kind and e.skill_id==skill)
func frame(t:int,x:=0,y:=0,ax:=1,ay:=0,action:=0)->Dictionary:
	return {"tick":t,"actor_id":1,"move_x":x,"move_y":y,"aim_x":ax,"aim_y":ay,"action_bits":action}
func _edges()->void:
	# Player input, then accepted collision, then placement, then enemy and hits.
	var s:=C.initial_state("trapper")
	s.x=24
	var r:=R.advance("gallery",s,frame(1,1,0,0,-1,C.PLACE))
	check(r.ok and [r.state.x,r.state.y,r.state.mine_x,r.state.mine_y,r.state.mine_placed,r.state.mine_ready]==[24,0,24,-128,1,25]
		and event(r.events,"movement_blocked","") and event(r.events,"place","mine"),"place from accepted point after pillar blocks player movement")
	s=C.initial_state("trapper")
	s.y=48
	r=R.advance("floodgate",s,frame(1,1,1,1,0,C.PLACE))
	check(r.ok and [r.state.x,r.state.y,r.state.mine_x,r.state.mine_y]==[17,48,145,48] and event(r.events,"place","mine"),
		"place after real lateral slide stays on exact bank, not raw off-bank position")
	check(not R.mount_mine("gallery",Vector2i(-10,24),Vector2i(118,24))
		and R.mount_mine("gallery",Vector2i(-10,25),Vector2i(118,25)),"sweep inclusive at pillar tangent")
	s=C.initial_state("trapper")
	s.tick=20
	s.x=72
	s.y=26
	s.enemy_x=72
	s.enemy_y=61
	s.mine_x=72
	s.mine_y=-35
	s.mine_placed=1
	s.mine_ready=25
	r=R.advance("gallery",s,frame(21))
	check(r.ok and C._mine_contains(r.state,r.state.enemy_x,r.state.enemy_y) and r.state.enemy_hp==12
		and r.state.mine_placed==1 and not event(r.events,"damage","mine"),"actual entry inside physical radius but across solid pillar: no false contact or consumption")
	s.x=127
	s.y=22
	s.enemy_x=127
	s.enemy_y=46
	r=R.advance("gallery",s,frame(21))
	check(r.ok and r.state.mine_placed==-1 and r.state.enemy_hp==6 and event(r.events,"damage","mine"),"nearby clear-ray entry within true radius consumes mine and deals actual damage")
	s.mine_placed=13 # Armed exactly on tick 21; no hit until strictly after that tick.
	r=R.advance("gallery",s,frame(21))
	check(r.ok and r.state.mine_placed==13 and r.state.enemy_hp==12 and event(r.events,"armed","mine"),"exact arm tick does not grant hit")
	var r2:=R.advance("gallery",r.state,frame(22))
	check(r2.ok and not event(r2.events,"damage","mine") and r2.state.mine_placed==13,"stationary inside after arming cannot fake a fresh contact")
	# A blocked press is observable exactly once; it is not queued or charged.
	s=C.initial_state("trapper")
	r=R.advance("gallery",s,frame(1,0,0,1,0,C.PLACE))
	r2=R.advance("gallery",r.state,frame(2,0,0,0,-1,C.PLACE))
	var release:=R.advance("gallery",r2.state,frame(3))
	var legal:=R.advance("gallery",release.state,frame(4,0,0,0,-1,C.PLACE))
	check(r.ok and event(r.events,"mine_blocked","mine") and r.state.mine_ready==1
		and r2.ok and r2.state.mine_placed==-1 and r2.events.is_empty()
		and legal.ok and legal.state.mine_placed==4 and legal.state.mine_ready==28 and event(legal.events,"place","mine"),
		"blocked edge spends nothing, holding cannot re-arm, explicit release + legal aim next press works")
	var wrong:=R.advance("floodgate",C.initial_state("trapper"),frame(1,0,0,1,0,C.GUARD))
	check(not wrong.ok and wrong.error=="unavailable_action","Trapper cannot inherit the Counter Guard")

func _room(room:String,mode:String)->bool:
	host=Trial.new()
	root.add_child(host)
	await process_frame
	if not pick("origin_trapper") or not pick("launch") or not pick("room_"+room):return check(false,"actual Trapper route")
	var t:Dictionary=host.session.challenge_ticket()
	var normal:String=host.session.A._challenge(host.session._state)
	var old:String=host.session.A.digest([R.VERSION,room,normal])
	var forged:=t.duplicate(true)
	forged.challenge=old
	if not check(t.origin=="trapper" and t.challenge==host.session.A.digest([R.TRAPPER_VERSION,room,normal])
		and t.challenge!=normal and not host.session.resume_battle(forged).ok
		and host.session._battle.is_empty(),"separate Trap content domain, typed unchanged wire, wrong old and plain challenges fail before open"):
		return false
	if not pick("fight"):return check(false,"actual Fight")
	var duel:Control=host.active_duel
	if not is_instance_valid(duel):return check(false,"actual Arena")
	duel.set_physics_process(false)
	await process_frame
	check(duel.snapshot.archetype=="trapper" and duel.snapshot.tick==0,"actual Trapper starts")
	var placed:Array=[]
	var blocked:Array=[]
	var armed:Array=[]
	var hits:Array=[]
	var taps:=0
	var final:Dictionary={}
	for i in range(1,241):
		var before:Dictionary=duel.snapshot.duplicate(true)
		var f:=policy(before,mode)
		axis(JOY_AXIS_LEFT_X,f.move_x)
		axis(JOY_AXIS_LEFT_Y,f.move_y)
		axis(JOY_AXIS_RIGHT_X,f.aim_x)
		axis(JOY_AXIS_RIGHT_Y,f.aim_y)
		if f.action_bits==C.PLACE:
			# Holding Y is not an implicit re-press. A decision retries only
			# after the reducer has seen a neutral edge / the next key tap.
			if before.prev_action!=C.PLACE:
				button(JOY_BUTTON_Y)
				taps+=1
		elif f.action_bits==C.DASH:
			button(JOY_BUTTON_B)
		if f.action_bits==C.PLACE and before.prev_action==C.PLACE:
			# Model an actual continuing held key by not resending the edge.
			# Use an explicit neutral frame, so the real adapter may retry next tick.
			f.action_bits=0
		if duel.advance_seconds(duel.DT)!=1:return check(false,"actual viewport t"+str(i))
		if duel.last_frame!=f:return check(false,"accepted InputFrame diverged from physical input t"+str(i)+" actual "+str(duel.last_frame)+" expected "+str(f))
		final=duel.snapshot.duplicate(true)
		var e:Array=duel.last_events
		if final.outcome=="running":
			if host.session._battle.state!=final:return check(false,"Session and arena reducer diverge")
		if event(e,"place","mine"):
			placed.append(i)
			var arcs:Array=duel.arena.art_commands().filter(func(op:Dictionary)->bool:return op.has("private_mine_arc"))
			var center:=Vector2i(final.mine_x,final.mine_y)
			var clear_art:=not arcs.is_empty()
			for arc:Dictionary in arcs:
				for pt:Vector2 in arc.points:
					var v:=Vector2i(duel.arena.pointer_world_at(pt,Vector2(final.x,final.y)).round())
					clear_art=clear_art and R.mine_contact(room,center,v) and C._mine_contains(final,v.x,v.y)
			check(final.mine_ready==i+24 and clear_art,"accepted placement cools down and drawn sampled radius excludes illegal contact points")
		if event(e,"mine_blocked","mine"):
			blocked.append(i)
			check(final.mine_ready==before.mine_ready and final.mine_placed==-1 and not event(e,"place","mine")
				and not duel.arena.art_commands().any(func(op:Dictionary)->bool:return op.has("private_mine_arc"))
				and duel.arena.art_commands().any(func(op:Dictionary)->bool:return op.get("private_motion")=="mine_blocked"),
				"blocked attempt gives feedback without phantom cooldown/device/arm")
		if event(e,"armed","mine"):armed.append(i)
		if event(e,"damage","mine"):
			hits.append(i)
			check(before.enemy_hp-final.enemy_hp==6 and final.mine_placed==-1,"actual mine damage consumes trap once")
		if final.outcome!="running":break
	var match_policy:=room=="gallery" and mode=="chute" or room=="floodgate" and mode=="axis"
	print("TRAPPER ",room," ",mode," final=", [final.tick,final.outcome,final.hp,final.enemy_hp]," placed=",placed," armed=",armed," hits=",hits,
		" blocked=",blocked.size()," explicit_taps=",taps)
	if match_policy:
		var exact:Array=[[9,48],[17,56],[35,119],6] if room=="gallery" else [[1,33],[9,41],[32,113],12]
		if not check(final.outcome=="victory" and final.enemy_hp==0 and not hits.is_empty() and final.tick==hits.back()
			and [placed,armed,hits,final.hp]==exact
			and host.last_submission.get("ok",false),"two lawful trap contacts, actual Host accepts terminal replay"):
			return false
		if not pick("room_beacon"):return check(false,"same actual Beacon")
		var offers:Array=host.session.view().offers.map(func(item:Dictionary)->String:return item.instance_id)
		if not check(offers==["b4475db2bf5b2e38016cca01d2083984627d33022efdc411ca4d944c96ca2555","5b54f9d4064c6e139cabd2dd818a8df632251e55938ec7c349774f2ee332cf1b"],
			"existing Beacon unchanged, no forced loot"):
			return false
		if not pick("item_"+offers[0]) or not pick("accept"):return check(false,"one real Beacon choice")
		check(host.session.is_complete() and host.session.view().owned.size()==1,"only one ordinary Beacon reward in RAM")
	else:
		check(final.tick==240 and final.outcome=="running" and final.enemy_hp==12 and placed.is_empty() and armed.is_empty()
			and hits.is_empty() and not blocked.is_empty(),"crossed policy: physical refusals preserve no mine damage")
		var crafted:Dictionary={"kind":"battle","run_id":t.run_id,"node":room,"challenge":t.challenge,"frames":host.session._battle.frames.duplicate(true)}
		check(host.session.dispatch(crafted).get("error")=="private_ingress_incomplete","same exact observed nonterminal input still cannot cross to Beacon")
	host.free()
	return true

func _main()->void:
	root.size=Vector2i(1024,720)
	_edges()
	for room:String in ["gallery","floodgate"]:
		for mode:String in ["axis","chute"]:
			if not await _room(room,mode):quit(1);return
	print("TRAPPER INGRESS checks=",count," failures=",bad)
	quit(int(bad!=0))
