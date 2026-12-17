extends RefCounted
## Pure fixture-only training, no wall clock, ticket minting or campaign adapter.
const C:=preload("res://core/combat/fixture_combat.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const RULES:=preload("res://training/action_registry/rules.json")
const COMMON_BITS := {"light":C.LIGHT,"dash":C.DASH,"guard":C.GUARD,"mine":C.PLACE}

static func _canonical(v:Variant)->String:
	if typeof(v)==TYPE_DICTIONARY:
		var keys:Array=v.keys()
		keys.sort()
		var rows:=PackedStringArray()
		for k in keys: rows.append(JSON.stringify(k)+":"+_canonical(v[k]))
		return "{"+",".join(rows)+"}"
	return JSON.stringify(v)

static func rules_sha()->String:
	return ("arpg/training/actions/1\n"+_canonical(RULES.data)+"\n").sha256_text()

static func bind(stamp:Variant,context:Dictionary,expected_sha:String)->V.Lock:
	if context.get("ruleset_id")!=V.REGISTRY_RULESET or context.get("ruleset_sha")!=rules_sha(): return null
	return V.validate_lock(stamp,context,expected_sha)

## Only the isolated fixture is implemented. No authority-compatible snapshot is exposed.
static func initial(origin:String, lock:V.Lock)->Dictionary:
	if lock==null or lock.digest()=="": return {}
	if lock.origin_id()!=origin: return {}
	# Lock is only useful for this registry if it has this pinned implementation hash.
	if lock.ruleset_id()!=V.REGISTRY_RULESET or lock.ruleset_sha()!=rules_sha(): return {}
	var core:=C.initial_state(origin)
	if core.is_empty(): return {}
	return {"duel":core,"stamp_sha":lock.digest(),"pressed":0,"energy":int(RULES.data.energy.maximum),
		"ready":{},"anchor":{},"debt":false,"hold":0,"decoy":{},"intercept":{},"snare":{}}

static func _actor(s:Dictionary)->Vector2i:
	return Vector2i(s.x,s.y)
static func _enemy(s:Dictionary)->Vector2i:
	return Vector2i(s.enemy_x,s.enemy_y)
static func _dot(a:Vector2i,b:Vector2i)->int:
	return a.x*b.x+a.y*b.y
static func _cross(a:Vector2i,b:Vector2i)->int:
	return a.x*b.y-a.y*b.x
static func _aimed(delta:Vector2i, aim:Vector2i, radius:int)->bool:
	return delta.length_squared()<=radius*radius and _dot(delta,aim)>0 and absi(_cross(aim,delta))<=_dot(delta,aim)
static func _offset(a:Vector2i,aim:Vector2i,straight:int,diag:int)->Vector2i:
	var lim:=Vector2i(C.LIMIT,C.LIMIT)
	return (a+aim*(diag if aim.x!=0 and aim.y!=0 else straight)).clamp(-lim,lim)

## Exact rational segment crossing test, written without float error.
## Width is measured in world units along the perpendicular digital axis.
static func crosses_outward(from:Vector2i,to:Vector2i,center:Vector2i,aim:Vector2i,half_width:int)->bool:
	if aim==Vector2i.ZERO or half_width<0: return false
	var a:=from-center
	var b:=to-center
	var p:=_dot(a,aim)
	var q:=_dot(b,aim)
	if p>=0 or q<0: return false
	var denom:=q-p
	var cross_num:=_cross(aim,a)*q-_cross(aim,b)*p
	return cross_num*cross_num<=half_width*half_width*aim.length_squared()*denom*denom

static func _actions(s:Dictionary,result:Array,t:int)->void:
	var rules:Dictionary=RULES.data.skills
	if not s.anchor.is_empty() and t>=s.anchor.expires:
		s.anchor={}
		s.ready["return_thread"]=t+int(rules.return_thread.cooldown)
		result.append("anchor_expired")
	for key in ["decoy","snare"]:
		if not s[key].is_empty() and t>=s[key].expires:
			s[key]={}
			result.append(key+"_expired")

static func preview(s:Dictionary,skill:String,aim:Vector2i)->Dictionary:
	if skill not in RULES.data.skills: return {}
	var d:Dictionary=s.duel
	var r:Dictionary=RULES.data.skills[skill]
	var t:int=d.tick+1
	var mode:="start"
	var payable:=true
	var can:=t>=int(s.ready.get(skill,0))
	var needs_aim:=skill in ["shove","false_trail","break_stride","draw_snare"]
	if needs_aim and aim==Vector2i.ZERO: can=false
	var out:Dictionary={"id":skill,"mode":mode,"tick":t,"cooldown_until":int(s.ready.get(skill,0)),
		"energy":s.energy,"shape":"point","from":_actor(d),"to":_actor(d)}
	match skill:
		"shove":
			out.shape="arrow"
			out.from=_enemy(d)
			out.contact=d.phase in ["approach","recover"] and _aimed(_enemy(d)-_actor(d),aim,int(r.reach))
			if out.contact: out.to=_offset(_enemy(d),aim,int(r.push),int(r.diagonal_push))
			else: out.to=out.from
		"return_thread":
			mode="recall" if not s.anchor.is_empty() else "anchor"
			if mode=="recall":
				payable=false
				can=can and t>=s.anchor.recast and t<s.anchor.expires
				out.shape="tether"
				out.to=s.anchor.at
		"stone_debt":
			mode="spend" if s.debt else "bank"
			payable=not s.debt
			can=d.phase=="approach" if s.debt else (can and t<d.riposte_until)
			out.shape="self"
		"false_trail":
			can=can and s.decoy.is_empty()
			out.to=_offset(_actor(d),aim,int(r.reach),int(r.diagonal))
		"break_stride":
			can=can and s.intercept.is_empty()
			out.shape="cone"
			out.aim=aim
			out.reach=int(r.reach)
			out.at=t+int(r.windup)
		"draw_snare":
			can=can and s.snare.is_empty()
			out.shape="directional_line"
			out.to=_offset(_actor(d),aim,int(r.reach),int(r.diagonal))
			out.aim=aim
			out.half_width=int(r.half_width)
	out.cost=int(r.cost) if payable else 0
	out.mode=mode
	out.usable=can and s.energy>=out.cost and d.outcome=="running" and t>=d.dash_until
	return out

static func _perform(s:Dictionary,shape:Dictionary,result:Array,t:int)->void:
	if not shape.usable:
		result.append(shape.id+"_unavailable")
		return
	var d:Dictionary=s.duel
	var r:Dictionary=RULES.data.skills[shape.id]
	s.energy-=shape.cost
	match shape.id:
		"shove":
			s.ready["shove"]=t+int(r.cooldown)
			if shape.contact and shape.to!=shape.from:
				d.enemy_x=shape.to.x
				d.enemy_y=shape.to.y
				result.append("pushed")
			else: result.append("shove_miss")
		"return_thread":
			if shape.mode=="anchor":
				s.anchor={"at":shape.from,"recast":t+int(r.recast_delay),"expires":t+int(r.duration)}
				result.append("anchor")
			else:
				d.x=shape.to.x
				d.y=shape.to.y
				s.anchor={}
				s.ready["return_thread"]=t+int(r.cooldown)
				result.append("recall")
		"stone_debt":
			if shape.mode=="bank":
				s.debt=true
				d.riposte_until=0
				result.append("debt_bank")
			else:
				s.debt=false
				s.ready["stone_debt"]=t+int(r.cooldown)
				s.hold=t+int(r.hold)
				result.append("debt_spend")
		"false_trail":
			s.ready["false_trail"]=t+int(r.cooldown)
			s.decoy={"at":shape.to,"expires":t+int(r.duration)}
			result.append("decoy")
		"break_stride":
			s.ready["break_stride"]=t+int(r.cooldown)
			s.intercept={"origin":shape.from,"aim":shape.aim,"release":shape.at}
			result.append("stride_windup")
		"draw_snare":
			s.ready["draw_snare"]=t+int(r.cooldown)
			s.snare={"center":shape.to,"aim":shape.aim,"expires":t+int(r.duration)}
			result.append("snare_line")

static func advance(old:Dictionary,lock:V.Lock,raw:Variant)->Dictionary:
	if old.is_empty() or lock==null or old.stamp_sha!=lock.digest():
		return {"ok":false,"error":"wrong_lock","state":old,"events":[],"effects":[]}
	var verdict:=V.decode(raw,lock,old.duel.tick+1,old.pressed)
	if not verdict.ok:
		return {"ok":false,"error":verdict.error,"state":old,"events":[],"effects":[]}
	var s:=old.duplicate(true)
	var d:Dictionary=s.duel
	var f:V.Frame=verdict.frame
	var t:=f.tick
	s.pressed=f.next_pressed
	var effects:Array=[]
	_actions(s,effects,t)
	var a:int=0
	var move:=f.move
	if f.edge in [V.PRESS,V.HOLD] and COMMON_BITS.has(f.skill_id):
		a=COMMON_BITS[f.skill_id]
	elif f.edge==V.PRESS and f.skill_id in RULES.data.skills:
		_perform(s,preview(s,f.skill_id,f.aim),effects,t)
		move=Vector2i.ZERO
	var input:Dictionary={"tick":t,"actor_id":C.PLAYER,"move_x":move.x,"move_y":move.y,
		"aim_x":f.aim.x,"aim_y":f.aim.y,"action_bits":a}
	if a in [C.DASH,C.PLACE] and f.edge==V.HOLD:
		input.action_bits=0 # both are single-edge even when subsequent frames carry the physical hold
	var before:=_enemy(d)
	var r:=_core_step(d,input,t<s.hold and d.phase=="approach")
	if not r.ok: return {"ok":false,"error":r.error,"state":old,"events":[],"effects":[]}
	s.duel=r.state
	_after(s,d,before,r.events,effects,t)
	return {"ok":true,"error":"","state":s,"events":r.events,"effects":effects}

static func _core_step(d:Dictionary,input:Dictionary,freeze:bool)->Dictionary:
	if not freeze: return C.step(d,input)
	# In the isolated approach hold only enemy motion/lock is skipped; use
	# original input, hit processing and terminal ordering.
	if not C._valid_snapshot(d) or d.outcome!="running": return {"ok":false,"error":"fixture_state"}
	var issue:=C._validate_frame(d,input)
	if issue!="": return {"ok":false,"error":issue}
	var z:=d.duplicate(true)
	var events:Array=[]
	z.tick=input.tick
	C._input(z,input,events)
	C._hits(z,input,events,d.enemy_x,d.enemy_y)
	if z.enemy_hp==0 or z.hp==0 or z.tick==C.MAX_TICK:
		z.outcome="victory" if z.enemy_hp==0 else ("death" if z.hp==0 else "draw")
		C._emit(events,z.tick,0,0,"outcome","",z.outcome,0,[])
	if events.size()>C.MAX_EVENTS: return {"ok":false,"error":"event_budget"}
	return {"ok":true,"state":z,"events":events,"error":""}

static func _after(s:Dictionary,prior:Dictionary,before:Vector2i,events:Array,effects:Array,t:int)->void:
	var d:Dictionary=s.duel
	var next:=_enemy(d)
	var charge:=0
	var costs:Dictionary=RULES.data.energy
	for e:Dictionary in events:
		if e.kind=="parry": charge+=int(costs.recharge_on_parry)
		if e.kind=="damage" and e.source==C.MINE: charge+=int(costs.recharge_on_mine_contact)
		if e.kind=="warning" and not s.decoy.is_empty() and e.skill_id=="sentinel_slam":
			d.strike_x=s.decoy.at.x
			d.strike_y=s.decoy.at.y
			e.zone=C.hazard(d)
			s.decoy={}
			effects.append("decoy_lure")
	s.energy=mini(int(costs.maximum),s.energy+charge)
	if not s.intercept.is_empty() and t==s.intercept.release:
		var p:Dictionary=s.intercept
		var point:Vector2i=p.origin
		var moving_in:bool=next.distance_squared_to(point)<before.distance_squared_to(point)
		if d.phase=="approach" and prior.phase=="approach" and moving_in and _aimed(next-point,p.aim,int(RULES.data.skills.break_stride.reach)):
			s.hold=maxi(s.hold,t+1+int(RULES.data.skills.break_stride.hold))
			effects.append("stride_intercept")
		else: effects.append("stride_miss")
		s.intercept={}
	if not s.snare.is_empty() and prior.phase=="approach" and d.phase=="approach" and crosses_outward(before,next,s.snare.center,s.snare.aim,int(RULES.data.skills.draw_snare.half_width)):
		s.snare={}
		s.hold=maxi(s.hold,t+1+int(RULES.data.skills.draw_snare.hold))
		effects.append("snare_trip")

static func replay(origin:String, lock:V.Lock, frames:Array)->Dictionary:
	var state:=initial(origin,lock)
	var trace:Array=[]
	if state.is_empty() or frames.size()>C.MAX_TICK:
		return {"ok":false,"state":state,"trace":trace,"error":"initial"}
	for frame in frames:
		var result:=advance(state,lock,frame)
		if not result.ok:
			return {"ok":false,"state":state,"trace":trace,"error":result.error}
		state=result.state
		trace.append({"state":state,"effects":result.effects,"events":result.events})
	return {"ok":true,"state":state,"trace":trace,"error":""}
