extends RefCounted
## Narrow adapter: v1 catalogue records, not a generic effect interpreter.
const Catalog := preload("res://core/content/catalog.gd")
const CYCLE := ["sentinel", "quarry_reaver_lane"]
const MAX_HP := 18
const DISK_RADIUS := 112
const STRIP_LONG := 840
const STRIP_SHORT := 110

static func attack(catalog: RefCounted, enemy: String) -> Dictionary:
	var pattern: Dictionary = catalog.record("enemies", enemy)
	if pattern.is_empty() or pattern.get("shape") not in ["disk", "strip"]:
		return {}
	var skill: Dictionary = catalog.record("skills", pattern.get("skill_id", ""))
	if skill.get("activation") != "telegraph" or skill.get("shape") != pattern.shape:
		return {}
	var effects: Array = skill.get("effect_ids", [])
	if effects.size() != 1:
		return {}
	var e: Dictionary = catalog.record("effects", effects[0])
	if e.get("operation") != "damage" or e.get("trigger") != "none" or not e.get("effect_ids", []).is_empty():
		return {}
	for field in ["telegraph_ticks", "active_ticks", "recovery_ticks"]:
		if typeof(pattern.get(field)) != TYPE_INT or pattern[field] < 1 or pattern[field] > 120:
			return {}
	if pattern.telegraph_ticks < 12 or typeof(e.get("amount")) != TYPE_INT or e.amount < 1 or e.amount > 12:
		return {}
	if skill.get("cooldown_ticks") != pattern.telegraph_ticks + pattern.active_ticks + pattern.recovery_ticks:
		return {}
	return {
		"shape": pattern.shape, "warning": pattern.telegraph_ticks, "active": pattern.active_ticks,
		"recovery": pattern.recovery_ticks, "skill": skill.id, "damage": e.amount, "tags": skill.tags,
	}

static func patterns() -> Array:
	var catalog := Catalog.new()
	var result: Array = []
	for id in CYCLE:
		var row := attack(catalog, id)
		if row.is_empty():
			return []
		row.tags.make_read_only()
		row.make_read_only()
		result.append(row)
	result.make_read_only()
	return result
