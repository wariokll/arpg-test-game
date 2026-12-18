extends RefCounted
## Source-only experiment: a two-node stock-mine replacement, never a V1 rule.
const C:=preload("res://core/combat/fixture_combat.gd")
const S:=preload("res://core/expedition/signature_policy.gd")
const VERSION:="quarry/training/linked-fuse/1"
const RULE:="linked_mine_segment"
const UNIQUE:="linked_fuse_coil"
const NEUTRAL:="wayfarer_token"
const MIN_SPAN:=96
const MAX_SPAN:=384
const LIFETIME:=130
const DAMAGE:=6

# A detached comparison offer, not an inventory instance or proof of ownership.
static func training_offer(base:String)->Dictionary:
	if base not in [UNIQUE,NEUTRAL]:return {}
	return {"version":VERSION,"base_id":base,"origin":"trapper","rarity":"training",
		"slot":"relic","budget":8,"capacity":2,"base_stats":{"vitality":3,"strike":2,"guard":2,"speed":1},
		"rule_id":RULE if base==UNIQUE else ""}

static func _bad(error:String)->Dictionary:
	return {"ok":false,"error":error,"trace":[],"state":{}}

static func _cross(a:Vector2i,b:Vector2i)->int:
	return a.x*b.y-a.y*b.x

# Strictly between the endpoints; a foe already on the line has not entered
# again. Arrival on the open segment is enough, stationary motion is not.
static func crosses(a:Vector2i,b:Vector2i,old_pos:Vector2i,new_pos:Vector2i)->bool:
	var beam:=b-a
	var travel:=new_pos-old_pos
	var det:=_cross(beam,travel)
	if det==0:return false
	var along:=_cross(old_pos-a,travel)
	var step_hit:=_cross(old_pos-a,beam)
	if det<0:
		det=-det
		along=-along
		step_hit=-step_hit
	return 0<along and along<det and 0<step_hit and step_hit<=det

static func _enemy(s:Dictionary)->Vector2i:
	return Vector2i(s.enemy_x,s.enemy_y)

static func _node(s:Dictionary)->Dictionary:
	return {"position":Vector2i(s.mine_x,s.mine_y),"placed":s.tick}

# Nothing from this trace can serve as a resume input. Only exact ordinary V1
# input frames replayed from the real quarry initial state enter this lab.
static func replay(offer:Variant,frames:Array,tier:int=0)->Dictionary:
	if not offer is Dictionary or not offer.get("base_id") is String or frames.is_empty() \
			or frames.size()>C.MAX_TICK or tier not in [0,1]:return _bad("training_shape")
	var known:=training_offer(offer.base_id)
	if known.is_empty() or not S._typed_equal(known,offer):return _bad("training_offer")
	if offer.base_id==NEUTRAL:return C.replay("trapper",frames,"quarry_boss",tier)
	var state:=C.initial_state("trapper","quarry_boss",tier)
	var nodes:Array[Dictionary]=[]
	var trace:Array[Dictionary]=[]
	for f:Variant in frames:
		var old:=_enemy(state)
		var prev_ready:int=state.mine_ready
		var r:=C.step(state,f)
		if not r.ok:return _bad(r.error)
		state=r.state
		var t:int=state.tick
		var ev:Array=r.events
		if not nodes.is_empty() and t>=nodes[0].placed+LIFETIME:
			nodes.clear()
			C._emit(ev,t,C.MINE,C.MINE,"link_expire",RULE,"expired",0,["trap",RULE])
		# Core alone validates press edges, movement, dash, placement offset,
		# and the existing 24-tick cooldown. Its newly placed mine is not armed.
		if state.mine_placed==t:
			var candidate:=_node(state)
			var position:Vector2i=candidate.position
			var allowed:=nodes.size()<2
			if nodes.size()==1:
				var span:int=(position-nodes[0].position).length_squared()
				allowed=span>=MIN_SPAN*MIN_SPAN and span<=MAX_SPAN*MAX_SPAN
			state.mine_placed=-1
			state.mine_x=0
			state.mine_y=0
			if allowed:nodes.append(candidate)
			else:state.mine_ready=prev_ready
			for emitted:Dictionary in ev:
				if emitted.kind!="place" or emitted.skill_id!="mine":continue
				emitted.skill_id=RULE
				emitted.effect_id="anchor" if allowed else "invalid_span_or_pair_full"
				emitted.kind="link_place" if allowed else "link_refused"
				emitted.tags=["trap",RULE]
				emitted.position={"x":position.x,"y":position.y}
		if nodes.size()==2:
			var armed_at:int=nodes[1].placed+C.MINE_ARM
			if t==armed_at:C._emit(ev,t,C.MINE,C.MINE,"link_armed",RULE,"armed",0,["trap",RULE])
			# Preserve any terminal state already produced this tick. Unlike a
			# stock mine, the fuse cannot pre-empt a simultaneous enemy strike.
			if state.outcome=="running" and t>armed_at and crosses(nodes[0].position,nodes[1].position,old,_enemy(state)):
				nodes.clear()
				C._enemy_damage(state,ev,C.MINE,RULE,DAMAGE,["trap","paired",RULE])
				if state.enemy_hp==0:
					state.outcome="victory"
					C._emit(ev,t,0,0,"outcome","","victory",0,[])
		if ev.size()>C.MAX_EVENTS:return _bad("event_budget")
		trace.append({"state":state,"events":ev,"nodes":nodes.duplicate(true)})
	return {"ok":true,"error":"","state":state.duplicate(true),"trace":trace}
