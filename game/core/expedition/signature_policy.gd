extends RefCounted
## Pure signature layer for Authority: derive geometry from the committed Meta
## loadout; decode only the strict companion of a separately authorized ticket.
const Items := preload("res://core/items/items.gd")
const Meta := preload("res://core/meta/expedition.gd")
const Rules := preload("res://core/combat/signature_rules.gd")
const VERSION := Rules.VERSION
const STAMP_KEY := "signature_stamp"
const TICKET_KEY := "combat_rules"
const ITEM_FIELDS := ["ok","equipped","base_stats","capacity_used","activation_surcharge","raw_rating","rating","rule_ids"]
const LOADOUT_SIZE := 9 # Item fields plus Meta's effective_rolls (not a rule source).

static func stamp() -> Dictionary:
	return {"policy":VERSION}

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"error":error}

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

static func _neutral() -> Dictionary:
	return {"ok":true,"rule_ids":[],"ticket_extension":{},"challenge_suffix":[]}

## profile_owned and committed_loadout are successive trusted reducer outputs.
## Persistent record verification and synchronized loadout ownership are the
## caller's job. Replaying a genuine drop alone does NOT prove it was selected
## or owned. The normalizer repeats Items' selection check against ownership.
## private_stamp is null only when absent on a historical launch.
static func resolve(raw: Dictionary, profile_owned: Variant, committed_loadout: Variant,
		origin: String, private_stamp: Variant = null) -> Dictionary:
	if origin not in ["counter","trapper"]:
		return _bad("signature_origin")
	if private_stamp == null:
		return _neutral()
	if not _typed_equal(private_stamp,stamp()):
		return _bad("signature_stamp")
	if not committed_loadout is Dictionary or committed_loadout.size()!=LOADOUT_SIZE or not committed_loadout.has_all(ITEM_FIELDS) \
		or not committed_loadout.get("effective_rolls") is Dictionary or not committed_loadout.equipped is Dictionary \
		or committed_loadout.equipped.size()>8 or not profile_owned is Dictionary:
		return _bad("signature_loadout_shape")
	var selection := {}
	for slot in committed_loadout.equipped:
		var obj: Variant = committed_loadout.equipped[slot]
		if not obj is Dictionary or not obj.get("instance_id") is String or not slot is String:
			return _bad("signature_equipped_shape")
		selection[slot]=obj.instance_id
	var verified := Items.select_loadout(raw,profile_owned,selection,Meta.LIMITS)
	if not verified.ok:
		return _bad("signature_loadout_unverified")
	for k in ITEM_FIELDS:
		if not _typed_equal(verified[k],committed_loadout[k]):
			return _bad("signature_loadout_mismatch")
	var resolved := Rules.normalize(origin,verified.rule_ids)
	if not resolved.ok:
		return _bad("signature_rules")
	if resolved.active == "":
		return _neutral()
	var ids := [resolved.active]
	return {"ok":true,"rule_ids":ids.duplicate(),"ticket_extension":{TICKET_KEY:{"version":VERSION,"ids":ids.duplicate()}},
		"challenge_suffix":[VERSION,ids.duplicate()]}

## Decode the one optional pinned ticket field, not authorize a combat request.
## The host/coordinator must compare the complete ticket to its committed one.
static func decode_ticket(origin: String, ticket: Variant) -> Dictionary:
	if origin not in ["counter","trapper"]:
		return _bad("signature_origin")
	if not ticket is Dictionary:
		return _bad("signature_companion")
	if not ticket.has(TICKET_KEY):
		return {"ok":true,"rule_ids":[]}
	return decode_companion(origin,ticket[TICKET_KEY])

static func decode_companion(origin: String, companion: Variant) -> Dictionary:
	if not companion is Dictionary or companion.size()!=2 or not companion.has_all(["ids","version"]) \
		or typeof(companion.version)!=TYPE_STRING or companion.version!=VERSION:
		return _bad("signature_companion")
	var n := Rules.normalize(origin,companion.ids)
	if not n.ok or n.rule_ids.size()!=1 or n.active!=n.rule_ids[0]:
		return _bad("signature_companion")
	return {"ok":true,"rule_ids":n.rule_ids}
