extends RefCounted
## Staged Quarry ward. Original Core/V1 and any production IO stay separate.
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Catalog:JSON=preload("res://core/content/catalog_v1.json")
const CatalogSHA:="83eb3b7001e3d8a850d2590a0c7233448a62b5f4e058258fa3be3579b716ae9a"
const MANIFEST_SHA := "6f171e258342c94da543ebe68cc68541a8eb59ad3c89bedd53c7684f204151b7"
const PROOF_DOMAIN:="arpg/staged-quarry-boss-ward/1\n"
const Cost:=2
const Charge:=6
const Arm:=4
const Life:=75
const Cooldown:=80
const Reach:=72
const Diagonal:=51
const HalfWidth:=72
const THREATS:=["sentinel_slam","quarry_crosscut"]
static var _catalog_ok:=JSON.stringify(Catalog.data,"",true,true).sha256_text()==CatalogSHA

static func manifest()->String: return MANIFEST_SHA if _catalog_ok else ""

static func bad(error:String,tick:=0)->Dictionary:
	return {"ok":false,"error":error,"tick":tick}

static func start(marker:Variant,launch:Variant,held_sha:Variant,attempt:Variant,ticket:Variant)->Dictionary:
	var rules:=manifest()
	if rules=="": return bad("rules_or_catalog_unavailable")
	var bound:=B.bind(marker,launch,held_sha,rules,attempt,ticket)
	if not bound.ok:return bad(bound.error)
	var lock:V.Lock=bound.lock
	if lock.origin_id()!="counter":return bad("origin_not_supported")
	for i in range(V.SLOT_COUNT):
		if lock.skill_at(i) not in ["","guard","ward_post"]:return bad("unsupported_boss_skill")
	var boss:=C.initial_state("counter","quarry_boss",attempt.threat)
	if boss.is_empty():return bad("boss_initialization")
	return {"ok":true,"lock":lock,"challenge":bound.challenge,
		"state":{"boss":boss,"pressed":V.NONE,"stamp_sha":lock.digest(),"energy":Charge,"ward":{},"ready_at":1}}

static func _project(s:Dictionary)->Dictionary:
	var tick:int=s.boss.tick+1
	var ward:Dictionary=s.ward.duplicate()
	var expired:bool=not ward.is_empty() and tick>=ward.expires
	if expired: ward={}
	return {"tick":tick,"ward":ward,"expired":expired}

static func _dot(a:Vector2i,b:Vector2i)->int: return a.x*b.x+a.y*b.y
static func _cross(a:Vector2i,b:Vector2i)->int: return a.x*b.y-a.y*b.x

## A directed segment test. Both ray endpoints must be strictly opposite; the
## finite interval uses inclusive width and integer geometry even diagonally.
static func covers(player:Vector2i,foe:Vector2i,center:Vector2i,face:Vector2i)->bool:
	if face==Vector2i.ZERO or maxi(absi(face.x),absi(face.y))!=1:return false
	var a:=player-center
	var b:=foe-center
	var p:=_dot(a,face)
	var q:=_dot(b,face)
	if p>=0 or q<=0:return false
	var denom:=q-p
	var side:=_cross(face,a)*q-_cross(face,b)*p
	return side*side<=HalfWidth*HalfWidth*face.length_squared()*denom*denom

static func _plan(s:Dictionary,p:Dictionary,aim:Vector2i)->Dictionary:
	var d:Dictionary=s.boss
	var at:=Vector2i(d.x,d.y)
	var tick:int=p.tick
	var limit:=Vector2i(C.LIMIT,C.LIMIT)
	var point:Vector2i=(at+aim*(Diagonal if aim.x!=0 and aim.y!=0 else Reach)).clamp(-limit,limit)
	var reason:="ready"
	if d.outcome!="running": reason="terminal"
	elif tick<d.dash_until: reason="active_dash"
	elif not p.ward.is_empty(): reason="ward_present"
	elif tick<s.ready_at: reason="cooldown"
	elif s.energy<Cost: reason="no_charge"
	elif aim==Vector2i.ZERO or maxi(absi(aim.x),absi(aim.y))!=1: reason="aim_required"
	elif point==at: reason="edge_blocks_placement"
	var zone:=C.hazard(d)
	return {"available":reason=="ready","reason":reason,"tick":tick,"center":point,"facing":aim,
		"half_width":HalfWidth,"cost":Cost,"arms":tick+Arm,"expires":tick+Life,"ready_at":s.ready_at,
		"ward":p.ward,"expired":p.expired,"locked":not zone.is_empty(),
		"attack_eligible":C._pattern(d).get("skill","") in THREATS}

static func preview(s:Dictionary,aim:Vector2i)->Dictionary:
	return _plan(s,_project(s),aim)

static func _can_block(s:Dictionary,ward:Dictionary)->bool:
	if s.phase!="active" or s.strike_spent or s.warn_tick<ward.arms 		or s.tick<s.dash_until or s.tick<s.guard_until or s.enemy_hp<=0:
		return false
	if C._pattern(s).get("skill","") not in THREATS:return false
	var p:=Vector2i(s.x,s.y)
	return C.contains(C.hazard(s),p.x,p.y) and covers(p,Vector2i(s.enemy_x,s.enemy_y),ward.center,ward.facing)

static func _hook(d:Dictionary,input:Dictionary,ward:Dictionary,notes:Array)->Dictionary:
	if not C._valid_snapshot(d) or d.outcome!="running":return bad("invalid_boss_state")
	var issue:=C._validate_frame(d,input)
	if issue!="":return bad(issue)
	var s:=d.duplicate(true)
	var events:Array=[]
	var t:int=input.tick
	var old_x:int=s.enemy_x
	var old_y:int=s.enemy_y
	s.tick=t
	C._input(s,input,events)
	C._enemy_motion(s,events)
	var blocking:=_can_block(s,ward)
	if blocking: s.strike_spent=true
	C._hits(s,input,events,old_x,old_y)
	if blocking:
		if s.enemy_hp>0:
			C._emit(events,t,C.PLAYER,C.PLAYER,"ward_block","ward_post","covered",0,["training","cover"])
			notes.append("ward_block")
		else: s.strike_spent=false # the lethal player hit takes precedence
	if s.hp==0 or s.enemy_hp==0 or t==C.MAX_TICK:
		s.outcome="victory" if s.enemy_hp==0 else ("death" if s.hp==0 else "draw")
		C._emit(events,t,0,0,"outcome","",s.outcome,0,[])
	if events.size()>C.MAX_EVENTS:return bad("event_budget")
	return {"ok":true,"state":s,"events":events,"spent":blocking and s.enemy_hp>0}

static func advance(previous:Dictionary,lock:V.Lock,raw:Variant)->Dictionary:
	var t:int=previous.boss.tick+1
	if lock==null or previous.stamp_sha!=lock.digest():return bad("wrong_slot_lock",t)
	if previous.boss.outcome!="running":return bad("post_terminal_frame",t)
	var decoded:=V.decode(raw,lock,t,previous.pressed)
	if not decoded.ok:return bad(decoded.error,t)
	var f:V.Frame=decoded.frame
	var p:=_project(previous)
	var s:=previous.duplicate(true)
	var d:Dictionary=s.boss
	var notes:Array[String]=[]
	s.ward=p.ward
	if p.expired:notes.append("ward_expired")
	var bits:=0
	if f.edge==V.PRESS or (f.edge==V.HOLD and f.skill_id=="light"):
		match f.skill_id:
			"light":bits=C.LIGHT
			"dash":bits=C.DASH
			"guard":bits=C.GUARD
			"ward_post":
				var wanted:=_plan(previous,p,f.aim)
				if not wanted.available:notes.append("ward_unavailable")
				else:
					s.ward={"center":wanted.center,"facing":wanted.facing,"arms":wanted.arms,"expires":wanted.expires}
					s.ready_at=t+Cooldown
					s.energy-=Cost
					notes.append("ward_placed")
			_:return bad("unsupported_boss_skill",t)
	var input:Dictionary={"tick":t,"actor_id":f.actor_id,"move_x":f.move.x,"move_y":f.move.y,
		"aim_x":f.aim.x,"aim_y":f.aim.y,"action_bits":bits}
	var result:=_hook(d,input,s.ward,notes) if not s.ward.is_empty() and d.phase in ["warning","active"] else C.step(d,input)
	if not result.ok:return bad(result.error,t)
	s.boss=result.state
	s.pressed=f.next_pressed
	if result.get("spent",false):s.ward={}
	return {"ok":true,"state":s,"events":result.events,"effects":notes}

static func replay(marker:Variant,launch:Variant,held_sha:Variant,attempt:Variant,ticket:Variant,raw:Variant,terminal_only:=true)->Dictionary:
	if not raw is PackedByteArray or raw.is_empty() or raw.size()%V.WIDTH!=0 or raw.size()>V.MAX_TICK*V.WIDTH:return bad("frame_tape_size")
	var opened:=start(marker,launch,held_sha,attempt,ticket)
	if not opened.ok:return opened
	var s:Dictionary=opened.state
	var effects:Array=[]
	for offset in range(0,raw.size(),V.WIDTH):
		var step:=advance(s,opened.lock,raw.slice(offset,offset+V.WIDTH))
		if not step.ok:return step
		s=step.state
		for effect:String in step.effects:effects.append([s.boss.tick,effect])
	if terminal_only and s.boss.outcome=="running":return bad("nonterminal",s.boss.tick)
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update((PROOF_DOMAIN+opened.challenge+"\n").to_utf8_buffer())
	hash.update(raw)
	return {"ok":true,"state":s,"effects":effects,"proof_sha":hash.finish().hex_encode()}
