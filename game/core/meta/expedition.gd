extends RefCounted

# A pure two-snapshot proposal, not a save-file implementation.
const Items := preload("res://core/items/items.gd")
const PS := "profile_v1"
const RS := "run_v1"
const LIMITS := {"relic_capacity":4, "soft_knee":10, "ceiling":12}
const OPEN := ["outbound", "beyond_landmark"]

static func _bad(reason: String) -> Dictionary:
	return {"ok":false, "error":reason}

static func _id(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 80:
		return false
	for i in value.length():
		if not "abcdefghijklmnopqrstuvwxyz0123456789_-".contains(value[i]):
			return false
	return true

static func _shape(value: Variant, keys: Array) -> bool:
	return value is Dictionary and value.size() == keys.size() and value.has_all(keys)

static func _digest(data: Variant) -> String:
	return JSON.stringify(data, "", true, true).sha256_text()

static func _slot(schema: String, revision: int, payload: Dictionary) -> Dictionary:
	return {"schema":schema, "revision":revision, "payload":payload,
		"content_id":_digest([schema, revision, payload])}

static func _valid_slot(value: Variant, schema: String) -> bool:
	if not _shape(value, ["schema","revision","payload","content_id"]):
		return false
	return value.schema == schema and value.revision is int and value.revision >= 0 and value.payload is Dictionary and value.content_id == _digest([schema,value.revision,value.payload])

static func new_pair(raw: Dictionary, profile_id: String, starting_items: Array = []) -> Dictionary:
	if not _id(profile_id):
		return _bad("profile_id")
	var owned := {}
	for item in starting_items:
		var checked := Items.check_instance(raw,item)
		if not checked.ok or owned.has(checked.item.instance_id):
			return _bad("starting_item")
		owned[checked.item.instance_id] = checked.item
	var profile := _slot(PS,0,{"id":profile_id,"owned":owned,"wear":{},"knowledge":{},
		"repair_charges":1,"runs":{}})
	var run := _slot(RS,0,{"owner":profile_id,"profile_head":profile.content_id,
		"id":"","stage":"hub","seed":0,"seen":{},"pending":{},"landmark_choice":"",
		"loadout":{},"insured":"","risk":{},"journal":{}})
	return {"ok":true,"profile":profile,"run":run}

# At most one explicit affix per deployed, undamaged item is eligible. Its
# numeric contribution decreases by one until repaired. Rules never enter
# this ledger, and the base instance stays replay-verifiable by Items.
static func _risk(seed_value: int, equipped: Dictionary, insured: String, wear: Dictionary) -> Dictionary:
	var best := ""
	var result := {}
	for item in equipped.values():
		if item.instance_id == insured or wear.has(item.instance_id):
			continue
		for affix in item.explicit_rolls:
			if int(affix.value) < 1:
				continue
			var tie := _digest(["meta.wear.v1",seed_value,item.instance_id,affix.affix_id])
			if best.is_empty() or tie < best:
				best = tie
				result = {"instance_id":item.instance_id,"affix_id":affix.affix_id,
					"from":int(affix.value),"to":int(affix.value)-1}
	return result

static func preview(raw: Dictionary, profile: Dictionary, body: Variant) -> Dictionary:
	if not _valid_slot(profile,PS) or not _shape(body,["seed","selection","insured"]):
		return _bad("plan_shape")
	if not body.seed is int or body.seed < 0 or body.seed > 2147483647 or not body.insured is String:
		return _bad("plan_values")
	var loadout := Items.select_loadout(raw,profile.payload.owned,body.selection,LIMITS)
	if not loadout.ok:
		return loadout
	if not body.insured.is_empty() and not body.insured in body.selection.values():
		return _bad("insurance_not_deployed")
	# Keep canonical item instances intact; the deployment consumes this view
	# of actual rolls in place of the unmodified explicit numeric values.
	var effective := {}
	for item in loadout.equipped.values():
		var rolls: Array = item.explicit_rolls.duplicate(true)
		var worn: Dictionary = profile.payload.wear.get(item.instance_id,{})
		for affix in rolls:
			if worn.get("affix_id","") == affix.affix_id:
				affix.value = worn.to
		effective[item.instance_id] = rolls
	loadout.effective_rolls = effective
	return {"ok":true,"loadout":loadout,"risk":_risk(body.seed,loadout.equipped,body.insured,profile.payload.wear)}

static func _fresh_drop(raw: Dictionary, item: Variant, p: Dictionary, r: Dictionary) -> Dictionary:
	var checked := Items.check_instance(raw,item)
	if not checked.ok:
		return checked
	var v: Dictionary = checked.item
	if v.run_id != r.id or int(v.run_seed) != r.seed:
		return _bad("foreign_drop")
	if r.seen.has(v.instance_id) or p.owned.has(v.instance_id):
		return _bad("claimed_drop")
	return checked

# op fields include the expected revisions in the retry fingerprint. Callers
# retry the ORIGINAL command, not a newly constructed command at current revs.
static func propose(raw: Dictionary, profile: Variant, run: Variant, op: Variant) -> Dictionary:
	if not _valid_slot(profile,PS) or not _valid_slot(run,RS):
		return _bad("invalid_snapshot")
	var prev: Dictionary = profile.payload
	var state: Dictionary = run.payload
	if state.owner != prev.id or state.profile_head != profile.content_id:
		return _bad("mixed_snapshots")
	if not _shape(op,["id","profile_id","run_id","profile_rev","run_rev","kind","body"]):
		return _bad("op_shape")
	if op.profile_id != prev.id or not _id(op.id) or not _id(op.run_id) or not _id(op.kind) or not op.body is Dictionary:
		return _bad("op_identity")
	if not op.profile_rev is int or not op.run_rev is int:
		return _bad("op_revision_type")
	var fingerprint := _digest(op)
	if state.journal.has(op.id):
		var prior: Dictionary = state.journal[op.id]
		if prior.fingerprint != fingerprint:
			return _bad("op_id_conflict")
		return {"ok":true,"retry":true,"profile":profile.duplicate(true),"run":run.duplicate(true),
			"receipt":prior.receipt.duplicate(true)}
	if op.profile_rev != profile.revision or op.run_rev != run.revision:
		return _bad("stale_revision")
	if op.kind != "launch" and op.run_id != state.id:
		return _bad("wrong_run")
	var p := prev.duplicate(true)
	var r := state.duplicate(true)
	var change := _transition(raw,profile,p,r,op)
	if not change.ok:
		return change
	var next_profile: Dictionary = profile.duplicate(true) if p == prev else _slot(PS,profile.revision+1,p)
	var receipt := {"op_id":op.id,"kind":op.kind,"profile_id":op.profile_id,"run_id":op.run_id,
		"profile_rev":next_profile.revision, "run_rev":run.revision+1,"outcome":change.outcome}
	r.profile_head = next_profile.content_id
	r.journal[op.id] = {"fingerprint":fingerprint,"receipt":receipt.duplicate(true)}
	return {"ok":true,"retry":false,"base_heads":[profile.content_id,run.content_id],
		"profile":next_profile,"run":_slot(RS,run.revision+1,r),
		"receipt":receipt}

# Pure CAS precondition for an already trusted proposal, not a write.
# The actual writer must execute the same comparison while holding its
# authoritative lock / transaction, not rely on an earlier successful check.
static func matches_base(current_profile: Variant, current_run: Variant, proposal: Variant) -> bool:
	if not _valid_slot(current_profile,PS) or not _valid_slot(current_run,RS):
		return false
	if not proposal is Dictionary or proposal.get("ok") != true or proposal.get("retry") != false:
		return false
	return proposal.get("base_heads") == [current_profile.content_id,current_run.content_id]

static func _transition(raw: Dictionary, profile: Dictionary, p: Dictionary, r: Dictionary, op: Dictionary) -> Dictionary:
	var body: Dictionary = op.body
	var result := {}
	match op.kind:
		"launch":
			if r.stage in OPEN or p.runs.has(op.run_id):
				return _bad("run_busy_or_reused")
			var plan := preview(raw,profile,body)
			if not plan.ok:
				return plan
			p.runs[op.run_id] = true
			r.merge({"id":op.run_id,"seed":body.seed,"stage":"outbound","seen":{},"pending":{},
				"landmark_choice":"","loadout":plan.loadout,"insured":body.insured,"risk":plan.risk},true)
			result = {"risk":plan.risk.duplicate(true),"rating":plan.loadout.rating}
		"found":
			if r.stage not in OPEN or not _shape(body,["item"]):
				return _bad("not_exploring")
			var found := _fresh_drop(raw,body.item,p,r)
			if not found.ok:
				return found
			r.pending[found.item.instance_id] = found.item
			r.seen[found.item.instance_id] = true
			result = {"pending":found.item.instance_id}
		"landmark":
			if r.stage != "outbound" or not _shape(body,["options","choice"]) or not body.options is Array or body.options.size() != 2 or not body.choice is String:
				return _bad("landmark_shape_or_stage")
			# Trusted room controller awards exactly this fixed landmark once.
			# All options are consumed together, including the declined one.
			var offers := {}
			var bases := {}
			for item in body.options:
				var found := _fresh_drop(raw,item,p,r)
				if not found.ok:
					return found
				if bases.has(found.item.base_id):
					return _bad("repeated_option")
				bases[found.item.base_id] = true
				offers[found.item.instance_id] = found.item
				r.seen[found.item.instance_id] = true
			if not offers.has(body.choice):
				return _bad("choice_not_offered")
			p.owned[body.choice] = offers[body.choice]
			p.knowledge["first_landmark"] = true
			r.stage = "beyond_landmark"
			r.landmark_choice = body.choice
			result = {"secured":body.choice,"knowledge":"first_landmark"}
		"evacuate", "die":
			if r.stage not in OPEN or not body.is_empty():
				return _bad("not_exploring")
			var ids: Array = r.pending.keys()
			ids.sort()
			var evacuated: bool = op.kind == "evacuate"
			var wear: Dictionary = {} if evacuated else r.risk.duplicate(true)
			if evacuated:
				p.owned.merge(r.pending)
			elif not wear.is_empty():
				p.wear[wear.instance_id] = wear.duplicate(true)
			r.pending = {}
			r.stage = "evacuated" if evacuated else "dead"
			result = {"secured_now":ids if evacuated else [],"lost": [] if evacuated else ids,
				"landmark_choice":r.landmark_choice,"wear":wear}
		"repair":
			if r.stage not in ["evacuated","dead"] or not _shape(body,["instance_id"]) or not body.instance_id is String:
				return _bad("repair_in_hub_only")
			if not p.wear.has(body.instance_id) or p.repair_charges < 1:
				return _bad("repair_unavailable")
			p.wear.erase(body.instance_id)
			p.repair_charges -= 1
			result = {"repaired":body.instance_id,"cost":1}
		_:
			return _bad("unknown_op")
	return {"ok":true,"outcome":result}
