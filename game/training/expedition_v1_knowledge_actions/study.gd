extends RefCounted
## Pure disposable encounter sample. Not a game launcher, journal writer or unlock.
const Co:=preload("res://core/expedition/coordinator.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const A:=preload("res://core/expedition/authority.gd")
const Items:=preload("res://core/items/item_resource.gd")
const Gate:=preload("res://training/expedition_v1_live_journal/admission.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")
const Pair:=preload("res://training/skill_pair/pair.gd")
const Lab:=preload("res://training/action_registry/registry.gd")
const FORMAT:="quarry-known-content-actions-proof/1"
const SHOVE:=2048
const RETENSION:=4096
const STUDY_PROFILE:="knowledge_lab_"

static func rules_sha()->String:
	return R.digest(FORMAT,{"shove":SHOVE,"mine_retension":RETENSION,"one_attempt_per_replay":true,
		"only_armed_tension":true,"consumes_normal_input":true,"position_before_core":true,
		"retension_clock":"original_expiry_v2_requires_first_legal_contact_before_expiry",
		"knowledge":"first_landmark","shove_shape":Pair.Def.data.shove,"retension_shape":Lab.RULES.data.skills.retract_mine})

class Bound extends RefCounted:
	var _current:Dictionary
	var _source:Dictionary
	var _uses:=1
	var _held:=false
	# Only for the currently relocated ordinary object. The Core's
	# mine_placed acts as its arm clock until the original expiry tick.
	var _origin_mine:Dictionary={}

	func _init(initial:Dictionary,source:Dictionary)->void:
		_current=initial.duplicate(true)
		_source=source.duplicate(true)

	func fork()->Bound:
		var copy:=Bound.new(_current,_source)
		copy._uses=_uses
		copy._held=_held
		copy._origin_mine=_origin_mine.duplicate(true)
		return copy

	func _mine_geometry(s:Dictionary)->Dictionary:
		var g:=C.mine_geometry(s)
		if not g.is_empty() and not _origin_mine.is_empty():
			g.expires_tick=_origin_mine.expires
			g.original_placed_tick=_origin_mine.placed
		return g

	func view()->Dictionary:
		var out:={"combat":_current.duplicate(true),"remaining":_uses,"held":_held}
		if _current.archetype=="trapper":
			# Use this geometry for the presentation rather than deriving
			# the deadline from the embedded ordinary arm-clock snapshot.
			out.mine=_mine_geometry(_current)
		return out

	func context()->Dictionary:
		return _source.duplicate(true)

	func preview(aim:Vector2i)->Dictionary:
		if maxi(absi(aim.x),absi(aim.y))>1:return {}
		return _preview(_current,aim)

	func _preview(s:Dictionary,aim:Vector2i)->Dictionary:
		if _uses!=1 or _held or s.outcome!="running":return {"available":false,"reason":"spent_or_held"}
		var t:int=s.tick+1
		if t<s.dash_until:return {"available":false,"reason":"dash_motion"}
		if s.archetype=="counter":
			var p:=Pair.shape({"duel":s,"ready":1,"charge":int(Pair.Def.data.shove.cost)},aim)
			return {"available":p.usable and aim!=Vector2i.ZERO,"contact":p.contact,"from":p.from,"to":p.to}
		var geometry:=_mine_geometry(s)
		if geometry.is_empty() or t<=geometry.armed_tick:
			return {"available":false,"reason":"mine_not_live"}
		var rearm:=t+C.MINE_ARM
		# Core expiry is before contact, and the arm tick itself is
		# not a valid contact tick. Guarantee at least one usable tick.
		if t>=geometry.expires_tick:
			return {"available":false,"reason":"mine_expired","expires":geometry.expires_tick}
		if rearm+1>=geometry.expires_tick:
			return {"available":false,"reason":"no_contact_window","arm":rearm,
				"first_contact":rearm+1,"expires":geometry.expires_tick}
		var p:=Lab.preview({"duel":s,"ready":{},"energy":int(Lab.RULES.data.skills.retract_mine.cost)},"retract_mine",aim)
		return {"available":p.usable,"contact":p.contact,"from":p.from,"to":p.to,
			"arm":rearm,"first_contact":rearm+1,"expires":geometry.expires_tick}

	func step(wire:Variant)->Dictionary:
		var action:Variant=wire.get("action_bits") if wire is Dictionary else null
		var extra:bool=action is int and action in [SHOVE,RETENSION]
		var frame:Variant=wire
		var state:=_current.duplicate(true)
		var proof:Dictionary={}
		var origin_mine:=_origin_mine
		var paid:=false
		if extra:
			if not R.exact_keys(wire,C.FRAME_KEYS):return R.bad("content_frame_shape")
			if (action==SHOVE)!=(state.archetype=="counter"):return R.bad("content_foreign_role")
			frame=wire.duplicate()
			frame.action_bits=0
			var issue:=C._validate_frame(state,frame)
			if not issue.is_empty():return R.bad(issue)
			if wire.move_x!=0 or wire.move_y!=0 or (action==SHOVE and wire.aim_x==0 and wire.aim_y==0):
				return R.bad("content_frame_intent")
			var p:=_preview(state,Vector2i(wire.aim_x,wire.aim_y))
			proof={"tick":int(wire.tick),"action":"shove" if action==SHOVE else "retract_mine",
				"status":"unavailable","preview":p}
			if p.get("available",false):
				paid=true
				proof.status="miss"
				if p.contact and p.from!=p.to:
					if action==SHOVE:
						state.enemy_x=p.to.x
						state.enemy_y=p.to.y
						proof.status="pushed"
					else:
						origin_mine={"placed":state.mine_placed,"expires":int(p.expires)}
						state.mine_x=p.to.x
						state.mine_y=p.to.y
						state.mine_placed=frame.tick
						proof.status="rearmed"
		if not origin_mine.is_empty() and frame is Dictionary and frame.get("tick") is int and frame.tick>=origin_mine.expires:
			# The old object is still present during this frame's native
			# input. Restore its original expiry clock just for Core's
			# ordinary expire-before-contact sequence, not a synthetic event.
			state.mine_placed=origin_mine.placed
		var played:=C.step(state,frame)
		if not played.ok:return R.bad(played.error)
		_current=played.state
		_origin_mine=origin_mine if played.state.mine_placed>=0 else {}
		_held=extra
		if paid:_uses-=1
		return {"ok":true,"state":view(),"events":played.events.duplicate(true),"study":proof}

static func _unlocked(p:Dictionary)->bool:
	return p.get("knowledge") is Dictionary and p.knowledge.get("first_landmark") is bool and p.knowledge.first_landmark

static func _clean(d:DirAccess)->bool:
	if d==null:return false
	for name:String in ["route.lock","route.pending"]:
		if d.is_link(name) or d.file_exists(name) or d.dir_exists(name):return false
	return true

static func open(session:Co,ticket:Variant)->Dictionary:
	# The trusted private harness passes its actual Coordinator, NOT data
	# submitted by a player. Its normal session opening did the authority replay.
	if session==null or not session._profile_id.begins_with(STUDY_PROFILE) or not session._starting.is_empty():
		return R.bad("private_knowledge_source")
	var s:Dictionary=session._state
	var root:=Co.Store._root(session._root)
	if not _clean(root) or s.is_empty():return R.bad("knowledge_busy")
	var g:=Gate._record(root,"genesis",65536)
	var meta:=Co.Store.load(session._root.path_join("ledger"))
	var expected_genesis:={"format":Co.FORMAT,"adapter":A.ADAPTER,"profile_id":session._profile_id,
		"items":[],"catalog":A.digest(Items.copy_v1())}
	if not R.Typed._typed_equal(g.get("data"),expected_genesis) or not meta.ok \
			or not R.Typed._typed_equal(meta.head,Gate._heads(s)):
		return R.bad("knowledge_detached_source")
	if not _unlocked(meta.profile.payload):return R.bad("knowledge_first_landmark")
	if s.phase!="battle" or not R.Typed._typed_equal(ticket,session.challenge_ticket()) \
			or s.get("open_battle")!=ticket.get("challenge") or A.combat_threat(s)!=0 \
			or not meta.run.payload.loadout.equipped.is_empty() or not session.view().battle_resumable:
		return R.bad("knowledge_ticket")
	var tip:=Gate._record(root,Gate._name(session._route_seq,"tip"),65536)
	var side:=Co.Progress.read(root,ticket)
	if tip.is_empty() or tip.file_sha!=session._tip_file_sha or not R.Typed._typed_equal(tip.data.get("heads"),meta.head) \
			or not side.ok or not side.frames.is_empty() or side.state.tick!=0 or side.state.has("active_signature") \
			or not Gate._empty_boss_sidecar(root,ticket):
		return R.bad("knowledge_opening")
	if not _clean(root) or Gate._record(root,Gate._name(session._route_seq,"tip"),65536).get("file_sha")!=tip.file_sha:
		return R.bad("knowledge_changed")
	var evidence:={"format":FORMAT,"rules_sha":rules_sha(),"profile":session._profile_id,"genesis":g.file_sha,
		"checkpoint_heads":meta.head.duplicate(),"tip":tip.file_sha,"ticket":ticket.duplicate(true),
		"knowledge":"first_landmark","initial_sha":A.digest(side.state),"kit":"zero"}
	return {"ok":true,"binding":Bound.new(side.state,evidence),"proof":evidence.duplicate(true),
		"durable":false,"can_settle":false,"ordinary":false}
