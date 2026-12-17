extends SceneTree

const Items := preload("res://core/items/items.gd")
const Catalog := preload("res://core/items/item_catalog.gd")
var checks := 0
var failures := 0
var limits := {"relic_capacity":4,"soft_knee":10,"ceiling":12}

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		printerr("FAIL: ", label)
		failures += 1

func from(raw: Dictionary, seed_value: int, drop: String, base: String, run_id := "run01") -> Dictionary:
	return Items.roll(raw,seed_value,drop,base,run_id).get("item",{})

func invalid(catalog: Dictionary, label: String) -> void:
	check(not Catalog.compile(catalog).ok,label)

func _initialize() -> void:
	var path := ProjectSettings.globalize_path("res://../data/items/catalog_v1.json")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(Catalog.compile(raw).ok,"catalog compiles")
	var counter := from(raw,23,"cache03","echo_seal")
	var neutral := from(raw,23,"cache03","wayfarer_token")
	var trap := from(raw,23,"cache03","angle_lens")
	check(not counter.is_empty() and not trap.is_empty() and not neutral.is_empty(),"three profiles roll")
	if counter.is_empty() or neutral.is_empty() or trap.is_empty():
		quit(1)
		return
	check(counter.rule_ids == ["counterpulse"] and trap.rule_ids == ["trap_fan"] and neutral.rule_ids.is_empty(),"distinct behavioral contracts")
	var equal_budget := true
	for item in [counter,trap,neutral]:
		var kit := Items.loadout(raw, {"relic_1":item},limits)
		equal_budget = equal_budget and kit.ok and kit.raw_rating == 8 and kit.base_stats == {"vitality":3,"strike":2,"guard":2,"speed":1} and kit.rating == 8 and kit.capacity_used == 2 and item.explicit_rolls == neutral.explicit_rolls
	check(equal_budget,"matched budget/capacity/rolls; intrinsic rule not power")
	check(from(raw,23,"cache03","echo_seal") == counter, "idempotent retry")
	check(counter.instance_id == "4e7d099d31ca8bc1b1b2e67ce37afb2ffd958d79100a70346e5e783a3d06024d" and counter.seed == "f9da97bdcc0ec63068d6340b99a95de2dec4d43f78bae1907983ae3a4034feb5","v1 byte-level identity and seed vector")
	var other_run := from(raw,23,"cache03","echo_seal","run02")
	check(other_run.instance_id != counter.instance_id and other_run.explicit_rolls == counter.explicit_rolls and other_run.seed == counter.seed,"replayed world has new ownership scope")
	var another := from(raw,23,"cache04","echo_seal")
	check(another.instance_id != counter.instance_id and another.seed != counter.seed,"distinct drop stream")
	var reordered := raw.duplicate(true)
	reordered.bases.reverse()
	reordered.affixes.reverse()
	reordered.pools.reverse()
	reordered.axes.reverse()
	seed(73)
	for k in 64:
		randi()
		Items.pick_below("other-domain","enemy.placement",128)
		from(raw,k,"noise","trail_staff")
	check(from(reordered,23,"cache03","echo_seal") == counter,"catalog reorder, other events and random draws cannot perturb")
	var wrong_seed := from(raw,24,"cache03","echo_seal")
	check(counter.instance_id == wrong_seed.instance_id and counter.seed != wrong_seed.seed,"world hypothesis varies but drop identity fixed")
	var multi := {"relic_2":another,"relic_1":counter}
	var snapshot := Items.loadout(raw,multi,limits)
	check(snapshot.ok and snapshot.raw_rating == 16 and snapshot.rating == 12 and snapshot.rule_ids == ["counterpulse"],"actual equipped items only; ceiling enforced, rules not doubled")
	check(Items.loadout(raw,{"relic_1":counter,"relic_2":another},limits) == snapshot,"reordered equipment")
	var inventory := {}
	inventory[counter.instance_id] = counter
	inventory[another.instance_id] = another
	var selection := {"relic_2":another.instance_id,"relic_1":counter.instance_id}
	var selected := Items.select_loadout(raw,inventory,selection,limits)
	check(selected == snapshot,"owned selection agrees with direct loadout")
	var stocked := inventory.duplicate()
	for i in 12:
		var spare := from(raw,23,"spare_%d" % i,"trail_staff")
		stocked[spare.instance_id] = spare
	check(Items.select_loadout(raw,stocked,selection,limits) == snapshot,"larger collection never changes the run")
	inventory.erase(counter.instance_id)
	check(not Items.select_loadout(raw,inventory,selection,limits).ok,"selected item must be owned")
	inventory[counter.instance_id] = another
	check(not Items.select_loadout(raw,inventory,selection,limits).ok,"ownership index must match instance")
	var zero := Items.loadout(raw,{},limits)
	check(zero.ok and zero.rating == 0 and zero.capacity_used == 0,"zero kit valid")
	var staff := from(raw,13,"training","trail_staff")
	var soft := Items.loadout(raw,{"main_hand":staff,"relic_1":counter},{"relic_capacity":2,"soft_knee":8,"ceiling":60})
	check(soft.ok and soft.raw_rating == 13 and soft.rating == 10,"soft knee before cap")
	check(not Items.loadout(raw,{"relic_1":counter,"relic_2":counter},limits).ok,"same instance twice")
	check(not Items.loadout(raw,{"head":counter},limits).ok,"incompatible slot")
	check(not Items.loadout(raw,{"stash":staff},limits).ok,"collection is not equipment")
	check(not Items.loadout(raw,multi,{"relic_capacity":3,"soft_knee":5,"ceiling":10}).ok,"relic capacity")
	check(not Items.loadout(raw,{},{"relic_capacity":5,"soft_knee":12,"ceiling":11}).ok,"invalid limit order")
	check(Items.check_instance(raw,counter).get("item") == counter and not Items.check_instance(raw,{}).ok,"immutable item replay API")
	var forged := counter.duplicate(true)
	forged.rule_ids = ["trap_fan"]
	check(not Items.loadout(raw,{"relic_1":forged},limits).ok,"forged rule rejected by replay")
	forged = counter.duplicate(true)
	forged.explicit_rolls[0].value += 1
	check(not Items.loadout(raw,{"relic_1":forged},limits).ok,"forged roll rejected")
	check(Items.loadout(raw,{"relic_1":JSON.parse_string(JSON.stringify(counter))},limits).ok,"whole-number JSON round-trip")
	forged = counter.duplicate(true)
	forged.level = true
	check(not Items.loadout(raw,{"relic_1":forged},limits).ok,"JSON boolean is not one")
	var weighted_count := 0
	var weighted_histogram := {}
	var item_ids := {}
	var valid := true
	for i in 256:
		var item := from(raw,123,"drop_%d" % i,"echo_seal")
		var first: Dictionary = item.explicit_rolls[0]
		var second: Dictionary = item.explicit_rolls[1]
		weighted_count += int(first.affix_id == "steady")
		weighted_histogram[first.affix_id + ":" + second.affix_id] = true
		valid = valid and first.value >= 1 and first.value <= 3 and second.value >= 1 and second.value <= 2 and not item_ids.has(item.instance_id)
		item_ids[item.instance_id] = true
	check(valid,"256 distinct events; rolls stay inside author bounds")
	check(weighted_histogram.size() == 3 and not weighted_histogram.has("steady:braced"),"incompatibility honored in either direction")
	check(weighted_count == 197,"fixed-seed weighted path: steady more frequent than long reach")
	var reversed_exclusion := raw.duplicate(true)
	reversed_exclusion.affixes[0].excludes = []
	reversed_exclusion.affixes[3].excludes = ["steady"]
	var both_directions := true
	for i in 32:
		both_directions = both_directions and from(raw,555,"compare_%d" % i,"echo_seal") == from(reversed_exclusion,555,"compare_%d" % i,"echo_seal")
	check(both_directions,"declaring exclusion on either endpoint has identical effect")
	var corrupt := raw.duplicate(true)
	corrupt.bases.append(corrupt.bases[0])
	invalid(corrupt,"duplicate base")
	corrupt = raw.duplicate(true)
	corrupt.affixes[0].weight = true
	invalid(corrupt,"bool weight")
	corrupt = raw.duplicate(true)
	corrupt.affixes[0].weight = 0.1
	invalid(corrupt,"fractional weight")
	corrupt = raw.duplicate(true)
	corrupt.affixes[0].min = 9
	invalid(corrupt,"reversed range")
	corrupt = raw.duplicate(true)
	corrupt.affixes[0].excludes = ["gone"]
	invalid(corrupt,"dangling exclusion")
	corrupt = raw.duplicate(true)
	corrupt.affixes[0].excludes = ["tempered","braced"]
	invalid(corrupt,"impossible second draw rejected at compile")
	corrupt = raw.duplicate(true)
	corrupt.bases[0].rule_id = "unknown"
	invalid(corrupt,"unimplemented rule")
	corrupt = raw.duplicate(true)
	corrupt.affixes[1].axis = "missing"
	invalid(corrupt,"unknown axis")
	corrupt = raw.duplicate(true)
	corrupt.affixes[0].tags = ["unmapped"]
	invalid(corrupt,"unknown required tag")
	corrupt = raw.duplicate(true)
	corrupt.bases[0].base_stats.vitality = 6
	invalid(corrupt,"mislabeled base-stat budget")
	check(not Items.roll(raw,-1,"cache","echo_seal","run").ok and not Items.roll(raw,2,"","echo_seal","run").ok,"invalid run seed/drop id")
	print("ITEMS ", "PASS" if failures == 0 else "FAIL", " checks=",checks," fixed_256_steady=",weighted_count)
	quit(0 if failures == 0 else 1)
