extends RefCounted
## Isolated actual-boss V2 producer. No imports from live launch or persistence.
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Catalog:JSON=preload("res://core/content/catalog_v1.json")
const CatalogSHA:="83eb3b7001e3d8a850d2590a0c7233448a62b5f4e058258fa3be3579b716ae9a"
const MANIFEST_SHA := "325687b8bdb82862be7d9e9e48b34d1edb254db8c41146599efb31fe18a9c6ac"
const PROOF_DOMAIN:="arpg/staged-quarry-boss-false-trail/1\n"
const Cost:=2
const Charge:=6
const Arm:=6
const Life:=72
const Cooldown:=80
const Reach:=216
const Diagonal:=153
const RedirectRange:=360
const ALLOWED_WARNINGS:=["sentinel_slam","quarry_crosscut"]
static var _catalog_ok:=JSON.stringify(Catalog.data,"",true,true).sha256_text()==CatalogSHA

static func manifest()->String: return MANIFEST_SHA if _catalog_ok else ""

static func bad(error:String,tick:=0)->Dictionary:
	return {"ok":false,"error":error,"tick":tick}

static func start(marker:Variant,launch:Variant,held_sha:Variant,attempt:Variant,ticket:Variant)->Dictionary:
	var rules:=manifest()
	if rules=="": return bad("rules_or_catalog_unavailable")
	var binding:=B.bind(marker,launch,held_sha,rules,attempt,ticket)
	if not binding.ok: return bad(binding.error)
	var lock:V.Lock=binding.lock
	if lock.origin_id()!="trapper": return bad("origin_not_supported")
	for i in range(V.SLOT_COUNT):
		if lock.skill_at(i) not in ["","mine","false_trail"]: return bad("unsupported_boss_skill")
	var boss:=C.initial_state("trapper","quarry_boss",attempt.threat)
	if boss.is_empty(): return bad("boss_initialization")
	return {"ok":true,"lock":lock,"challenge":binding.challenge,
		"state":{"boss":boss,"pressed":V.NONE,"stamp_sha":lock.digest(),"energy":Charge,"marker":{},"ready_at":1}}

static func _project(s:Dictionary)->Dictionary:
	var tick:int=s.boss.tick+1
	var mark:Dictionary=s.marker.duplicate()
	var expired:bool=not mark.is_empty() and tick>=mark.expires
	if expired: mark={}
	return {"tick":tick,"marker":mark,"expired":expired}

static func _plan(s:Dictionary,p:Dictionary,aim:Vector2i)->Dictionary:
	var d:Dictionary=s.boss
	var at:=Vector2i(d.x,d.y)
	var tick:int=p.tick
	var next_attack:Dictionary=C._pattern(d)
	var limit:=Vector2i(C.LIMIT,C.LIMIT)
	var point:Vector2i=(at+aim*(Diagonal if aim.x!=0 and aim.y!=0 else Reach)).clamp(-limit,limit)
	var reason:="ready"
	if d.outcome!="running": reason="terminal"
	elif tick<d.dash_until: reason="active_dash"
	elif not p.marker.is_empty(): reason="marker_present"
	elif tick<s.ready_at: reason="cooldown"
	elif s.energy<Cost: reason="no_charge"
	elif aim==Vector2i.ZERO or maxi(absi(aim.x),absi(aim.y))!=1: reason="aim_required"
	return {"available":reason=="ready","reason":reason,"tick":tick,"point":point,"cost":Cost,
		"ready_at":s.ready_at,"arms_at":tick+Arm,"expires_at":tick+Life,"expired":p.expired,
		"range":RedirectRange,"active":p.marker,"locked":d.phase in ["warning","active"],
		"attack":next_attack.get("skill",""),"static_targetable":next_attack.get("skill","") in ALLOWED_WARNINGS}

static func preview(s:Dictionary,aim:Vector2i)->Dictionary:
	return _plan(s,_project(s),aim)

## Only rewrite the target projection of the freshly created warning BEFORE
## returning it or applying _hits. Existing warnings, lunges and phase logic cannot enter.
static func _at_fresh_warning(s:Dictionary,events:Array,mark:Dictionary,effects:Array)->bool:
	if mark.is_empty() or s.tick<mark.arms: return false
	for event:Dictionary in events:
		if event.kind!="warning" or event.source!=C.ENEMY or event.tick!=s.tick: continue
		if event.skill_id not in ALLOWED_WARNINGS:
			effects.append("trail_resisted")
			return false
		var foe:=Vector2i(s.enemy_x,s.enemy_y)
		var at:Vector2i=mark.at
		if foe.distance_squared_to(at)>RedirectRange*RedirectRange:
			effects.append("trail_out_of_range")
			return false
		s.strike_x=at.x
		s.strike_y=at.y
		if event.skill_id=="quarry_crosscut":
			# Same signed major-axis rule as Core, on the single committed target.
			s.lane_along_y=absi(foe.x-at.x)>=absi(foe.y-at.y)
		event.zone=C.hazard(s)
		effects.append("trail_redirected")
		return true
	return false

static func _step_hook(d:Dictionary,input:Dictionary,mark:Dictionary,effects:Array)->Dictionary:
	if not C._valid_snapshot(d) or d.outcome!="running": return bad("invalid_boss_state")
	var invalid:=C._validate_frame(d,input)
	if invalid!="": return bad(invalid)
	var state:=d.duplicate(true)
	var events:Array=[]
	var t:int=input.tick
	var old_x:int=state.enemy_x
	var old_y:int=state.enemy_y
	state.tick=t
	C._input(state,input,events)
	C._enemy_motion(state,events)
	var used:=_at_fresh_warning(state,events,mark,effects)
	C._hits(state,input,events,old_x,old_y)
	if state.hp==0 or state.enemy_hp==0 or t==C.MAX_TICK:
		state.outcome="victory" if state.enemy_hp==0 else ("death" if state.hp==0 else "draw")
		C._emit(events,t,0,0,"outcome","",state.outcome,0,[])
	if events.size()>C.MAX_EVENTS: return bad("event_budget")
	return {"ok":true,"state":state,"events":events,"used":used}

static func advance(previous:Dictionary,lock:V.Lock,raw:Variant)->Dictionary:
	var tick:int=previous.boss.tick+1
	if lock==null or previous.stamp_sha!=lock.digest(): return bad("wrong_slot_lock",tick)
	if previous.boss.outcome!="running": return bad("post_terminal_frame",tick)
	var decoded:=V.decode(raw,lock,tick,previous.pressed)
	if not decoded.ok: return bad(decoded.error,tick)
	var f:V.Frame=decoded.frame
	var p:=_project(previous)
	var s:=previous.duplicate(true)
	var d:Dictionary=s.boss
	var effects:Array[String]=[]
	s.marker=p.marker
	if p.expired: effects.append("trail_expired")
	var bits:=0
	if f.edge==V.PRESS or (f.edge==V.HOLD and f.skill_id=="light"):
		match f.skill_id:
			"light": bits=C.LIGHT
			"dash": bits=C.DASH
			"mine": bits=C.PLACE
			"false_trail":
				var expected:=_plan(previous,p,f.aim)
				if not expected.available:
					effects.append("trail_unavailable")
				else:
					s.marker={"at":expected.point,"arms":expected.arms_at,"expires":expected.expires_at}
					s.energy-=Cost
					s.ready_at=tick+Cooldown
					effects.append("trail_placed")
			_: return bad("unsupported_boss_skill",tick)
	var input:Dictionary={"tick":tick,"actor_id":f.actor_id,"move_x":f.move.x,"move_y":f.move.y,
		"aim_x":f.aim.x,"aim_y":f.aim.y,"action_bits":bits}
	var result:=_step_hook(d,input,s.marker,effects) if d.phase=="approach" and not s.marker.is_empty() else C.step(d,input)
	if not result.ok: return bad(result.error,tick)
	s.pressed=f.next_pressed
	s.boss=result.state
	if result.get("used",false): s.marker={}
	return {"ok":true,"state":s,"events":result.events,"effects":effects}

static func replay(marker:Variant,launch:Variant,held_sha:Variant,attempt:Variant,ticket:Variant,raw:Variant,terminal_only:=true)->Dictionary:
	if not raw is PackedByteArray or raw.is_empty() or raw.size()%V.WIDTH!=0 or raw.size()>V.MAX_TICK*V.WIDTH:
		return bad("frame_tape_size")
	var begin:=start(marker,launch,held_sha,attempt,ticket)
	if not begin.ok: return begin
	var state:Dictionary=begin.state
	var effects:Array=[]
	for offset in range(0,raw.size(),V.WIDTH):
		var step:=advance(state,begin.lock,raw.slice(offset,offset+V.WIDTH))
		if not step.ok: return step
		state=step.state
		for effect:String in step.effects: effects.append([state.boss.tick,effect])
	if terminal_only and state.boss.outcome=="running": return bad("nonterminal",state.boss.tick)
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update((PROOF_DOMAIN+begin.challenge+"\n").to_utf8_buffer())
	hash.update(raw)
	return {"ok":true,"state":state,"effects":effects,"proof_sha":hash.finish().hex_encode()}
