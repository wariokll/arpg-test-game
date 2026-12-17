extends RefCounted
## Boss encounter data adapter; positions and stage policy are integer domain rules.
const Catalog := preload("res://core/content/catalog.gd")
const Adapter := preload("res://core/combat/quarry_elite.gd")
const MAX_HP := 30
const SHIFT_HP := 18
const LUNGE_HALF_LENGTH := 192
const LUNGE_HALF_WIDTH := 128
const LUNGE_STEP := 48
const FLANK := Vector2i(640, -512)
const LUNGE_SKILL := "quarry_impale"
const SCHEDULES := [
	[["sentinel", "quarry_reaver_lane"], ["quarry_boss_lunge", "sentinel"]],
	[["quarry_reaver_lane", "sentinel"], ["quarry_boss_lunge", "quarry_reaver_lane"]],
]

static func resolve_threat(request: Variant) -> int:
	if typeof(request) == TYPE_INT and (request == 0 or request == 1):
		return request
	return -1

static func patterns() -> Array:
	var catalog := Catalog.new()
	var by_id := {}
	for row in ["sentinel", "quarry_reaver_lane", "quarry_boss_lunge"]:
		var pattern := Adapter.attack(catalog, row)
		if pattern.is_empty():
			return []
		if row == "quarry_boss_lunge" and (pattern.skill != LUNGE_SKILL or pattern.shape != "strip" or pattern.active * LUNGE_STEP > LUNGE_HALF_LENGTH * 2):
			return []
		pattern.tags.make_read_only()
		pattern.make_read_only()
		by_id[row] = pattern
	var result: Array = []
	for schedule in SCHEDULES:
		var tiers := []
		for stage in schedule:
			var attacks := []
			for id in stage:
				attacks.append(by_id[id])
			attacks.make_read_only()
			tiers.append(attacks)
		tiers.make_read_only()
		result.append(tiers)
	result.make_read_only()
	return result
