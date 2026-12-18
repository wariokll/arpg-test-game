extends RefCounted
const C:=preload("res://core/combat/fixture_combat.gd")
const VERSION:="private_ingress_geometry_v2"
const TRAPPER_VERSION:="private_ingress_trapper_v1"
static func version_for(origin:String)->String:
	return TRAPPER_VERSION if origin=="trapper" else VERSION

const PILLAR:=Vector2i(72,0)
const PILLAR_R:=24
const BANK:=48
const CORNERS:=[Vector2i(112,-40),Vector2i(32,-40),Vector2i(32,40),Vector2i(112,40)]
static func admitted(room:String)->bool:
	return room in ["gallery","floodgate"]
static func _len2(v:Vector2i)->int:
	return v.x*v.x+v.y*v.y
static func _disk_sweep(a:Vector2i,b:Vector2i)->bool:
	var v:=b-a
	var u:=PILLAR-a
	var d:=_len2(v)
	var q:=u.x*v.x+u.y*v.y
	if d==0 or q<=0: return _len2(u)<=PILLAR_R*PILLAR_R
	if q>=d: return _len2(PILLAR-b)<=PILLAR_R*PILLAR_R
	var c:=v.x*u.y-v.y*u.x
	return c*c<=PILLAR_R*PILLAR_R*d
static func can_move(room:String,a:Vector2i,b:Vector2i)->bool:
	if room=="gallery": return not _disk_sweep(a,b)
	if room=="floodgate": return absi(a.y)<=BANK and absi(b.y)<=BANK
	return false
static func clear_ray(room:String,a:Vector2i,b:Vector2i)->bool:
	return (not _disk_sweep(a,b)) if room=="gallery" else room=="floodgate"
static func geometry(room:String)->Dictionary:
	if room=="gallery": return {"kind":"pillar","center":PILLAR,"radius":PILLAR_R}
	if room=="floodgate": return {"kind":"banks","half_y":BANK,"half_x":C.LIMIT}
	return {}
static func _l1(v:Vector2i)->int:
	return absi(v.x)+absi(v.y)
static func _step_to(a:Vector2i,b:Vector2i,speed:int,diagonal:int)->Vector2i:
	var d:=b-a
	var v:=C._vector(signi(d.x),signi(d.y),speed,diagonal)
	return a+Vector2i(signi(d.x)*mini(absi(d.x),absi(v.x)),signi(d.y)*mini(absi(d.y),absi(v.y)))
static func gallery_approach(a:Vector2i,direct:Vector2i,goal:Vector2i,speed:int,diagonal:int)->Vector2i:
	var blocked:=_disk_sweep(a,direct)
	if _len2(goal-a)<=160*160: return a if blocked else direct
	if not blocked and (_l1(a-PILLAR)>112 or (not _disk_sweep(a,goal) and not _disk_sweep(direct,goal))): return direct
	# Four immutable corner waypoints; iterate in declared order to break exact ties.
	var best:=1<<30
	var to:=a
	for i in CORNERS.size():
		var entry:Vector2i=CORNERS[i]
		if a==entry or _disk_sweep(a,entry):continue
		var candidate:=_step_to(a,entry,speed,diagonal)
		if _disk_sweep(a,candidate) or _disk_sweep(candidate,entry):continue
		for j in CORNERS.size():
			var exit:Vector2i=CORNERS[j]
			if _disk_sweep(exit,goal):continue
			var hops:=absi(i-j)
			var cost:=_l1(entry-a)+80*mini(hops,4-hops)+_l1(goal-exit)
			if cost<best:
				best=cost
				to=candidate
	return to if to!=a or blocked else direct

static func mount_mine(room:String,from:Vector2i,target:Vector2i)->bool:
	return from!=target and can_move(room,from,target)
static func mine_contact(room:String,center:Vector2i,target:Vector2i)->bool:
	return can_move(room,center,target)

static func advance(room:String,state:Dictionary,f:Variant)->Dictionary:
	if not admitted(room) or not C._valid_snapshot(state) or state.has("encounter") or state.has("active_signature"):
		return C._bad(state,"private_ingress_context")
	if state.outcome!="running": return C._bad(state,"finished")
	var why:=C._validate_frame(state,f)
	if why!="": return C._bad(state,why)
	var a:=Vector2i(state.x,state.y)
	var old_enemy:=Vector2i(state.enemy_x,state.enemy_y)
	if not can_move(room,a,a) or not can_move(room,old_enemy,old_enemy) or (state.mine_placed>=0 and not mine_contact(room,Vector2i(state.mine_x,state.mine_y),Vector2i(state.mine_x,state.mine_y))):
		return C._bad(state,"private_ingress_position")
	var s:=state.duplicate(true)
	var e:Array=[]
	var t:int=f.tick
	s.tick=t
	var placing:=C._input(s,f,e,state.archetype=="trapper")
	var asked:=Vector2i(s.x,s.y)
	var accepted:=asked
	if room=="gallery" and not can_move(room,a,asked):
		accepted=a
	elif room=="floodgate":
		accepted.y=clampi(asked.y,-BANK,BANK)
	s.x=accepted.x
	s.y=accepted.y
	if t<s.dash_until and accepted==a:
		if not e.is_empty() and e.back().kind=="dash":e.pop_back()
		s.dash_until=t
		s.dash_x=0
		s.dash_y=0
		C._emit(e,t,C.PLAYER,C.PLAYER,"dash_blocked","dash","room_boundary",0,["room"])
	elif accepted!=asked:
		var kind:="movement_blocked" if accepted==a else ("dash_slide" if t<s.dash_until else "movement_slide")
		C._emit(e,t,C.PLAYER,C.PLAYER,kind,"","room_boundary",0,["room"])
	if placing:
		var safe_mount:=func(from:Vector2i,to:Vector2i)->bool: return mount_mine(room,from,to)
		C._place_mine(s,f,e,safe_mount)
	var stay_legal:=func(from:Vector2i,to:Vector2i)->bool: return can_move(room,from,to)
	var sight:=func(from:Vector2i,to:Vector2i)->bool: return clear_ray(room,from,to)
	var approach:=func(start:Vector2i,end:Vector2i,target:Vector2i,speed:int,diagonal:int)->Vector2i:
		return gallery_approach(start,end,target,speed,diagonal)
	C._enemy_motion(s,e,stay_legal,approach if room=="gallery" else Callable())
	C._hits(s,f,e,old_enemy.x,old_enemy.y,sight,stay_legal if state.archetype=="trapper" else Callable())
	if s.hp==0 or s.enemy_hp==0 or t==C.MAX_TICK:
		s.outcome="victory" if s.enemy_hp==0 else ("death" if s.hp==0 else "draw")
		C._emit(e,t,0,0,"outcome","",s.outcome,0,[])
	if e.size()>C.MAX_EVENTS: return C._bad(state,"event_budget")
	return {"ok":true,"state":s,"events":e,"error":""}
