extends RefCounted
## Pure laboratory wrapper. Do not feed this snapshot or laboratory inputs into
## the expedition. C.step owns its own events/timing; no rules registered globally.
const C := preload("res://core/combat/fixture_combat.gd")
const Def := preload("res://training/skill_pair/pair.json")

static func init(origin: String, encounter: String = "fixture") -> Dictionary:
	var duel := C.initial_state(origin,encounter)
	if duel.is_empty():
		return {}
	return {"duel":duel,"ready":1,"charge":int(Def.data.shove.cap) if origin=="counter" else 0,
		"anchor_tick":-1,"mark_x":0,"mark_y":0}

## Digital-aim 90 degree front cone with a hard radial range. The central line
## in preview connects the live target to its actual clamped pushed location.
static func shape(s: Dictionary, aim: Vector2i) -> Dictionary:
	var d: Dictionary = s.duel
	var actor := Vector2i(d.x,d.y)
	if d.archetype=="trapper":
		var expired: bool = s.anchor_tick >= 0 and d.tick+1 >= s.anchor_tick+int(Def.data.return_thread.duration)
		var marked: bool = s.anchor_tick >= 0 and not expired
		return {"kind":"thread","from":actor,"to":Vector2i(s.mark_x,s.mark_y) if marked else actor,
			"marked":marked,"tick":d.tick+1,"usable":d.outcome=="running" and not expired and d.tick+1>=s.ready and d.tick+1>=d.dash_until}
	var origin := Vector2i(d.enemy_x,d.enemy_y)
	var delta := origin-actor
	var reach := int(Def.data.shove.reach)
	var forward:int = aim.x*delta.x + aim.y*delta.y
	var across := absi(aim.x*delta.y-aim.y*delta.x)
	var hit:bool = (aim!=Vector2i.ZERO and maxi(absi(aim.x),absi(aim.y))==1 and delta.length_squared()<=reach*reach
		and forward>0 and across<=forward and d.phase in ["approach","recover"] and d.get("encounter")!="quarry_boss")
	var dist := int(Def.data.shove.diagonal_push if aim.x!=0 and aim.y!=0 else Def.data.shove.push)
	var limit := Vector2i(C.LIMIT,C.LIMIT)
	var target := (origin+aim*dist).clamp(-limit,limit) if hit else origin
	return {"kind":"push","from":origin,"to":target,"contact":hit and target!=origin,
		"tick":d.tick+1,"usable":d.outcome=="running" and d.tick+1>=s.ready and d.tick+1>=d.dash_until and s.charge>=int(Def.data.shove.cost)}

## 'use' means one edge, never a held button. An attempted lab action consumes
## the character's normal action and movement for that tick, even on a whiff.
static func step(prior: Dictionary, frame: Dictionary, use: bool) -> Dictionary:
	var before: Dictionary = prior.duel
	if before.outcome!="running" or C._validate_frame(before,frame)!="":
		return {"ok":false,"state":prior,"events":[],"lab":""}
	var s := prior.duplicate(true)
	var d: Dictionary = s.duel
	var f := frame.duplicate()
	var t: int = f.tick
	var info := ""
	if s.anchor_tick>=0 and t>=s.anchor_tick+int(Def.data.return_thread.duration):
		s.anchor_tick = -1
		s.ready = t+int(Def.data.return_thread.cooldown)
		info = "expired"
	if use:
		f.move_x=0
		f.move_y=0
		f.action_bits=0
		var p := shape(s,Vector2i(f.aim_x,f.aim_y))
		if not p.usable:
			info = "unavailable"
		elif d.archetype=="counter":
			s.charge -= int(Def.data.shove.cost)
			s.ready = t+int(Def.data.shove.cooldown)
			if p.contact:
				d.enemy_x = p.to.x
				d.enemy_y = p.to.y
				info="pushed"
			else:
				info="whiff"
		elif s.anchor_tick<0:
			s.anchor_tick=t
			s.mark_x=d.x
			s.mark_y=d.y
			s.ready=t+int(Def.data.return_thread.recast_delay)
			info="planted"
		else:
			d.x=s.mark_x
			d.y=s.mark_y
			s.anchor_tick=-1
			s.ready=t+int(Def.data.return_thread.cooldown)
			info="recalled"
	var result := C.step(d,f)
	if not result.ok:
		return {"ok":false,"state":prior,"events":[],"lab":""}
	s.duel=result.state
	for e: Dictionary in result.events:
		if e.kind=="parry" and d.archetype=="counter":
			s.charge=int(Def.data.shove.cap)
	return {"ok":true,"state":s,"events":result.events,"lab":info}
