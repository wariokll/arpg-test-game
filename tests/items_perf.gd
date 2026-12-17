extends SceneTree

const Items := preload("res://core/items/items.gd")
const Catalog := preload("res://core/items/item_catalog.gd")
const LargeCatalog := preload("items_large_fixture.gd")
const LIMITS := {"relic_capacity":4,"soft_knee":8,"ceiling":30}
var invalid := 0

func _median_us(samples: int, operation: Callable) -> int:
	var observations: Array[int] = []
	for i in samples:
		var start := Time.get_ticks_usec()
		var result: Dictionary = operation.call()
		observations.append(Time.get_ticks_usec() - start)
		if not result.ok:
			invalid += 1
	observations.sort()
	return observations[samples >> 1]

func _initialize() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../data/items/catalog_v1.json")))
	var large := LargeCatalog.populate(raw)
	var equipped: Dictionary = {"relic_1":Items.roll(large,21,"bench","base_127","one").item}
	print("compile_median_us=",_median_us(3,func(): return Catalog.compile(large)))
	print("raw_roll_median_us=",_median_us(3,func(): return Items.roll(large,21,"bench","base_127","one")))
	print("raw_loadout_median_us=",_median_us(3,func(): return Items.loadout(large,equipped,LIMITS)))
	var prepared: Variant = Items.prepare_catalog(large).catalog
	print("prepared_roll_median_us=",_median_us(129,func(): return Items.roll_prepared(prepared,21,"bench","base_127","one")))
	print("prepared_loadout_median_us=",_median_us(129,func(): return Items.loadout_prepared(prepared,equipped,LIMITS)))
	print("invalid=",invalid)
	quit(0 if invalid == 0 else 1)
