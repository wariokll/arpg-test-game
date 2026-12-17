extends SceneTree

const ResourceV1 := preload("res://core/items/item_resource.gd")
const Catalog := preload("res://core/items/item_catalog.gd")
const Items := preload("res://core/items/items.gd")

func _initialize() -> void:
	var raw := ResourceV1.copy_v1()
	var compiled := Catalog.compile(raw)
	if not compiled.ok:
		push_error("pack items: schema validation failed")
		quit(1)
		return
	var echo := Items.roll(raw, 23, "cache03", "echo_seal", "run01")
	var trap := Items.roll(raw, 23, "cache03", "angle_lens", "run01")
	if not echo.ok or not trap.ok or echo.item.rule_ids != ["counterpulse"] or trap.item.rule_ids != ["trap_fan"]:
		push_error("pack items: wrong fixture behavior")
		quit(1)
		return
	raw.bases.clear()
	if not Catalog.compile(ResourceV1.copy_v1()).ok:
		push_error("pack items: bundled data mutated by its caller")
		quit(1)
		return
	print("PACK ITEMS PASS")
	quit(0)
