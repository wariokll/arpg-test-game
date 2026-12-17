extends RefCounted

# A small versioned slice; exact keys reject stale schemas rather than ignoring them.
const MAIN_SLOTS := ["main_hand", "off_hand", "head", "body", "hands", "feet"]
const RELIC_SLOTS := ["relic_1", "relic_2"]
const RULES := ["counterpulse", "trap_fan"]
const STATS := ["vitality", "strike", "guard", "speed"]
const MAX_ENTRIES := 128

static func exact(value: Variant, keys: Array) -> bool:
	if not value is Dictionary or value.size() != keys.size():
		return false
	for key in keys:
		if not value.has(key):
			return false
	return true

static func integer(value: Variant, lo: int, hi: int) -> bool:
	# JSON.parse_string emits floats even for whole numbers.
	if not (value is int or value is float):
		return false
	return value >= lo and value <= hi and floor(value) == value

static func token(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 96:
		return false
	for i in value.length():
		var c: int = value.unicode_at(i)
		if not ((c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95 or c == 45):
			return false
	return true

static func token_list(value: Variant, allow_empty := false) -> bool:
	if not value is Array or value.size() > MAX_ENTRIES or (value.is_empty() and not allow_empty):
		return false
	var seen := {}
	for entry in value:
		if not token(entry) or seen.has(entry):
			return false
		seen[entry] = true
	return true

static func subset(xs: Array, ys: Array) -> bool:
	for x in xs:
		if not ys.has(x):
			return false
	return true

# Internal typed handle. Its payload is sealed recursively at compile time.
# This is not a security boundary for arbitrary code executing in the game.
class Prepared extends RefCounted:
	var _index: Dictionary = {}

	func ready() -> bool:
		return not _index.is_empty() and _index.is_read_only()

static func prepare(raw: Variant) -> Dictionary:
	var index := compile(raw)
	if not index.ok:
		return index
	var snapshot := Prepared.new()
	snapshot._index = index
	return {"ok":true,"catalog":snapshot}

static func _freeze(value: Variant) -> void:
	if value is Dictionary:
		for key in value:
			_freeze(value[key])
		value.make_read_only()
	elif value is Array:
		for child in value:
			_freeze(child)
		value.make_read_only()

static func _pool_for(base: Dictionary, affixes: Dictionary, ids: Array) -> Array:
	var result: Array = []
	for id in ids:
		if subset(affixes[id].tags,base.tags):
			result.append(id)
	return result

static func valid_rule(rule: Variant, rules: Array) -> bool:
	return rule is String and (rule == "" or rules.has(rule))

static func fail(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}

static func compile(raw: Variant) -> Dictionary:
	if not exact(raw, ["schema","tags","axes","pools","rules","bases","affixes"]) or not integer(raw.schema, 1, 1):
		return fail("catalog_schema")
	for key in ["tags","axes","pools","rules"]:
		if not token_list(raw[key], key == "rules"):
			return fail("catalog_" + key)
	if not subset(raw.rules, RULES):
		return fail("unsupported_rule")
	for key in ["bases","affixes"]:
		if not raw[key] is Array or raw[key].size() < 1 or raw[key].size() > MAX_ENTRIES:
			return fail("catalog_" + key)
	var bases := {}
	var affixes := {}
	var by_pool := {}
	var conflicts := {}
	var pockets := {}
	for a in raw.affixes:
		if not exact(a, ["id","pool","tags","axis","weight","min","max","excludes","rule_id"]):
			return fail("affix_shape")
		if not token(a.id) or affixes.has(a.id) or not raw.axes.has(a.axis) or not raw.pools.has(a.pool):
			return fail("affix_identity")
		if not token_list(a.tags) or not subset(a.tags, raw.tags) or not token_list(a.excludes, true):
			return fail("affix_tags_or_exclusions")
		if not integer(a.weight,1,10000) or not integer(a.min,1,1000) or not integer(a.max,1,1000) or a.min > a.max:
			return fail("affix_weight_or_range")
		if not valid_rule(a.rule_id,raw.rules):
			return fail("affix_rule")
		affixes[a.id] = a.duplicate(true)
		if not by_pool.has(a.pool):
			by_pool[a.pool] = []
		by_pool[a.pool].append(a.id)
		conflicts[a.id] = {}
	for ids in by_pool.values():
		ids.sort()
	for a in raw.affixes:
		for other in a.excludes:
			if other == a.id or not affixes.has(other):
				return fail("invalid_exclusion")
			conflicts[a.id][other] = true
			conflicts[other][a.id] = true
	for b in raw.bases:
		if not exact(b,["id","slot","tags","budget","base_stats","capacity","rarity","level","pools","rule_id"]):
			return fail("base_shape")
		if not token(b.id) or bases.has(b.id) or not (MAIN_SLOTS.has(b.slot) or b.slot == "relic"):
			return fail("base_identity")
		if not token_list(b.tags) or not subset(b.tags,raw.tags) or not token_list(b.pools) or b.pools.size() != 2 or not subset(b.pools,raw.pools):
			return fail("base_tags_or_pools")
		if not integer(b.budget,1,1000) or not integer(b.level,1,100) or not ["standard","signature"].has(b.rarity) or not valid_rule(b.rule_id,raw.rules):
			return fail("base_profile")
		if not exact(b.base_stats, STATS):
			return fail("base_stats_shape")
		var total := 0
		for stat in STATS:
			if not integer(b.base_stats[stat],0,1000):
				return fail("base_stats_value")
			total += int(b.base_stats[stat])
		if total != int(b.budget):
			return fail("base_stats_budget")
		var relic: bool = b.slot == "relic"
		if not integer(b.capacity,1 if relic else 0,100 if relic else 0):
			return fail("base_capacity")
		var first := _pool_for(b,affixes,by_pool.get(b.pools[0],[]))
		var second := _pool_for(b,affixes,by_pool.get(b.pools[1],[]))
		if first.is_empty() or second.is_empty():
			return fail("unfillable_pool")
		for first_id in first:
			var blocked: Dictionary = conflicts[first_id]
			if blocked.size() < second.size():
				continue
			var has_successor := false
			for second_id in second:
				if not blocked.has(second_id):
					has_successor = true
					break
			if not has_successor:
				return fail("unfillable_pool")
		bases[b.id] = b.duplicate(true)
		pockets[b.id] = [first,second]
	# At most 128 bases × 128 eligible affix references, not the
	# Cartesian product of ordered pools per base.
	var index := {"ok":true,"bases":bases,"affixes":affixes,"pockets":pockets,"conflicts":conflicts}
	_freeze(index)
	return index
