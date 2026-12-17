extends RefCounted

const Catalog := preload("res://core/items/item_catalog.gd")

# No global rand*, wall clock, shared cursor, disk or mutable registry.
static func digest(parts: Array) -> String:
	return JSON.stringify(parts).sha256_text()

static func pick_below(seed_hex: String, domain: String, bound: int) -> int:
	# Rejection sampling on unsigned 32-bit words. bound validated upstream.
	var threshold: int = 4294967296 - (4294967296 % bound)
	var nonce := 0
	while true:
		var word := digest(["items.word.v1", seed_hex, domain, nonce]).substr(0,8).hex_to_int()
		if word < threshold:
			return word % bound
		nonce += 1
	return 0

static func prepare_catalog(raw: Variant) -> Dictionary:
	return Catalog.prepare(raw)

static func _ready(snapshot: Variant) -> bool:
	return snapshot is Catalog.Prepared and snapshot.ready()

static func roll(raw: Variant, run_seed: Variant, drop_id: Variant, base_id: Variant, run_id: Variant) -> Dictionary:
	var prepared := prepare_catalog(raw)
	if not prepared.ok:
		return prepared
	return roll_prepared(prepared.catalog,run_seed,drop_id,base_id,run_id)

static func roll_prepared(snapshot: Variant, run_seed: Variant, drop_id: Variant, base_id: Variant, run_id: Variant) -> Dictionary:
	if not _ready(snapshot):
		return Catalog.fail("prepared_catalog_required")
	return _roll(snapshot._index,run_seed,drop_id,base_id,run_id)

# A reward event's identity is not the selected base, an authorization,
# or a profile record. The caller pins the event and resolves one choice.
static func drop_identity(run_seed: Variant, drop_id: Variant, run_id: Variant) -> Dictionary:
	if not Catalog.integer(run_seed,0,2147483647) or not Catalog.token(drop_id) or not Catalog.token(run_id):
		return Catalog.fail("drop_identity")
	return {"ok":true,
		"instance_id":digest(["items.instance.v1",run_id,drop_id]),
		"seed":digest(["items.loot.v1",int(run_seed),drop_id])}

static func _roll(catalog: Dictionary, run_seed: Variant, drop_id: Variant, base_id: Variant, run_id: Variant) -> Dictionary:
	var identity := drop_identity(run_seed,drop_id,run_id)
	if not identity.ok:
		return identity
	if not Catalog.token(base_id) or not catalog.bases.has(base_id):
		return Catalog.fail("unknown_base")
	var b: Dictionary = catalog.bases[base_id]
	var seed_hex: String = identity.seed
	var rolls: Array = []
	var first_id := ""
	var rules: Array = [] if b.rule_id == "" else [b.rule_id]
	for position in 2:
		var ids: Array = catalog.pockets[base_id][position]
		var avoided: Dictionary = {} if position == 0 else catalog.conflicts[first_id]
		var total := 0
		for id in ids:
			if not avoided.has(id):
				total += int(catalog.affixes[id].weight)
		var draw := pick_below(seed_hex,"choice:" + b.pools[position],total)
		for id in ids:
			if avoided.has(id):
				continue
			var a: Dictionary = catalog.affixes[id]
			draw -= int(a.weight)
			if draw >= 0:
				continue
			var magnitude := int(a.min) + pick_below(seed_hex,"value:" + id,int(a.max) - int(a.min) + 1)
			rolls.append({"affix_id":id,"axis":a.axis,"value":magnitude})
			if position == 0:
				first_id = id
			if a.rule_id != "" and not rules.has(a.rule_id):
				rules.append(a.rule_id)
			break
	rules.sort()
	return {"ok":true,"item":{
		"schema":1,"instance_id":identity.instance_id,"run_id":run_id,"drop_id":drop_id,
		"run_seed":int(run_seed),"base_id":base_id,"seed":seed_hex,"rarity":b.rarity,
		"level":int(b.level),"explicit_rolls":rolls,"condition":"intact","rule_ids":rules
	}}

# Match the canonical envelope recursively, allowing only JSON's conversion
# of whole bounded numbers to floats. No coercion of strings/bools/extras.
static func _matches(expected: Variant, actual: Variant) -> bool:
	if expected is int:
		return Catalog.integer(actual,expected,expected)
	if typeof(expected) != typeof(actual):
		return false
	if expected is Dictionary:
		if not Catalog.exact(actual,expected.keys()):
			return false
		for key in expected:
			if not _matches(expected[key],actual[key]):
				return false
		return true
	if expected is Array:
		if expected.size() != actual.size():
			return false
		for i in expected.size():
			if not _matches(expected[i],actual[i]):
				return false
		return true
	return expected == actual

# Verifies generated state, never provenance/authorization. A transaction
# ledger (not this replay) decides who owns the item and whether it is worn.
static func check_instance(raw: Variant, item: Variant) -> Dictionary:
	var prepared := prepare_catalog(raw)
	if not prepared.ok:
		return prepared
	return check_instance_prepared(prepared.catalog,item)

static func check_instance_prepared(snapshot: Variant, item: Variant) -> Dictionary:
	if not _ready(snapshot):
		return Catalog.fail("prepared_catalog_required")
	return _check_instance(snapshot._index,item)

static func _check_instance(catalog: Dictionary, item: Variant) -> Dictionary:
	if not item is Dictionary or not item.has_all(["run_seed","drop_id","base_id","run_id"]):
		return Catalog.fail("item_shape")
	var replay := _roll(catalog,item.run_seed,item.drop_id,item.base_id,item.run_id)
	if not replay.ok or not _matches(replay.item,item):
		return Catalog.fail("item_replay_mismatch")
	return replay

static func loadout(raw: Variant, equipped: Variant, limits: Variant) -> Dictionary:
	var prepared := prepare_catalog(raw)
	if not prepared.ok:
		return prepared
	return loadout_prepared(prepared.catalog,equipped,limits)

static func loadout_prepared(prepared: Variant, equipped: Variant, limits: Variant) -> Dictionary:
	if not _ready(prepared):
		return Catalog.fail("prepared_catalog_required")
	var catalog: Dictionary = prepared._index
	if not Catalog.exact(limits,["relic_capacity","soft_knee","ceiling"]):
		return Catalog.fail("limit_shape")
	if not Catalog.integer(limits.relic_capacity,0,200) or not Catalog.integer(limits.soft_knee,0,8000) or not Catalog.integer(limits.ceiling,0,8000) or limits.soft_knee > limits.ceiling:
		return Catalog.fail("limit_range")
	if not equipped is Dictionary or equipped.size() > 8:
		return Catalog.fail("equipped_shape")
	var used := {}
	var rules := {}
	var capacity := 0
	var raw_rating := 0
	var snapshot := {}
	var stats := {"vitality":0,"strike":0,"guard":0,"speed":0}
	# Explicit ordering keeps snapshots independent of map insertion order.
	for slot in equipped:
		if not (Catalog.MAIN_SLOTS.has(slot) or Catalog.RELIC_SLOTS.has(slot)):
			return Catalog.fail("unknown_slot")
	for slot in Catalog.MAIN_SLOTS + Catalog.RELIC_SLOTS:
		if not equipped.has(slot):
			continue
		var item: Variant = equipped[slot]
		var replay := _check_instance(catalog,item)
		if not replay.ok:
			return replay
		if used.has(item.instance_id):
			return Catalog.fail("duplicate_instance")
		var base: Dictionary = catalog.bases[item.base_id]
		if base.slot != ("relic" if Catalog.RELIC_SLOTS.has(slot) else slot):
			return Catalog.fail("wrong_slot")
		used[item.instance_id] = true
		capacity += int(base.capacity)
		raw_rating += int(base.budget)
		for stat in Catalog.STATS:
			stats[stat] += int(base.base_stats[stat])
		snapshot[slot] = replay.item
		for rule in item.rule_ids:
			rules[rule] = true
	# Both transformations can coexist, but occupy an extra tuning unit
	# together. Duplicating one rule or equipping a neutral relic is free.
	var surcharge := 1 if rules.has("counterpulse") and rules.has("trap_fan") else 0
	capacity += surcharge
	if capacity > int(limits.relic_capacity):
		return {"ok":false,"error":"capacity_exceeded","required_capacity":capacity,"activation_surcharge":surcharge}
	# Above the knee only half the marginal budget counts, up to ceiling.
	var knee := int(limits.soft_knee)
	@warning_ignore("integer_division")
	var rating := mini(int(limits.ceiling), mini(raw_rating,knee) + maxi(0,raw_rating-knee)/2)
	var active_rules := rules.keys()
	active_rules.sort()
	return {"ok":true,"equipped":snapshot,"base_stats":stats,"capacity_used":capacity,"activation_surcharge":surcharge,"raw_rating":raw_rating,"rating":rating,"rule_ids":active_rules}

# Only selected entries are resolved; an unselected stash entry can neither
# grant a rule nor affect the difficulty scalar. This is not a stash migration.
static func select_loadout(raw: Variant, owned_by_id: Variant, selection: Variant, limits: Variant) -> Dictionary:
	var prepared := prepare_catalog(raw)
	if not prepared.ok:
		return prepared
	return select_loadout_prepared(prepared.catalog,owned_by_id,selection,limits)

static func select_loadout_prepared(prepared: Variant, owned_by_id: Variant, selection: Variant, limits: Variant) -> Dictionary:
	if not _ready(prepared):
		return Catalog.fail("prepared_catalog_required")
	if not owned_by_id is Dictionary or not selection is Dictionary or selection.size() > 8:
		return Catalog.fail("selection_shape")
	var equipped := {}
	for slot in selection:
		var id: Variant = selection[slot]
		if not id is String or id.length() != 64 or not owned_by_id.has(id):
			return Catalog.fail("unowned_item")
		var item: Variant = owned_by_id[id]
		if not item is Dictionary or item.get("instance_id") != id:
			return Catalog.fail("ownership_mismatch")
		equipped[slot] = item
	return loadout_prepared(prepared,equipped,limits)
