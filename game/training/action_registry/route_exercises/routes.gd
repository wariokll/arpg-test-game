extends RefCounted
## Pure, disconnected route-domain exercises for the last two proposed actions.
## This does not register live input, change Core, or open a persistent profile.
const C:=preload("res://core/combat/fixture_combat.gd")
const EXERCISES:=["cut_marked","cut_unmarked","bearing_ready","bearing_bad","bearing_locked"]
const INTENTS:=["none","cut","bearing_press","bearing_hold","bearing_release"]
const TRACKS:=["north","south"]
const ANCHORS:={"north":Vector2i(144,-64),"south":Vector2i(144,64)}
const LOCK_NORMAL:=10
const LOCK_EARLY:=5
const CUT_COST:=2
const CUT_COOLDOWN:=32
const BEARING_COST:=3
const BEARING_COOLDOWN:=38
const BEARING_WINDOW:=8
const PICK_REACH:=210
const LAST_TICK:=38
const CONTACT:=10

static func initial(id:String)->Dictionary:
	if id not in EXERCISES: return {}
	return {"exercise":id,"duel":C.initial_state("trapper"),"tick":0,"energy":6,
		"cut_ready":1,"bearing_ready":1,"owned":{"north":true,"south":true},
		"closed":"","painted":"","draft_end":0,"held":"","armed_swap":"","lock":"",
		"arrived":false,"opponent":Vector2i(494,0)}

static func _dot(a:Vector2i,b:Vector2i)->int:
	return a.x*b.x+a.y*b.y

static func _cross(a:Vector2i,b:Vector2i)->int:
	return a.x*b.y-a.y*b.x

static func _p(s:Dictionary)->Vector2i:
	return Vector2i(s.duel.x,s.duel.y)

static func _is_bearing(s:Dictionary)->bool:
	return String(s.exercise).begins_with("bearing_")

static func point(id:String,track:String,tick:int)->Vector2i:
	if track not in TRACKS or id not in EXERCISES: return Vector2i.ZERO
	return ANCHORS[track]+Vector2i(3*(tick%6),0) if id.begins_with("bearing_") else ANCHORS[track]

static func armed(id:String,track:String,tick:int)->bool:
	if track not in TRACKS or id not in EXERCISES or not id.begins_with("bearing_"): return false
	var short_track:="south" if id=="bearing_bad" else "north"
	return tick<(18 if track==short_track else 37)

static func _picked(s:Dictionary,aim:Vector2i,tick:int)->String:
	if aim==Vector2i.ZERO or maxi(absi(aim.x),absi(aim.y))!=1: return ""
	var result:=""
	var best:=PICK_REACH*PICK_REACH+1
	for track in TRACKS:
		var v:=point(s.exercise,track,tick)-_p(s)
		var ahead:=_dot(v,aim)
		var extent:=v.length_squared()
		if ahead>0 and absi(_cross(aim,v))<=ahead and extent<best:
			result=track
			best=extent
	return result

## UI-agnostic exact descriptor: upcoming position, sight cone selection and pending priority.
static func preview(s:Dictionary,intent:String,aim:Vector2i)->Dictionary:
	if s.is_empty() or intent not in ["cut","bearing_press"]: return {}
	var tick:int=s.tick+1
	var chosen:=_picked(s,aim,tick)
	var available:=chosen!=""
	var price:=0
	if intent=="cut":
		price=CUT_COST
		available=available and not _is_bearing(s) and tick>=s.cut_ready and s.energy>=price and s.owned.get(chosen,false)
	else:
		price=BEARING_COST if s.painted=="" else 0
		available=available and _is_bearing(s) and tick>=s.bearing_ready and s.held=="" and s.energy>=price and chosen!=s.painted and armed(s.exercise,chosen,tick)
	return {"tick":tick,"kind":intent,"endpoint":chosen,"position":point(s.exercise,chosen,tick),
		"reach":PICK_REACH,"available":available,"cost":price,"existing_target":s.lock}

static func _toward(from:Vector2i,to:Vector2i)->Vector2i:
	var d:=to-from
	var stride:=17 if d.x!=0 and d.y!=0 else 24
	return from+Vector2i(signi(d.x)*mini(absi(d.x),stride),signi(d.y)*mini(absi(d.y),stride))

static func _fail(state:Dictionary,code:String)->Dictionary:
	return {"ok":false,"state":state,"events":[],"error":code}

static func step(old:Dictionary,frame:Dictionary,intent:String)->Dictionary:
	if old.is_empty() or old.tick<0 or old.tick>=LAST_TICK or not C._valid_snapshot(old.duel):
		return _fail(old,"exercise_state")
	if old.duel.tick!=old.tick or C._validate_frame(old.duel,frame)!="" or intent not in INTENTS:
		return _fail(old,"exercise_input")
	var s:=old.duplicate(true)
	var f:=frame.duplicate()
	var t:int=f.tick
	var notes:Array[String]=[]
	if s.painted!="" and t>=s.draft_end:
		s.painted=""
		s.bearing_ready=t+BEARING_COOLDOWN
		notes.append("draft_expired")
	var aim:=Vector2i(f.aim_x,f.aim_y)
	match intent:
		"cut":
			var shape:=preview(s,intent,aim)
			if not shape.available: notes.append("cut_unavailable")
			else:
				s.energy-=CUT_COST
				s.cut_ready=t+CUT_COOLDOWN
				s.owned[shape.endpoint]=false
				if s.lock=="":
					s.closed=shape.endpoint
					notes.append("rig_closed")
				else: notes.append("rig_severed_after_lock")
		"bearing_press":
			var shape:=preview(s,intent,aim)
			if not shape.available: notes.append("bearing_unavailable")
			else:
				s.held=shape.endpoint
				notes.append("mark_aimed")
		"bearing_hold":
			if s.held=="": return _fail(old,"missing_mark_press")
		"bearing_release":
			if s.held=="": return _fail(old,"missing_mark_press")
			var chosen:String=s.held
			s.held=""
			if t<s.bearing_ready: notes.append("mark_cancelled")
			elif not armed(s.exercise,chosen,t): notes.append("mark_unarmed_at_release")
			elif s.painted=="":
				s.energy-=BEARING_COST
				s.painted=chosen
				s.draft_end=t+BEARING_WINDOW
				notes.append("mark_first")
			else:
				s.painted=""
				s.bearing_ready=t+BEARING_COOLDOWN
				if s.lock=="":
					s.armed_swap=chosen
					notes.append("bearing_swapped")
				else: notes.append("bearing_too_late")
	if intent!="none":
		f.action_bits=0
		f.move_x=0
		f.move_y=0
	var r:=C.step(s.duel,f)
	if not r.ok: return _fail(old,r.error)
	s.duel=r.state
	s.tick=t
	var lock_at:=LOCK_EARLY if s.exercise=="bearing_locked" else LOCK_NORMAL
	if t==lock_at:
		s.lock="north"
		if s.exercise=="cut_marked" and s.closed=="north":
			s.lock="south"
		elif _is_bearing(s) and s.armed_swap!="" and armed(s.exercise,s.armed_swap,t):
			s.lock=s.armed_swap
		notes.append("locked_"+String(s.lock))
	if s.lock!="" and not s.arrived:
		var at:=point(s.exercise,s.lock,t)
		s.opponent=_toward(s.opponent,at)
		if s.opponent.distance_squared_to(at)<=CONTACT*CONTACT:
			s.arrived=true
			if _is_bearing(s):
				notes.append("lure_contact" if armed(s.exercise,s.lock,t) else "lure_cold")
			else:
				notes.append("rig_contact" if s.owned[s.lock] else "rig_gone")
	return {"ok":true,"state":s,"events":notes,"error":""}

static func exercise_replay(id:String,frames:Array)->Dictionary:
	var state:=initial(id)
	var trace:Array=[]
	if state.is_empty() or frames.size()>LAST_TICK:
		return {"ok":false,"state":state,"trace":trace,"error":"exercise"}
	for line in frames:
		if typeof(line)!=TYPE_DICTIONARY or line.size()!=2 or typeof(line.get("frame"))!=TYPE_DICTIONARY or typeof(line.get("intent"))!=TYPE_STRING:
			return {"ok":false,"state":state,"trace":trace,"error":"exercise_shape"}
		var r:=step(state,line.frame,line.intent)
		if not r.ok:
			return {"ok":false,"state":state,"trace":trace,"error":r.error}
		state=r.state
		trace.append({"state":state,"events":r.events})
	return {"ok":true,"state":state,"trace":trace,"error":""}
