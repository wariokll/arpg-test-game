extends RefCounted
## Isolated prototype: the actual Quarry boss plus one staged return ability.
## No production imports this adapter and it owns no launcher or persistence.
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Catalog:JSON=preload("res://core/content/catalog_v1.json")
const MANIFEST_SHA := "f54805bb609a3e86fb2f0f0deff8b6f43872d0800610c9a354399291d1fc4682"
const CatalogSHA:="83eb3b7001e3d8a850d2590a0c7233448a62b5f4e058258fa3be3579b716ae9a"
const RuleText:="arpg/staged-quarry-boss-return-thread/1\nanchor_cost=2;charge=6;recast_delay=8;life=78;cooldown=75;step=before-core;scope=QuarryBoss/trapper\n"
const Cost:=2
const Charge:=6
const RecastDelay:=8
const Life:=78
const Cooldown:=75
static var _catalog_ok:=JSON.stringify(Catalog.data,"",true,true).sha256_text()==CatalogSHA

static func manifest()->String:
	# Keep duplicated numeric constants fail-closed rather than claiming old rules.
	var expected:="arpg/staged-quarry-boss-return-thread/1\nanchor_cost=%d;charge=%d;recast_delay=%d;life=%d;cooldown=%d;step=before-core;scope=QuarryBoss/trapper\n"%[Cost,Charge,RecastDelay,Life,Cooldown]
	return MANIFEST_SHA if RuleText==expected and _catalog_ok else ""

static func bad(error:String,tick:=0)->Dictionary:
	return {"ok":false,"error":error,"tick":tick}

static func start(marker:Variant, launch:Variant, pinned_sha:Variant, attempt:Variant, ticket:Variant)->Dictionary:
	var rules:=manifest()
	if rules=="": return bad("rules_or_catalog_unavailable")
	var b:=B.bind(marker,launch,pinned_sha,rules,attempt,ticket)
	if not b.ok: return bad(b.error)
	var lock:V.Lock=b.lock
	if lock.origin_id()!="trapper": return bad("origin_not_supported")
	for index in range(V.SLOT_COUNT):
		if lock.skill_at(index) not in ["","mine","return_thread"]:
			return bad("unsupported_boss_skill")
	var duel:=C.initial_state("trapper","quarry_boss",attempt.threat)
	if duel.is_empty(): return bad("boss_initialization")
	return {"ok":true,"lock":lock,"challenge":b.challenge,
		"state":{"boss":duel,"pressed":V.NONE,"energy":Charge,"anchor":{},"thread_ready":1,"stamp_sha":lock.digest()}}

## Project expiry once, before validating any next action. Neither caller gets
## a mutable reference into the previous battle.
static func _project(s:Dictionary)->Dictionary:
	var tick:int=s.boss.tick+1
	var anchor:Dictionary=s.anchor.duplicate()
	var ready:int=s.thread_ready
	var expired:bool=not anchor.is_empty() and tick>=anchor.expires
	if expired:
		anchor={}
		ready=tick+Cooldown
	return {"tick":tick,"anchor":anchor,"ready":ready,"expired":expired}

static func _plan(s:Dictionary, projected:Dictionary)->Dictionary:
	var d:Dictionary=s.boss
	var tick:int=projected.tick
	var anchor:Dictionary=projected.anchor
	var planting:=anchor.is_empty()
	var reason:="ready"
	if d.outcome!="running": reason="terminal"
	elif tick<d.dash_until: reason="active_dash"
	elif not planting and tick<anchor.recast: reason="recast_wait"
	elif planting and tick<projected.ready: reason="cooldown"
	elif planting and s.energy<Cost: reason="no_charge"
	return {"mode":"plant" if planting else "recall","available":reason=="ready","reason":reason,
		"tick":tick,"expired":projected.expired,"landing":Vector2i(d.x,d.y) if planting else anchor.at,
		"cost":Cost if planting else 0,"cooldown_until":projected.ready}

static func preview(s:Dictionary)->Dictionary:
	return _plan(s,_project(s))

## State is always obtained from start/advance inside the isolated replay loop.
static func advance(previous:Dictionary,lock:V.Lock,raw:Variant)->Dictionary:
	var tick:int=previous.boss.tick+1
	if lock==null or previous.stamp_sha!=lock.digest(): return bad("wrong_slot_lock",tick)
	if previous.boss.outcome!="running": return bad("post_terminal_frame",tick)
	var decoded:=V.decode(raw,lock,tick,previous.pressed)
	if not decoded.ok: return bad(decoded.error,tick)
	var f:V.Frame=decoded.frame
	var s:=previous.duplicate(true)
	var d:Dictionary=s.boss
	var effects:Array[String]=[]
	var projected:=_project(previous)
	s.anchor=projected.anchor
	s.thread_ready=projected.ready
	if projected.expired: effects.append("thread_expired")
	var move:=f.move
	var bits:=0
	if f.edge==V.PRESS or (f.edge==V.HOLD and f.skill_id=="light"):
		match f.skill_id:
			"light": bits=C.LIGHT
			"dash": bits=C.DASH
			"mine": bits=C.PLACE
			"return_thread":
				var expected:=_plan(previous,projected)
				if not expected.available:
					effects.append("thread_unavailable")
				elif expected.mode=="plant":
					s.anchor={"at":expected.landing,"recast":tick+RecastDelay,"expires":tick+Life}
					s.energy-=Cost
					effects.append("thread_planted")
				else:
					move=Vector2i.ZERO
					d.x=expected.landing.x
					d.y=expected.landing.y
					s.anchor={}
					s.thread_ready=tick+Cooldown
					effects.append("thread_recalled")
			_: return bad("unsupported_boss_skill",tick)
	# Return changes only player position before the actual kernel. No new
	# invulnerability, attack, phase skip, free warmup or boss state mutation.
	var stepped:=C.step(d,{"tick":tick,"actor_id":f.actor_id,"move_x":move.x,"move_y":move.y,
		"aim_x":f.aim.x,"aim_y":f.aim.y,"action_bits":bits})
	if not stepped.ok: return bad(stepped.error,tick)
	s.boss=stepped.state
	s.pressed=f.next_pressed
	return {"ok":true,"state":s,"events":stepped.events,"effects":effects}

static func replay(marker:Variant, launch:Variant, pinned_sha:Variant, attempt:Variant, ticket:Variant,
		raw:Variant, terminal_only:=true)->Dictionary:
	if not raw is PackedByteArray or raw.is_empty() or raw.size()%V.WIDTH!=0 or raw.size()>V.MAX_TICK*V.WIDTH:
		return bad("frame_tape_size")
	var opened:=start(marker,launch,pinned_sha,attempt,ticket)
	if not opened.ok: return opened
	var state:Dictionary=opened.state
	var specials:Array=[]
	for offset in range(0,raw.size(),V.WIDTH):
		var next:=advance(state,opened.lock,raw.slice(offset,offset+V.WIDTH))
		if not next.ok: return next
		state=next.state
		for effect:String in next.effects: specials.append([state.boss.tick,effect])
	if state.boss.outcome=="running" and terminal_only: return bad("nonterminal",state.boss.tick)
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update((RuleText+opened.challenge+"\n").to_utf8_buffer())
	h.update(raw)
	return {"ok":true,"state":state,"effects":specials,"proof_sha":h.finish().hex_encode()}
