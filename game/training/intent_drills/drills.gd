extends RefCounted
## Pure, fixture-only executable drills for design validation. No expedition, saves, HUD, input registration.
const C:=preload("res://core/combat/fixture_combat.gd")
const Def:=preload("res://training/intent_drills/rules.json")
static func init(origin:String, encounter:String="fixture")->Dictionary:
	if encounter!="fixture" or origin not in ["counter","trapper"]: return {}
	return {"duel":C.initial_state(origin),"bank":false,"hold_until":0,"decoy_x":0,"decoy_y":0,"expires":0,"ready":1}

static func preview(s:Dictionary,aim:Vector2i)->Dictionary:
	var d:Dictionary=s.duel
	var next:int=d.tick+1
	if d.archetype=="counter":
		var spend:bool=s.bank and d.phase=="approach"
		var earn:bool=not s.bank and next<d.riposte_until
		return {"operation":"spend" if s.bank else "bank","usable":d.outcome=="running" and (spend or earn),
			"hold_until":s.hold_until,"banked":s.bank}
	var origin:=Vector2i(d.x,d.y)
	var dy:int=int(Def.data.false_trail.diagonal if aim.x and aim.y else Def.data.false_trail.reach)
	var lim:=Vector2i(C.LIMIT,C.LIMIT)
	var target:Vector2i=(origin+aim*dy).clamp(-lim,lim)
	return {"operation":"decoy","usable":d.outcome=="running" and next>=s.ready and aim!=Vector2i.ZERO and maxi(absi(aim.x),absi(aim.y))==1,
		"placement":target,"armed":next<s.expires,"next_target":Vector2i(s.decoy_x,s.decoy_y)}

## Core normally consumes input -> moves opponent -> resolves hits. In a hold step only AI approach
## movement/target acquisition is skipped. Never applies within an existing warning or active frame.
static func held_step(d:Dictionary,f:Dictionary)->Dictionary:
	var z:=d.duplicate(true)
	var events:Array=[]
	z.tick=f.tick
	C._input(z,f,events)
	C._hits(z,f,events,d.enemy_x,d.enemy_y)
	if z.enemy_hp==0 or z.hp==0 or z.tick==C.MAX_TICK:
		z.outcome="victory" if z.enemy_hp==0 else ("death" if z.hp==0 else "draw")
		C._emit(events,z.tick,0,0,"outcome","",z.outcome,0,[])
	return {"ok":true,"state":z,"events":events,"error":""}

static func step(prior:Dictionary,frame:Dictionary,use:bool)->Dictionary:
	if prior.is_empty() or not C._valid_snapshot(prior.duel) or prior.duel.has("encounter") or prior.duel.outcome!="running" or C._validate_frame(prior.duel,frame)!="":
		return {"ok":false,"state":prior,"events":[],"lab":""}
	var s:=prior.duplicate(true)
	var d:Dictionary=s.duel
	var f:=frame.duplicate()
	var t:int=f.tick
	var marker:=""
	if t>=s.expires: s.expires=0
	if use:
		var action:=preview(s,Vector2i(f.aim_x,f.aim_y))
		f.action_bits=0
		f.move_x=0
		f.move_y=0
		if not action.usable:
			marker="unavailable"
		elif action.operation=="bank":
			d.riposte_until=0
			s.bank=true
			marker="banked"
		elif action.operation=="spend":
			s.bank=false
			s.hold_until=t+int(Def.data.stone_debt.hold_ticks)
			marker="held"
		else:
			s.decoy_x=action.placement.x
			s.decoy_y=action.placement.y
			s.ready=t+int(Def.data.false_trail.cooldown)
			s.expires=t+int(Def.data.false_trail.ttl)
			marker="planted"
	var r:=held_step(d,f) if d.phase=="approach" and t<s.hold_until else C.step(d,f)
	if not r.ok: return {"ok":false,"state":prior,"events":[],"lab":""}
	if t<s.expires:
		for e:Dictionary in r.events:
			if e.kind=="warning" and e.source==C.ENEMY and e.skill_id=="sentinel_slam":
				r.state.strike_x=s.decoy_x
				r.state.strike_y=s.decoy_y
				e.zone=C.hazard(r.state)
				s.expires=0
				marker="lured"
				break
	s.duel=r.state
	return {"ok":true,"state":s,"events":r.events,"lab":marker}
