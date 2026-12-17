extends SceneTree

const Catalog = preload("res://core/content/catalog.gd")
var failures: Array[String] = []

func expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _initialize() -> void:
	var book := Catalog.new()
	var a := book.ids("skills")
	var ordered := a.duplicate()
	ordered.sort()
	expect(a == ordered, "IDs sorted")
	expect(book.ids("not_a_group").is_empty(), "bad group")
	expect(book.record("skills", "not_a_skill").is_empty(), "unknown skill")
	var guard := book.record("skills", "guard")
	var stance := book.record("effects", guard.effect_ids[0])
	var follow_up := book.record("skills", "riposte")
	expect(stance.trigger == "on_guard" and stance.effect_ids == follow_up.consume_status_ids, "counter requires successful guard")
	var mine := book.record("effects", book.record("skills","mine").effect_ids[0])
	expect(mine.trigger == "on_enter" and mine.arm_ticks > 0 and mine.duration_ticks > mine.arm_ticks, "armed trap entry")
	var enemy := book.record("enemies","loom_keeper")
	expect(book.record("skills", enemy.skill_id).shape == "strip", "second hazard shape")
	expect(typeof(mine.arm_ticks) == TYPE_INT and typeof(guard.cooldown_ticks) == TYPE_INT, "integer contract")
	guard.effect_ids.clear()
	a.clear()
	expect(not book.record("skills","guard").effect_ids.is_empty() and not book.ids("skills").is_empty(), "defensive copies")
	for msg: String in failures:
		printerr("CONTENT FAIL: ", msg)
	if failures.is_empty():
		print("CONTENT GODOT PASS")
	quit(0 if failures.is_empty() else 1)
