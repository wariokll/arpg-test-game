extends RefCounted
## Pure staged expedition boundary. No profile open/write, launch dispatch,
## battle simulation, tape, V1 migration, outcomes or loot are implemented here.
const V := preload("res://core/skills/skill_frames_v2.gd")
const FORMAT := "expedition_combat_v2_stage_genesis_v1"
const PROTOCOL := "expedition-combat-v2-stage"
const PROFILE_ROOT := "expedition_combat_v2_stage/"
const CREATE_MODE := "explicit_new_profile"
const PROFILE_KEYS := ["format","protocol","profile_id"]
const ENTITLEMENT_KEYS := ["profile_id","origin","manifest_sha","graph_sha","eligible_ids"]
const PROPOSAL_KEYS := ["run_id","slots"]
const LAUNCH_KEYS := ["protocol","profile_id","run_id","origin","manifest_sha","graph_sha","slots"]
const ATTEMPT_KEYS := ["run_id","node","attempt","route_head_sha","encounter","threat"]
const LAUNCH_DOMAIN := "arpg/expedition/v2/staged-launch/1\n"
const SCOPE_DOMAIN := "arpg/expedition/v2/staged-attempt/1\n"
const CHALLENGE_DOMAIN := "arpg/expedition/v2/staged-challenge/1\n"

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"error":error}

static func _shape(d: Variant, keys: Array) -> bool:
	if typeof(d)!=TYPE_DICTIONARY or d.size()!=keys.size() or not d.has_all(keys):
		return false
	for k in d:
		if typeof(k)!=TYPE_STRING:
			return false
	return true

static func _atom(s: Variant, alphabet: String, minimum: int, maximum: int) -> bool:
	if typeof(s)!=TYPE_STRING or s.length()<minimum or s.length()>maximum:
		return false
	for ch in s:
		if not alphabet.contains(ch):
			return false
	return true

static func _id(s: Variant) -> bool:
	return _atom(s,"abcdefghijklmnopqrstuvwxyz0123456789_-",1,96)

static func _sha(s: Variant) -> bool:
	return _atom(s,"0123456789abcdef",64,64)

static func _typed_equal(a: Variant,b: Variant) -> bool:
	if typeof(a)!=typeof(b):
		return false
	if a is Dictionary:
		if a.size()!=b.size():
			return false
		for k in a:
			if not b.has(k) or not _typed_equal(a[k],b[k]):
				return false
		return true
	if a is Array:
		if a.size()!=b.size():
			return false
		for i in a.size():
			if not _typed_equal(a[i],b[i]):
				return false
		return true
	return a==b

## Describe, don't create. The caller must require a new private directory.
static func new_profile(profile_id: Variant, mode: Variant) -> Dictionary:
	if not _id(profile_id) or typeof(mode)!=TYPE_STRING or mode!=CREATE_MODE:
		return _bad("explicit_new_v2_profile_required")
	return {"ok":true,"relative_root":PROFILE_ROOT+profile_id,
		"marker":{"format":FORMAT,"protocol":PROTOCOL,"profile_id":profile_id}}

static func _valid_profile(marker: Variant) -> bool:
	return _shape(marker,PROFILE_KEYS) and typeof(marker.format)==TYPE_STRING and marker.format==FORMAT \
		and typeof(marker.protocol)==TYPE_STRING and marker.protocol==PROTOCOL and _id(marker.profile_id)

static func _context(launch: Dictionary, scope: String) -> Dictionary:
	return {"profile_id":launch.profile_id,"origin":launch.origin,"ticket_scope":scope,
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":launch.manifest_sha}

static func _launch_sha(launch: Dictionary) -> String:
	# All values have been checked against ASCII alphabets excluding LF and
	# pipes. Bind empty slots and their order without JSON/Variant serialization.
	return (LAUNCH_DOMAIN+"\n".join(PackedStringArray([launch.protocol,launch.profile_id,
		launch.run_id,launch.origin,launch.manifest_sha,launch.graph_sha,
		"|".join(PackedStringArray(launch.slots))]))+"\n").sha256_text()

## entitlement is an already verified authority result, NOT a request body.
## The controller supplies only proposed run ID and slot order.
static func freeze_launch(marker: Variant, entitlement: Variant, proposal: Variant) -> Dictionary:
	if not _valid_profile(marker):
		return _bad("wrong_profile_protocol")
	if not _shape(entitlement,ENTITLEMENT_KEYS) or not _id(entitlement.profile_id) or entitlement.profile_id!=marker.profile_id \
		or typeof(entitlement.origin)!=TYPE_STRING or not V.REGISTRY_WHITELIST.has(entitlement.origin) \
		or not _sha(entitlement.manifest_sha) or not _sha(entitlement.graph_sha) or typeof(entitlement.eligible_ids)!=TYPE_ARRAY \
		or entitlement.eligible_ids.size()>V.REGISTRY_WHITELIST[entitlement.origin].size():
		return _bad("invalid_entitlement")
	var allowed := {}
	for id in entitlement.eligible_ids:
		if typeof(id)!=TYPE_STRING or id not in V.REGISTRY_WHITELIST[entitlement.origin] or allowed.has(id):
			return _bad("invalid_entitlement")
		allowed[id]=true
	if not _shape(proposal,PROPOSAL_KEYS) or not _id(proposal.run_id) or typeof(proposal.slots)!=TYPE_ARRAY \
		or proposal.slots.size()!=V.SLOT_COUNT:
		return _bad("invalid_proposal")
	for slot in proposal.slots:
		if typeof(slot)!=TYPE_STRING or (slot!="" and not allowed.has(slot)):
			return _bad("slot_not_entitled")
	var launch := {"protocol":PROTOCOL,"profile_id":marker.profile_id,"run_id":proposal.run_id,"origin":entitlement.origin,
		"manifest_sha":entitlement.manifest_sha,"graph_sha":entitlement.graph_sha,"slots":proposal.slots.duplicate()}
	if V.make_stamp(_context(launch,"0".repeat(64)),launch.slots).is_empty():
		return _bad("invalid_ordered_slots")
	return {"ok":true,"launch":launch,"launch_sha":_launch_sha(launch)}

## launch_sha and loaded_manifest come from held authority/content state. The
## complete launch is not accepted merely because it has a matching self-hash.
static func _validate_launch(marker: Variant, launch: Variant, launch_sha: Variant, loaded_manifest: Variant) -> String:
	if not _valid_profile(marker):
		return "wrong_profile_protocol"
	if not _shape(launch,LAUNCH_KEYS) or typeof(launch.protocol)!=TYPE_STRING or launch.protocol!=PROTOCOL \
		or not _id(launch.profile_id) or launch.profile_id!=marker.profile_id \
		or not _id(launch.run_id) or not _sha(launch.manifest_sha) or not _sha(launch.graph_sha) \
		or not _sha(launch_sha) or not _sha(loaded_manifest):
		return "invalid_launch"
	if V.make_stamp(_context(launch,"0".repeat(64)),launch.slots).is_empty() or _launch_sha(launch)!=launch_sha:
		return "frozen_launch_mismatch"
	if launch.manifest_sha!=loaded_manifest:
		return "manifest_unavailable"
	return ""

## trusted_attempt is the already admitted route state. This prototype only
## fences one future boss encounter; it has NO authoritative V2 battle engine.
static func issue(marker: Variant, launch: Variant, launch_sha: Variant, loaded_manifest: Variant,
		trusted_attempt: Variant) -> Dictionary:
	var error := _validate_launch(marker,launch,launch_sha,loaded_manifest)
	if error!="":
		return _bad(error)
	if not _shape(trusted_attempt,ATTEMPT_KEYS) or not _id(trusted_attempt.run_id) or trusted_attempt.run_id!=launch.run_id \
		or not _id(trusted_attempt.node) \
		or typeof(trusted_attempt.attempt)!=TYPE_INT or trusted_attempt.attempt<1 or trusted_attempt.attempt>2147483647 \
		or not _sha(trusted_attempt.route_head_sha) or typeof(trusted_attempt.encounter)!=TYPE_STRING \
		or trusted_attempt.encounter!="quarry_boss" \
		or typeof(trusted_attempt.threat)!=TYPE_INT or trusted_attempt.threat not in [0,1]:
		return _bad("invalid_attempt_context")
	var attempted := trusted_attempt as Dictionary
	var scope := (SCOPE_DOMAIN+"\n".join(PackedStringArray([launch_sha,attempted.node,
		str(attempted.attempt),attempted.route_head_sha,attempted.encounter,str(attempted.threat)]))+"\n").sha256_text()
	var context := _context(launch,scope)
	var stamp := V.make_stamp(context,launch.slots)
	var challenge := (CHALLENGE_DOMAIN+scope+"\n"+str(stamp.sha)+"\n").sha256_text()
	return {"ok":true,"ticket":{"protocol":PROTOCOL,"wire_version":V.VERSION,"run_id":launch.run_id,
		"node":attempted.node,"attempt":attempted.attempt,"encounter":attempted.encounter,"threat":attempted.threat,
		"stamp":stamp,"challenge":challenge}}

static func bind(marker: Variant, launch: Variant, launch_sha: Variant, loaded_manifest: Variant,
		trusted_attempt: Variant, offered_ticket: Variant) -> Dictionary:
	var expected := issue(marker,launch,launch_sha,loaded_manifest,trusted_attempt)
	if not expected.ok:
		return expected
	if not _typed_equal(expected.ticket,offered_ticket):
		return _bad("ticket_mismatch")
	var stamp: Dictionary=expected.ticket.stamp
	var lock:=V.validate_lock(offered_ticket.stamp,_context(launch,stamp.ticket_scope),stamp.sha)
	if lock==null:
		return _bad("slot_lock_mismatch")
	return {"ok":true,"lock":lock,"challenge":expected.ticket.challenge}
