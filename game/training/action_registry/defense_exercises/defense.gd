extends RefCounted
## Isolated training-domain model. This does not register either action in V2,
## modify the expedition or persist/replay a campaign frame.
const C:=preload("res://core/combat/fixture_combat.gd")
const STANDARD_CHARGE:=6
const BRACE_COST:=2
const BRACE_WINDUP:=4
const BRACE_MAX:=14
const BRACE_COOLDOWN:=31
const UNBURDEN_COST:=3
const UNBURDEN_COOLDOWN:=38
const UNBURDEN_GUARD_LOCK:=18
const PACKET_TICK:=12
const ROOT_FROM:=4
const ROOT_UNTIL:=18
const LAST_TICK:=24
const EXERCISES:=["front","side","area","rooted_escape","rooted_guard"]
const INTENTS:=["none","brace_press","brace_hold","brace_release","unburden"]

static func initial(id:String)->Dictionary:
	if id not in EXERCISES: return {}
	return {"exercise":id,"duel":C.initial_state("counter"),"clock":0,"energy":STANDARD_CHARGE,
		"brace":{},"held":false,"brace_ready":1,"unburden_ready":1,
		"root_until":ROOT_UNTIL if id.begins_with("rooted_") else 0,"packet_spent":false}

static func _actor(s:Dictionary)->Vector2i:
	return Vector2i(s.x,s.y)

static func _dot(a:Vector2i,b:Vector2i)->int:
	return a.x*b.x+a.y*b.y

static func _cross(a:Vector2i,b:Vector2i)->int:
	return a.x*b.y-a.y*b.x

static func _facing(aim:Vector2i)->bool:
	return aim!=Vector2i.ZERO and maxi(absi(aim.x),absi(aim.y))==1

static func frontal(from:Vector2i,target:Vector2i,facing:Vector2i)->bool:
	var v:=from-target
	return _facing(facing) and _dot(v,facing)>0 and absi(_cross(facing,v))<=_dot(v,facing)

static func packet(exercise:String)->Dictionary:
	if exercise not in EXERCISES: return {}
	if exercise in ["area","rooted_escape"]:
		return {"shape":"disk","at":Vector2i.ZERO,"radius":112,"hit_tick":PACKET_TICK,"damage":6}
	if exercise=="side":
		return {"shape":"ray_strip","from":Vector2i(0,216),"aim":Vector2i.UP,"reach":432,"half_width":48,"hit_tick":PACKET_TICK,"damage":6}
	return {"shape":"ray_strip","from":Vector2i(216,0),"aim":Vector2i.LEFT,"reach":432,"half_width":48,"hit_tick":PACKET_TICK,"damage":6}

static func contains(p:Dictionary,point:Vector2i)->bool:
	match p.get("shape"):
		"disk":
			return point.distance_squared_to(p.at)<=p.radius*p.radius
		"ray_strip":
			var v:Vector2i=point-p.from
			var aim:Vector2i=p.aim
			var ahead:=_dot(v,aim)
			return ahead>=0 and ahead<=int(p.reach) and absi(_cross(aim,v))<=int(p.half_width)
	return false

static func rooted(s:Dictionary,tick:int)->bool:
	return tick>=ROOT_FROM and tick<int(s.root_until)

static func preview(s:Dictionary,intent:String,aim:Vector2i)->Dictionary:
	if s.is_empty() or intent not in ["brace_press","unburden"]: return {}
	var tick:int=s.clock+1
	var d:Dictionary=s.duel
	if intent=="brace_press":
		return {"shape":"facing_cone","at":_actor(d),"aim":aim,"half_angle_deg":45,"cost":BRACE_COST,
			"available":tick>=s.brace_ready and s.energy>=BRACE_COST and _facing(aim) and not s.held
				and tick>=d.dash_until and not rooted(s,tick),
			"ready_tick":tick+BRACE_WINDUP,"expires":tick+BRACE_MAX}
	return {"shape":"self_status","at":_actor(d),"cost":UNBURDEN_COST,"rooted":rooted(s,tick),
		"available":rooted(s,tick) and s.energy>=UNBURDEN_COST and tick>=s.unburden_ready
			and tick>=d.guard_ready and tick>=d.guard_until and not s.held,
		"lock_guard_until":tick+UNBURDEN_GUARD_LOCK}

static func _invalid(s:Dictionary,err:String)->Dictionary:
	return {"ok":false,"state":s,"events":[],"error":err}

static func step(old:Dictionary,frame:Dictionary,intent:String)->Dictionary:
	if old.is_empty() or not C._valid_snapshot(old.duel) or old.clock<0 or old.clock>=LAST_TICK:
		return _invalid(old,"exercise_state")
	if old.duel.tick!=old.clock or C._validate_frame(old.duel,frame)!="" or intent not in INTENTS:
		return _invalid(old,"fixture_frame")
	var s:=old.duplicate(true)
	var d:Dictionary=s.duel
	var f:=frame.duplicate()
	var t:int=f.tick
	var notes:Array[String]=[]
	if not s.brace.is_empty() and t>=s.brace.expires:
		s.brace={}
		notes.append("brace_expired")
	var aim:=Vector2i(f.aim_x,f.aim_y)
	match intent:
		"brace_press":
			var status:=preview(s,intent,aim)
			if not status.available:
				notes.append("brace_unavailable")
			else:
				s.energy-=BRACE_COST
				s.brace_ready=t+BRACE_COOLDOWN
				s.held=true
				s.brace={"face":aim,"ready":status.ready_tick,"expires":status.expires}
				d.guard_until=0
				notes.append("brace_set")
		"brace_hold":
			if not s.held: return _invalid(old,"brace_edge")
		"brace_release":
			if not s.held: return _invalid(old,"brace_edge")
			s.held=false
			s.brace={}
			notes.append("brace_release")
		"unburden":
			var status:=preview(s,intent,aim)
			if not status.available:
				notes.append("unburden_unavailable")
			else:
				s.energy-=UNBURDEN_COST
				s.unburden_ready=t+UNBURDEN_COOLDOWN
				s.root_until=0
				d.guard_ready=status.lock_guard_until
				notes.append("root_cleared")
	# Evasion/guard cannot be smuggled into active defence stance, or along
	# with the explicit unburden command; a root also rejects directional dash.
	if (s.held and not s.brace.is_empty()) or intent in ["brace_press","unburden"]:
		f.move_x=0
		f.move_y=0
		f.action_bits=0
	elif rooted(s,t):
		f.move_x=0
		f.move_y=0
		if f.action_bits==C.DASH: f.action_bits=0
	var r:=C.step(d,f)
	if not r.ok: return _invalid(old,r.error)
	s.duel=r.state
	s.clock=t
	# This scripted training packet is deliberately before a normal Sentinel
	# begins its first warning. It owns its own source/geometry and has no loot.
	var p:=packet(s.exercise)
	if t==p.hit_tick and not s.packet_spent:
		s.packet_spent=true
		var point:=_actor(s.duel)
		if not contains(p,point):
			notes.append("packet_miss")
		elif t<s.duel.dash_until:
			notes.append("packet_dodged")
		elif not s.brace.is_empty() and s.held and t>=s.brace.ready and p.shape=="ray_strip" and frontal(p.from,point,s.brace.face):
			s.brace={}
			notes.append("brace_absorbed")
		elif t<s.duel.guard_until:
			s.duel.guard_until=0
			notes.append("packet_parried")
		else:
			s.duel.hp=maxi(0,s.duel.hp-int(p.damage))
			if s.duel.hp==0: s.duel.outcome="death"
			notes.append("packet_hit")
	return {"ok":true,"state":s,"events":notes,"error":""}

static func exercise_replay(id:String,frames:Array)->Dictionary:
	var s:=initial(id)
	var trace:Array=[]
	if s.is_empty() or frames.size()>LAST_TICK: return {"ok":false,"trace":trace,"state":s,"error":"exercise"}
	for line in frames:
		if typeof(line)!=TYPE_DICTIONARY or line.size()!=2 or typeof(line.get("frame"))!=TYPE_DICTIONARY or typeof(line.get("intent"))!=TYPE_STRING:
			return {"ok":false,"trace":trace,"state":s,"error":"exercise_shape"}
		var r:=step(s,line.frame,line.intent)
		if not r.ok: return {"ok":false,"trace":trace,"state":s,"error":r.error}
		s=r.state
		trace.append({"state":s,"events":r.events})
	return {"ok":true,"trace":trace,"state":s,"error":""}
