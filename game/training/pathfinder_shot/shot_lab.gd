extends RefCounted
## Pathfinder/moving-shot interpretation, isolated lab. No production caller.
const C:=preload("res://core/combat/fixture_combat.gd")
const VERSION:=1
const FRAME_KEYS:=["tick","actor_id","move_x","move_y","aim_x","aim_y","action_bits","lab_version","shoot"]
const LAB_ORIGIN:="pathfinder_lab"
const STRAIGHT:=72
const DIAGONAL:=51
const STEPS:=8
const CONTACT:=24
const LIGHT_RECOVERY:=16 # The same lock as stock ordinary Light.
const DAMAGE:=1

static func start()->Dictionary:
	# A neutral stock body carries the controls; the lab rejects Guard/Place.
	# Adding a real origin to the campaign and codec is explicitly out of scope.
	return {"lab_version":VERSION,"origin":LAB_ORIGIN,"body":C.initial_state("trapper","quarry_elite",0), 		"shot":{},"shoot_held":false}

static func refuse(why:String,index:=0)->Dictionary:
	return {"ok":false,"error":why,"tick":index}

# Segment against the opponent's simultaneous swept point, in relative
# coordinates. The integer cross-product form avoids rounding tangencies.
static func _contact(a:Vector2i,b:Vector2i,e0:Vector2i,e1:Vector2i)->bool:
	var p:=a-e0
	var q:=b-e1
	var d:=q-p
	var n:int=d.x*d.x+d.y*d.y
	var r:int=CONTACT*CONTACT
	if n==0:return p.x*p.x+p.y*p.y<=r
	var t:int=-(p.x*d.x+p.y*d.y)
	if t<=0:return p.x*p.x+p.y*p.y<=r
	if t>=n:return q.x*q.x+q.y*q.y<=r
	var area:int=p.x*d.y-p.y*d.x
	return area*area<=r*n

static func step(previous:Dictionary, wire:Variant)->Dictionary:
	if previous.get("lab_version")!=VERSION or previous.get("origin")!=LAB_ORIGIN 			or not previous.get("body") is Dictionary or not previous.get("shot") is Dictionary 			or not previous.get("shoot_held") is bool or previous.body.get("outcome")!="running" or not C._valid_snapshot(previous.body):
		return refuse("closed_or_invalid")
	if not wire is Dictionary or wire.size()!=FRAME_KEYS.size() or not wire.has_all(FRAME_KEYS) 			or typeof(wire.lab_version)!=TYPE_INT or wire.lab_version!=VERSION or typeof(wire.shoot)!=TYPE_BOOL:
		return refuse("wire_shape")
	var input:Dictionary=wire.duplicate()
	input.erase("lab_version")
	input.erase("shoot")
	var issue:=C._validate_frame(previous.body,input)
	if not issue.is_empty():return refuse(issue)
	if input.action_bits not in [0,C.LIGHT,C.DASH]:return refuse("unsupported_lab_action")
	if wire.shoot and input.action_bits!=0:return refuse("weapon_action_conflict")
	if wire.shoot and input.aim_x==0 and input.aim_y==0:return refuse("shot_needs_aim")
	var s:=previous.duplicate(true)
	var old:Dictionary=previous.body
	var body_step:=C.step(old,input)
	if not body_step.ok:return refuse(body_step.error)
	s.body=body_step.state
	s.shoot_held=wire.shoot
	var body:Dictionary=s.body
	var t:int=body.tick
	var events:Array=body_step.events
	if body.outcome!="running":
		s.shot={}
		return {"ok":true,"state":s,"events":events}
	# A shot consumes the one weapon slot; let existing flights resolve before
	# preparing the next release, but never move a newborn shot on its birth tick.
	var shot:Dictionary=s.shot
	if not shot.is_empty():
		var a:Vector2i=shot.at
		var b:Vector2i=a+shot.delta
		var bound:=Vector2i(C.LIMIT,C.LIMIT)
		if b!=b.clamp(-bound,bound):
			s.shot={}
			C._emit(events,t,C.PLAYER,0,"expire","pathfinder_shot","arena_edge",0,["projectile"])
		elif _contact(a,b,Vector2i(old.enemy_x,old.enemy_y),Vector2i(body.enemy_x,body.enemy_y)):
			var damage:=mini(DAMAGE,body.enemy_hp)
			body.enemy_hp-=damage
			C._emit(events,t,C.PLAYER,C.ENEMY,"damage","pathfinder_shot","hp_loss",damage,["projectile"])
			s.shot={}
			if body.enemy_hp==0:
				body.outcome="victory"
				C._emit(events,t,0,0,"outcome","","victory",0,[])
		else:
			shot.at=b
			shot.steps-=1
			if shot.steps<=0:
				s.shot={}
				C._emit(events,t,C.PLAYER,0,"expire","pathfinder_shot","out_of_range",0,["projectile"])
	if wire.shoot and not previous.shoot_held and body.outcome=="running":
		if t<old.light_ready or t<body.dash_until or not s.shot.is_empty():
			C._emit(events,t,C.PLAYER,0,"blocked","pathfinder_shot","weapon_busy",0,["projectile"])
		else:
			var aim:=Vector2i(input.aim_x,input.aim_y)
			var speed:=DIAGONAL if aim.x!=0 and aim.y!=0 else STRAIGHT
			s.shot={"at":Vector2i(body.x,body.y),"delta":aim*speed,"steps":STEPS}
			body.light_ready=t+LIGHT_RECOVERY
			C._emit(events,t,C.PLAYER,0,"launch","pathfinder_shot","in_flight",0,["projectile"])
	if events.size()>C.MAX_EVENTS:return refuse("event_budget")
	return {"ok":true,"state":s,"events":events}

static func replay(frames:Variant)->Dictionary:
	if not frames is Array or frames.size()>C.MAX_TICK:return refuse("tape_length")
	var state:=start()
	var events:Array=[]
	for i:int in range(frames.size()):
		var r:=step(state,frames[i])
		if not r.ok:return refuse(r.error,i+1)
		state=r.state
		events.append_array(r.events)
	return {"ok":true,"state":state,"events":events}
