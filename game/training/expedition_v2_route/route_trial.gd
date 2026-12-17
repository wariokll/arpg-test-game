extends RefCounted
## Memory-only route proof. No app profile, persistence, currency, loot or entry point.
const W := preload("res://core/world/expedition_graph.gd")
const V := preload("res://core/skills/skill_frames_v2.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const B := preload("res://training/expedition_v2_stage/boundary.gd")
const ThreadReplay := preload("res://training/boss_thread/thread_replay.gd")
const Debt := preload("res://training/boss_debt/debt_replay.gd")
const Baseline := preload("res://training/expedition_v2_stage/boss_replay.gd")
const Content: JSON = preload("res://core/content/catalog_v1.json")
const WorldData := preload("res://core/world/builtin_catalog.gd")
const FORMAT := "quarry-v2-route-rehearsal/1"
const DOMAIN := "arpg/quarry-route-rehearsal/1\n"
const ROUTE_SHA := "a37083c64242e7574d7c796cab125b72916d0da62f3f94b8d00c5277fc0f4708"

var _profile := ""
var _origin := ""
var _slots: Array = []
var _graph: Dictionary = {}
var _node := ""
var _phase := ""
var _graph_sha := ""
var _launch_sha := ""
var _head := ""
var _scope: Dictionary = {}
var _boss_packet: Dictionary = {}
var _attempt := 0
var _receipt: Dictionary = {}
var _raw := PackedByteArray()

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"error":error}

static func _hash(label: String, data: Variant) -> String:
	return (DOMAIN + label + "\n" + JSON.stringify(data,"",true,true) + "\n").sha256_text()

static func _same(a: Variant,b: Variant) -> bool:
	return B._typed_equal(a,b)

func initial_launch(format: Variant, profile: Variant, run_id: Variant, seed_value: Variant,
		origin: Variant, slots: Variant, gear_mode: Variant) -> Dictionary:
	if not _graph.is_empty():
		return _bad("already_launched")
	if typeof(format)!=TYPE_STRING or format!=FORMAT or not B._id(profile) or not B._id(run_id) \
		or typeof(seed_value)!=TYPE_INT or typeof(origin)!=TYPE_STRING or origin not in ["counter","trapper"] \
		or typeof(gear_mode)!=TYPE_STRING or gear_mode!="explicit_fixture_no_gear":
		return _bad("launch_contract")
	if JSON.stringify(Content.data,"",true,true).sha256_text()!=Baseline.CATALOG_SHA:
		return _bad("catalog_drift")
	var shared := "guard" if origin=="counter" else "mine"
	var option := "stone_debt" if origin=="counter" else "return_thread"
	if typeof(slots)!=TYPE_ARRAY or slots.size()!=V.SLOT_COUNT or slots.count(shared)!=1 or slots.count(option)!=1:
		return _bad("launch_slots")
	for id in slots:
		if typeof(id)!=TYPE_STRING or id not in ["",shared,option]:
			return _bad("launch_slots")
	var g := W.for_run(run_id,seed_value)
	if g.is_empty() or W.validate(WorldData.DATA,g)!="":
		return _bad("route_graph")
	_profile=profile
	_origin=origin
	_slots=slots.duplicate()
	_graph=g
	_graph_sha=_hash("graph",g)
	_launch_sha=_hash("launch",[format,profile,run_id,seed_value,origin,_slots,_graph_sha,ROUTE_SHA,ThreadReplay.manifest(),Debt.manifest(),gear_mode])
	_head=_hash("begin",_launch_sha)
	_node=g.start
	_phase="choose"
	return view()

func view() -> Dictionary:
	return {"ok":true,"node":_node,"phase":_phase,"route_head":_head,"launch_sha":_launch_sha,
		"slots":_slots.duplicate(),"scope":_scope.duplicate(true),"next":W.preview(_graph,_node) if _phase=="choose" else [],
		"receipt":_receipt.duplicate(true)}

func enter(expected_head: Variant, next: Variant) -> Dictionary:
	if _phase!="choose" or typeof(expected_head)!=TYPE_STRING or expected_head!=_head \
		or typeof(next)!=TYPE_STRING or next not in _graph.nodes[_node].next:
		return _bad("route_edge")
	var previous := _node
	var next_head := _hash("edge",[_head,previous,next])
	var role: String = _graph.nodes[next].role
	if role in ["landmark","evac"]:
		_node=next
		_head=next_head
		_phase="beacon_no_rewards" if role=="landmark" else "evacuated_no_rewards"
		_scope={}
		_boss_packet={}
		_raw=PackedByteArray()
		return view()
	var made := _make_attempt(next,1,next_head,role)
	if not made.ok:
		return made
	_head=next_head
	_node=next
	_phase="battle"
	_attempt=1
	_scope=made.scope
	_boss_packet=made.boss_packet
	_raw=PackedByteArray()
	_receipt={}
	return view()

## This laboratory stop deliberately does not resolve a V1 item's reward.
func leave_beacon(expected_head: Variant) -> Dictionary:
	if _phase!="beacon_no_rewards" or typeof(expected_head)!=TYPE_STRING or expected_head!=_head:
		return _bad("not_beacon")
	_head=_hash("beacon_no_rewards",_head)
	_phase="choose"
	return view()

func _make_attempt(node_id: String, number: int, admission_head: String, role: String) -> Dictionary:
	var encounter := "quarry_boss" if role=="boss" else ("quarry_elite" if role=="elite" else "fixture")
	var enabled := _slots.duplicate()
	var manifest := ROUTE_SHA
	if encounter=="quarry_boss":
		manifest=Debt.manifest() if _origin=="counter" else ThreadReplay.manifest()
	else:
		for i in V.SLOT_COUNT:
			if enabled[i] in ["return_thread","stone_debt"]:
				enabled[i]=""
	var locked := {"format":FORMAT,"profile_id":_profile,"run_id":_graph.run_id,"origin":_origin,
		"node":node_id,"attempt":number,"route_head":admission_head,"launch_sha":_launch_sha,
		"graph_sha":_graph_sha,"encounter":encounter,"slots":enabled,"manifest_sha":manifest}
	locked["challenge"]=_hash("attempt",locked)
	var packet := {}
	if encounter=="quarry_boss":
		# Wrap the *existing* independently pinned reducer. Its staged ticket is
		# private and differs from the outer route challenge; never accept it from UI.
		var marker: Dictionary=B.new_profile(_profile,B.CREATE_MODE).marker
		var entitlement := {"profile_id":_profile,"origin":_origin,"eligible_ids":_slots.filter(func(id):return id!=""),
			"manifest_sha":manifest,"graph_sha":_graph_sha}
		var launch:=B.freeze_launch(marker,entitlement,{"run_id":_graph.run_id,"slots":_slots})
		if not launch.ok:
			return _bad("boss_launch")
		var a := {"run_id":_graph.run_id,"node":node_id,"route_head_sha":locked.challenge,
			"encounter":encounter,"threat":0,"attempt":number}
		var ticket:=B.issue(marker,launch.launch,launch.launch_sha,manifest,a)
		if not ticket.ok:
			return _bad("boss_ticket")
		packet={"marker":marker,"launch":launch.launch,"launch_sha":launch.launch_sha,"attempt":a,"ticket":ticket.ticket}
	else:
		var ctx := _base_context(locked)
		locked["stamp"]=V.make_stamp(ctx,enabled)
		if locked.stamp.is_empty():
			return _bad("base_slot_lock")
	return {"ok":true,"scope":locked,"boss_packet":packet}

func _base_context(scope: Dictionary) -> Dictionary:
	return {"profile_id":scope.profile_id,"origin":scope.origin,"ticket_scope":scope.challenge,
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":ROUTE_SHA}

func _replay_base(raw: PackedByteArray) -> Dictionary:
	var ctx := _base_context(_scope)
	var lock := V.validate_lock(_scope.stamp,ctx,_scope.stamp.sha)
	var state:=C.initial_state(_origin,_scope.encounter)
	var previous:=V.NONE
	for offset in range(0,raw.size(),V.WIDTH):
		if state.outcome!="running":
			return _bad("post_terminal_frame")
		var d:=V.decode(raw.slice(offset,offset+V.WIDTH),lock,state.tick+1,previous)
		if not d.ok:
			return _bad(d.error)
		var f: V.Frame=d.frame
		var bits:=0
		if f.edge==V.PRESS or (f.edge==V.HOLD and f.skill_id=="light"):
			bits={"light":C.LIGHT,"dash":C.DASH,"guard":C.GUARD,"mine":C.PLACE}.get(f.skill_id,-1)
			if bits<0:
				return _bad("unexpected_skill")
		var step:=C.step(state,{"tick":f.tick,"actor_id":f.actor_id,"move_x":f.move.x,"move_y":f.move.y,
			"aim_x":f.aim.x,"aim_y":f.aim.y,"action_bits":bits})
		if not step.ok:
			return _bad(step.error)
		state=step.state
		previous=f.next_pressed
	return {"ok":true,"state":state,"pressed":previous}

func _replay(raw: PackedByteArray) -> Dictionary:
	if _boss_packet.is_empty():
		return _replay_base(raw)
	var p:=_boss_packet
	var result:=Debt.replay(p.marker,p.launch,p.launch_sha,p.attempt,p.ticket,raw,false) if _origin=="counter" \
		else ThreadReplay.replay(p.marker,p.launch,p.launch_sha,p.attempt,p.ticket,raw,false)
	if not result.ok:
		return result
	return {"ok":true,"state":result.state.boss,"pressed":result.state.pressed}

func observe(ticket: Variant, raw: Variant) -> Dictionary:
	if _phase!="battle" or not _same(ticket,_scope):
		return _bad("wrong_attempt")
	if not raw is PackedByteArray or raw.is_empty() or raw.size()>V.MAX_TICK*V.WIDTH or raw.size()%V.WIDTH!=0:
		return _bad("wire_size")
	return _replay(raw)

func settle(ticket: Variant, raw: Variant) -> Dictionary:
	if _scope.is_empty() or not _same(ticket,_scope):
		return _bad("wrong_attempt")
	if _phase!="battle":
		if not _receipt.is_empty() and raw is PackedByteArray and raw==_raw:
			return {"ok":true,"receipt":_receipt.duplicate(true),"duplicate":true}
		return _bad("attempt_closed")
	var result:=observe(ticket,raw)
	if not result.ok:
		return result
	var s: Dictionary=result.state
	if s.outcome=="running":
		return _bad("nonterminal")
	if s.outcome not in ["victory","death","draw"]:
		return _bad("unknown_outcome")
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update((DOMAIN+"terminal\n"+_scope.challenge+"\n").to_utf8_buffer())
	hash.update(raw)
	_receipt={"challenge":_scope.challenge,"outcome":s.outcome,"tick":s.tick,"digest":hash.finish().hex_encode()}
	_raw=raw.duplicate()
	_head=_hash("battle",[_head,_receipt])
	match s.outcome:
		"victory": _phase="victory_no_rewards" if _scope.encounter=="quarry_boss" else "choose"
		"death": _phase="dead_no_rewards"
		"draw": _phase="draw_no_rewards"
	return {"ok":true,"receipt":_receipt.duplicate(true),"duplicate":false}

func retry_draw(expected_head: Variant) -> Dictionary:
	if _phase!="draw_no_rewards" or typeof(expected_head)!=TYPE_STRING or expected_head!=_head:
		return _bad("no_draw")
	var next_head:=_hash("retry_draw",[_head,_attempt+1])
	var made:=_make_attempt(_node,_attempt+1,next_head,_graph.nodes[_node].role)
	if not made.ok:
		return made
	_attempt+=1
	_head=next_head
	_phase="battle"
	_scope=made.scope
	_boss_packet=made.boss_packet
	_raw=PackedByteArray()
	_receipt={}
	return view()
