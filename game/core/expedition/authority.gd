extends RefCounted
## Route and reward reducer; only replayed commands, never caller snapshots or outcomes.
const W = preload("res://core/world/expedition_graph.gd")
const C = preload("res://core/combat/fixture_combat.gd")
const I = preload("res://core/items/items.gd")
const M = preload("res://core/meta/expedition.gd")
const T = preload("res://core/meta/threat_policy.gd")
const S = preload("res://core/expedition/signature_policy.gd")
const WardStudy := preload("res://training/ward_v1_trial/ward_kernel.gd")
const ADAPTER := "sluice_duel_elite_v1"
# Deliberately not ADAPTER: never invalidate legacy genesis, hashes, or Meta operation IDs.
const BOSS_RULES := "quarry_boss_v1"

static func digest(v: Variant) -> String:
	return JSON.stringify(v,"",true,true).sha256_text()

static func bad(msg: String) -> Dictionary:
	return {"ok":false,"error":msg}

static func blank(pair: Dictionary) -> Dictionary:
	return {"profile":pair.profile,"run":pair.run,"phase":"hub","node":"","archetype":"",
		"path":[],"challenge":"","outcome":"","last_battle":"","attempt":0,"contract_wins":{},
		"graph":{},"items":[],"last_receipts":[]}

static func _shape(cmd: Dictionary, keys: Array) -> bool:
	return cmd.size() == keys.size() and cmd.has_all(keys)

static func _meta(s: Dictionary, raw: Dictionary, op_key: String, kind: String, body: Dictionary, ops: Array) -> Dictionary:
	var op := {"id":"rt_"+digest([ADAPTER,op_key,kind]),"kind":kind,"body":body,"profile_id":s.profile.payload.id,
		"run_id":s.graph.run_id,"profile_rev":s.profile.revision,"run_rev":s.run.revision}
	var next := M.propose(raw,s.profile,s.run,op)
	if not next.ok: return next
	ops.append({"head":[s.profile.content_id,s.run.content_id],"op":op,"after":[next.profile.content_id,next.run.content_id]})
	s.profile = next.profile
	s.run = next.run
	s.last_receipts.append(next.receipt)
	return {"ok":true}

static func _drops(s: Dictionary, raw: Dictionary) -> Array:
	var bases := []
	for b in raw.bases:
		bases.append(b.id)
	var ids := W.offer_bases(s.graph,s.node,bases)
	var out := []
	for id in ids:
		var r := I.roll(raw,s.graph.seed,id.drop_id,id.base_id,s.graph.run_id)
		if not r.ok: return []
		out.append(r.item)
	return out

static func encounter(s: Dictionary) -> String:
	var role: String = s.graph.nodes[s.node].role
	if role == "boss" and s.get("boss_rules", "") == BOSS_RULES:
		return "quarry_boss"
	return "quarry_elite" if role in ["elite","boss"] else "fixture"

static func combat_threat(s: Dictionary) -> int:
	return s.get("threat",0) if encounter(s) == "quarry_boss" else 0

static func ticket(s: Dictionary) -> Dictionary:
	if s.get("phase") != "battle":
		return {}
	var out := {"run_id":s.graph.run_id,"node":s.node,"challenge":s.challenge,
		"origin":s.archetype,"encounter":encounter(s)}
	var tier := combat_threat(s)
	if tier != 0:
		out.threat = tier
	out.merge(s.get("signature_plan",{}).get("ticket_extension",{}).duplicate(true))
	if _ward_boss(s): out[WardStudy.TICKET_KEY]=WardStudy.companion(s[WardStudy.ADMISSION_KEY],s[WardStudy.SELECTED_KEY],WardStudy.choice(s.archetype))
	return out

static func _ward_boss(s:Dictionary)->bool:
	return s.has(WardStudy.SELECTED_KEY) and WardStudy.active_admission(s) and encounter(s)=="quarry_boss"

static func _challenge(s: Dictionary) -> String:
	var data := [ADAPTER,s.graph.version,encounter(s),s.graph.run_id,s.graph.seed,s.archetype,s.path,s.attempt,s.run.payload.loadout]
	# Exact historical hashing for both old command forms under tier 0.
	if s.get("threat",0) != 0:
		data.append_array([T.VERSION,s.threat,combat_threat(s)])
	data.append_array(s.get("signature_plan",{}).get("challenge_suffix",[]))
	if _ward_boss(s): data.append(WardStudy.companion(s[WardStudy.ADMISSION_KEY],s[WardStudy.SELECTED_KEY],WardStudy.choice(s.archetype)))
	return digest(data)

static func _combat(s: Dictionary, frames: Array) -> String:
	if frames.is_empty() or frames.size() > C.MAX_TICK: return ""
	var resolver:=WardStudy.bind(ticket(s))
	if resolver.is_empty(): return ""
	var state:Dictionary=resolver.initial
	for f in frames:
		var step:Dictionary=resolver.advance.call(state,f)
		if not step.ok: return ""
		state = step.state
	return state.outcome if state.outcome in ["victory","death","draw"] else ""

## Preflight only fresh live launches. Authority recomputes after Meta accepts
## the operation; this probe never grants a rule or touches persistent state.
static func wants_signature_stamp(raw: Dictionary, s: Dictionary, command: Dictionary) -> bool:
	if not command.get("archetype") is String:
		return false
	var plan := M.preview(raw,s.profile,{"seed":command.get("seed"),"selection":command.get("selection"),"insured":command.get("insured")})
	if not plan.ok:
		return false
	var verified := S.resolve(raw,s.profile.payload.owned,plan.loadout,command.archetype,S.stamp())
	return verified.ok and not verified.rule_ids.is_empty()

static func reduce(raw: Dictionary, prev: Dictionary, cmd: Dictionary) -> Dictionary:
	var s := prev.duplicate(true)
	s.last_receipts = []
	var ops := []
	var key := digest(cmd)
	var r: Dictionary
	match cmd.get("kind"):
		"launch":
			var keys := ["kind","run_id","seed","archetype","selection","insured"]
			if cmd.has("boss_rules"):
				if typeof(cmd.boss_rules) != TYPE_STRING or cmd.boss_rules != BOSS_RULES: return bad("launch_shape")
				keys.append("boss_rules")
			var tier := 0
			if cmd.has("threat_stamp"):
				var stamp: Variant = cmd.threat_stamp
				if not stamp is Dictionary or not _shape(stamp,["policy","tier"]) or stamp.policy != T.VERSION \
						or T.normalize(stamp.tier) != 1 or cmd.get("boss_rules") != BOSS_RULES:
					return bad("launch_threat_stamp")
				tier = stamp.tier
				keys.append("threat_stamp")
			var stamped_signature := cmd.has(S.STAMP_KEY)
			if stamped_signature:
				if not cmd[S.STAMP_KEY] is Dictionary or cmd[S.STAMP_KEY] != S.stamp() or cmd.get("boss_rules") != BOSS_RULES:
					return bad("launch_signature_stamp")
				keys.append(S.STAMP_KEY)
			var stamped_ward:=cmd.has(WardStudy.STAMP_KEY)
			var mode:=WardStudy.choice(cmd.get("archetype"))
			var earned:=WardStudy.earned_selection(s,cmd.get("selection"),mode) if stamped_ward else {}
			if stamped_ward:
				if (earned.is_empty() or tier!=0 or not WardStudy.eligible(s,cmd.get(S.STAMP_KEY),mode)
					or not S._typed_equal(cmd[WardStudy.STAMP_KEY],WardStudy.stamp(mode))):
					return bad("ward_study_admission")
				keys.append(WardStudy.STAMP_KEY)
			if not _shape(cmd,keys) or not cmd.run_id is String or not cmd.seed is int or not cmd.archetype is String or cmd.archetype not in ["counter","trapper"] or not cmd.selection is Dictionary or not cmd.insured is String:
				return bad("launch_shape")
			if s.phase not in ["hub","finished"]: return bad("run_active")
			if tier == 1:
				var access := T.from_verified_state(raw,s,cmd.selection,tier)
				if not access.ok: return access
				if not access.allowed: return bad(access.capability.voluntary.reason)
			s.threat = tier
			s.graph = W.for_run(cmd.run_id,cmd.seed)
			if s.graph.is_empty(): return bad("run_identity")
			s.merge({"phase":"choose","path":[],"node":s.graph.start,"archetype":cmd.archetype,"challenge":"","outcome":"","last_battle":"","attempt":0,"items":[]},true)
			s.boss_rules = cmd.get("boss_rules", "")
			r = _meta(s,raw,key,"launch",{"seed":cmd.seed,"selection":cmd.selection,"insured":cmd.insured},ops)
			if not r.ok: return r
			s.erase("signature_plan")
			s.erase(WardStudy.SELECTED_KEY)
			if stamped_signature:
				var plan := S.resolve(raw,s.profile.payload.owned,s.run.payload.loadout,s.archetype,cmd[S.STAMP_KEY])
				if not plan.ok: return plan
				if plan.rule_ids.is_empty(): return bad("inactive_signature_stamp")
				s.signature_plan = plan
				if stamped_ward:
					if plan.rule_ids!=[WardStudy.option(mode)]: return bad("ward_study_loadout")
					var equipped:Variant=s.run.payload.loadout.equipped.get(earned.slot)
					if not equipped is Dictionary or equipped.get("instance_id")!=earned.item or not WardStudy.matches_item(equipped,mode):
						return bad("ward_study_loadout")
					s[WardStudy.SELECTED_KEY]=earned
		"repair":
			if not _shape(cmd,["kind","run_id","expected_profile_revision","instance_id"]) \
					or not cmd.run_id is String or not cmd.expected_profile_revision is int \
					or cmd.expected_profile_revision<0 or not cmd.instance_id is String or cmd.instance_id.length()!=64:
				return bad("repair_shape")
			if s.phase!="finished": return bad("repair_in_hub_only")
			if cmd.run_id!=s.graph.get("run_id") or cmd.expected_profile_revision!=s.profile.revision:
				return bad("repair_stale")
			var item: Variant=s.profile.payload.owned.get(cmd.instance_id)
			if not item is Dictionary or item.get("instance_id")!=cmd.instance_id \
					or not raw.bases.any(func(base: Dictionary)->bool: return base.id==item.base_id and base.slot=="relic"):
				return bad("repair_item")
			if not s.profile.payload.wear.has(cmd.instance_id) or s.profile.payload.repair_charges<1:
				return bad("repair_unavailable")
			r=_meta(s,raw,key,"repair",{"instance_id":cmd.instance_id},ops)
			if not r.ok: return r
		"battle_open":
			if not _shape(cmd,["kind","run_id","node","challenge"]) or s.phase != "battle" \
					or cmd.run_id != s.graph.run_id or cmd.node != s.node or cmd.challenge != s.challenge:
				return bad("wrong_challenge")
			if s.get("open_battle","") == s.challenge:
				return bad("battle_already_open")
			s.open_battle = s.challenge
		"enter","battle","secure":
			if s.graph.is_empty() or cmd.get("run_id") != s.graph.run_id: return bad("wrong_run")
			match cmd.kind:
				"enter":
					if not _shape(cmd,["kind","run_id","from","to"]) or not cmd.to is String or s.phase!="choose" or cmd.from!=s.node or not cmd.to in s.graph.nodes[s.node].next:
						return bad("illegal_edge")
					s.path.append(cmd.to)
					if W.follow(s.graph,s.path)!=cmd.to: return bad("route")
					s.node=cmd.to
					s.attempt=0
					match s.graph.nodes[s.node].role:
						"landmark":
							s.items = _drops(s,raw)
							if s.items.size()!=2: return bad("invalid_landmark_pool")
							s.phase="offer"
						"evac":
							r=_meta(s,raw,key,"evacuate",{},ops)
							if not r.ok: return r
							WardStudy.remember_lift(s,s.last_receipts.back())
							s.phase="finished"
							s.outcome="evacuated"
						_:
							s.phase="battle"
							s.challenge=_challenge(s)
				"secure":
					if not _shape(cmd,["kind","run_id","node","choice"]) or s.phase!="offer" or cmd.node!=s.node or not cmd.choice is String:
						return bad("invalid_selection")
					r=_meta(s,raw,key,"landmark",{"options":s.items,"choice":cmd.choice},ops)
					if not r.ok: return r
					s.items=[]
					s.phase="choose"
				"battle":
					if not _shape(cmd,["kind","run_id","node","challenge","frames"]) or s.phase!="battle" or cmd.node!=s.node or cmd.challenge!=s.challenge or not cmd.frames is Array:
						return bad("wrong_challenge")
					if _ward_boss(s) and s.get("open_battle","")!=s.challenge:
						return bad("ward_study_battle_not_open")
					var outcome := _combat(s,cmd.frames)
					if outcome.is_empty(): return bad("invalid_or_incomplete_replay")
					s.last_battle=outcome
					s.challenge=""
					if outcome=="draw":
						s.attempt+=1
						s.challenge=_challenge(s)
					elif outcome=="death":
						r=_meta(s,raw,key,"die",{},ops)
						if not r.ok: return r
						s.phase="finished"
						s.outcome="dead"
					else:
						s.phase="choose"
						var role: String=s.graph.nodes[s.node].role
						if role in ["elite","boss"]:
							var found := _drops(s,raw)
							if found.size()!=1: return bad("invalid_drop_pool")
							r=_meta(s,raw,key,"found",{"item":found[0]},ops)
							if not r.ok: return r
						if role=="boss":
							r=_meta(s,raw,key,"evacuate",{},ops)
							if not r.ok: return r
							s.contract_wins[s.graph.run_id]=s.graph.contract_id
							# Derived only here after the real boss and reward operations.
							if encounter(s)=="quarry_boss" and s.graph.contract_id==T.FIRST_CONTRACT and not s.has("first_quarry_clear"):
								s.first_quarry_clear={"run_id":s.graph.run_id,"battle_digest":key}
							s.phase="finished"
							s.outcome="boss_victory"
		_: return bad("unknown_command")
	return {"ok":true,"state":s,"ops":ops}

static func view(s: Dictionary) -> Dictionary:
	var g: Dictionary=s.graph
	var out := {"ok":true,"phase":s.phase,"run_id":g.get("run_id",""),"seed":g.get("seed",0),
		"node":s.node,"archetype":s.archetype,"adapter":ADAPTER,"encounter":encounter(s) if s.phase=="battle" else "","challenge":s.challenge,
		"choices":W.preview(g,s.node) if s.phase=="choose" else [],
		"offers":s.items.duplicate(true),"outcome":s.outcome,"last_battle":s.last_battle,
		"contract_wins":s.contract_wins.duplicate(),"receipts":s.last_receipts.duplicate(true),
		"owned":s.profile.payload.owned.duplicate(true),"pending":s.run.payload.pending.duplicate(true),
		"loadout":s.run.payload.loadout.duplicate(true),"wear":s.profile.payload.wear.duplicate(true),
		"threat":s.get("threat",0),"ticket":ticket(s),
		"battle_resumable":s.phase=="battle" and s.get("open_battle","") == s.challenge}
	# A command precondition and remaining charge, never a new stored field.
	if s.phase=="finished":
		out.repair={"profile_revision":s.profile.revision,"charges":s.profile.payload.repair_charges}
	return out
