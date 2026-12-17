extends RefCounted
## Pure V2 staged experiment against real Quarry boss. No IO or real launch.
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Catalog:JSON=preload("res://core/content/catalog_v1.json")
const CatalogSHA:="83eb3b7001e3d8a850d2590a0c7233448a62b5f4e058258fa3be3579b716ae9a"
const MANIFEST_SHA := "23c8f62dbd18f7f41973b88852d20c47e0cb5c1d44e25234a97f579a6d4eaf52"
const PROOF_DOMAIN:="arpg/staged-quarry-boss-stone-debt/1\n"
const Cost:=2
const Charge:=6
const Life:=120
const Cooldown:=36
const Hold:=10
const Reach:=270
static var _catalog_ok:=JSON.stringify(Catalog.data,"",true,true).sha256_text()==CatalogSHA

static func manifest()->String:
	return MANIFEST_SHA if _catalog_ok else ""

static func bad(error:String,tick:=0)->Dictionary:
	return {"ok":false,"error":error,"tick":tick}

static func start(marker:Variant,launch:Variant,held_sha:Variant,attempt:Variant,ticket:Variant)->Dictionary:
	var rules:=manifest()
	if rules=="": return bad("rules_or_catalog_unavailable")
	var bound:=B.bind(marker,launch,held_sha,rules,attempt,ticket)
	if not bound.ok: return bad(bound.error)
	var lock:V.Lock=bound.lock
	if lock.origin_id()!="counter": return bad("origin_not_supported")
	for i in range(V.SLOT_COUNT):
		if lock.skill_at(i) not in ["","guard","stone_debt"]: return bad("unsupported_boss_skill")
	var boss:=C.initial_state("counter","quarry_boss",attempt.threat)
	if boss.is_empty(): return bad("boss_initialization")
	return {"ok":true,"lock":lock,"challenge":bound.challenge,
		"state":{"boss":boss,"pressed":V.NONE,"stamp_sha":lock.digest(),"energy":Charge,
			"earned_until":0,"bank_until":0,"ready_at":1,"hold_until":0}}

static func _projection(s:Dictionary)->Dictionary:
	var tick:int=s.boss.tick+1
	var bank:int=s.bank_until
	var ready:int=s.ready_at
	var expired:=bank>0 and tick>=bank
	if expired:
		bank=0
		ready=tick+Cooldown
	return {"tick":tick,"bank_until":bank,"ready_at":ready,"expired":expired}

static func _plan(s:Dictionary,p:Dictionary)->Dictionary:
	var d:Dictionary=s.boss
	var tick:int=p.tick
	var bank:bool=p.bank_until==0
	var reason:="ready"
	var origin:=Vector2i(d.x,d.y)
	var foe:=Vector2i(d.enemy_x,d.enemy_y)
	if d.outcome!="running": reason="terminal"
	elif tick<d.dash_until: reason="active_dash"
	elif tick<p.ready_at: reason="cooldown"
	elif bank and (tick>=s.earned_until or tick>=d.riposte_until): reason="requires_live_riposte"
	elif bank and s.energy<Cost: reason="no_charge"
	elif not bank and d.phase!="approach": reason="already_committed"
	elif not bank and origin.distance_squared_to(foe)>Reach*Reach: reason="out_of_reach"
	return {"mode":"bank" if bank else "spend","available":reason=="ready","reason":reason,"tick":tick,
		"cost":Cost if bank else 0,"expired":p.expired,"bank_until":p.bank_until,"ready_at":p.ready_at,
		"shape":"disk","origin":origin,"radius":Reach,"hold_ticks":Hold,"boss_pos":foe}

static func preview(s:Dictionary)->Dictionary:
	return _plan(s,_projection(s))

## Same pinned Core order except enemy motion on a still-uncommitted approach.
## Nothing is skipped in warning, active, recovery or relocation. No effects
## are added to Core's event list; the test adapter owns its own observations.
static func _step_held(d:Dictionary,input:Dictionary)->Dictionary:
	if not C._valid_snapshot(d) or d.outcome!="running" or d.phase!="approach":
		return bad("invalid_held_boss_state")
	var invalid:=C._validate_frame(d,input)
	if invalid!="": return bad(invalid)
	var state:=d.duplicate(true)
	var events:Array=[]
	var t:int=input.tick
	var old_x:int=state.enemy_x
	var old_y:int=state.enemy_y
	state.tick=t
	C._input(state,input,events)
	C._hits(state,input,events,old_x,old_y)
	if state.hp==0 or state.enemy_hp==0 or t==C.MAX_TICK:
		state.outcome="victory" if state.enemy_hp==0 else ("death" if state.hp==0 else "draw")
		C._emit(events,t,0,0,"outcome","",state.outcome,0,[])
	if events.size()>C.MAX_EVENTS: return bad("event_budget")
	return {"ok":true,"state":state,"events":events}

static func advance(previous:Dictionary,lock:V.Lock,raw:Variant)->Dictionary:
	var tick:int=previous.boss.tick+1
	if lock==null or previous.stamp_sha!=lock.digest(): return bad("wrong_slot_lock",tick)
	if previous.boss.outcome!="running": return bad("post_terminal_frame",tick)
	var decoded:=V.decode(raw,lock,tick,previous.pressed)
	if not decoded.ok: return bad(decoded.error,tick)
	var f:V.Frame=decoded.frame
	var p:=_projection(previous)
	var s:=previous.duplicate(true)
	var d:Dictionary=s.boss
	var effects:Array[String]=[]
	s.bank_until=p.bank_until
	s.ready_at=p.ready_at
	if p.expired: effects.append("debt_expired")
	var bits:=0
	if f.edge==V.PRESS or (f.edge==V.HOLD and f.skill_id=="light"):
		match f.skill_id:
			"light": bits=C.LIGHT
			"dash": bits=C.DASH
			"guard": bits=C.GUARD
			"stone_debt":
				var expected:=_plan(previous,p)
				if not expected.available:
					effects.append("debt_unavailable")
				elif expected.mode=="bank":
					d.riposte_until=0
					s.earned_until=0
					s.energy-=Cost
					s.bank_until=tick+Life
					effects.append("debt_banked")
				else:
					s.bank_until=0
					s.ready_at=tick+Cooldown
					s.hold_until=tick+Hold
					effects.append("debt_spent")
			_: return bad("unsupported_boss_skill",tick)
	var input:Dictionary={"tick":tick,"actor_id":f.actor_id,"move_x":f.move.x,"move_y":f.move.y,
		"aim_x":f.aim.x,"aim_y":f.aim.y,"action_bits":bits}
	var held:bool=d.phase=="approach" and tick<s.hold_until
	var result:=_step_held(d,input) if held else C.step(d,input)
	if not result.ok: return bad(result.error,tick)
	s.pressed=f.next_pressed
	s.boss=result.state
	for event:Dictionary in result.events:
		if event.kind=="parry" and event.source==C.PLAYER and event.skill_id=="guard":
			s.earned_until=s.boss.riposte_until
	return {"ok":true,"state":s,"events":result.events,"effects":effects}

static func replay(marker:Variant,launch:Variant,held_sha:Variant,attempt:Variant,ticket:Variant,raw:Variant,terminal_only:=true)->Dictionary:
	if not raw is PackedByteArray or raw.is_empty() or raw.size()%V.WIDTH!=0 or raw.size()>V.MAX_TICK*V.WIDTH:
		return bad("frame_tape_size")
	var start_state:=start(marker,launch,held_sha,attempt,ticket)
	if not start_state.ok: return start_state
	var state:Dictionary=start_state.state
	var effects:Array=[]
	for offset in range(0,raw.size(),V.WIDTH):
		var step:=advance(state,start_state.lock,raw.slice(offset,offset+V.WIDTH))
		if not step.ok: return step
		state=step.state
		for effect:String in step.effects: effects.append([state.boss.tick,effect])
	if terminal_only and state.boss.outcome=="running": return bad("nonterminal",state.boss.tick)
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update((PROOF_DOMAIN+start_state.challenge+"\n").to_utf8_buffer())
	hash.update(raw)
	return {"ok":true,"state":state,"effects":effects,"proof_sha":hash.finish().hex_encode()}
