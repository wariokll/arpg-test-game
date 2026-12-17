extends SceneTree
const C := preload("res://core/combat/fixture_combat.gd")
const Elite := preload("res://core/combat/quarry_elite.gd")
const Catalog := preload("res://core/content/catalog.gd")

var checks := 0
var failures := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)

func frame(s: Dictionary, tactic: String) -> Dictionary:
	var t: int = s.tick + 1
	var mx := 0
	var my := 0
	var ax := signi(s.enemy_x - s.x)
	var ay := signi(s.enemy_y - s.y)
	if ax == 0 and ay == 0:
		ax = 1
	var action := 0
	var zone := C.hazard(s)
	match tactic:
		"old_walk_light":
			# Independent critic's fixture ablation verbatim, including fixed +Y dodge.
			action = C.LIGHT
			mx = signi(s.enemy_x - s.x) if absi(s.enemy_x - s.x) > 160 else 0
			if s.phase in ["warning", "active"]:
				mx = 0
				my = 1 if s.y < s.strike_y + 129 else 0
			elif s.phase in ["recover", "approach"]:
				my = -signi(s.y)
		"counter":
			if s.phase == "warning" and t == zone.from_tick:
				action = C.GUARD
			elif t < s.riposte_until:
				action = C.LIGHT
		"mine":
			if s.phase == "approach" and s.mine_placed < 0 and s.enemy_x > 500 and t >= s.mine_ready:
				action = C.PLACE
				ax = 1
				ay = 0
			if s.phase == "recover":
				mx = -signi(s.x)
				my = -signi(s.y)
			elif not zone.is_empty() and C.contains(zone, s.x, s.y):
				if zone.shape == "strip" and zone.half_x < zone.half_y:
					mx = -1
				else:
					my = 1
	return {"tick": t, "actor_id": C.PLAYER, "move_x": mx, "move_y": my, "aim_x": ax,
		"aim_y": ay, "action_bits": action}

func run(origin: String, tactic: String, context: String) -> Dictionary:
	var s := C.initial_state(origin, context)
	var frames := []
	var trace := []
	var total := {}
	var warns := {}
	var issues := []
	var warning := {}
	var phase_ticks := 0
	var struck := false
	var checked_zones := false
	while s.outcome == "running":
		var f := frame(s, tactic)
		var prev := s.duplicate(true)
		var r := C.step(s, f)
		if not r.ok:
			issues.append("reducer rejected frame")
			break
		if prev != s:
			issues.append("mutation")
		s = r.state
		if prev.phase == "warning" and C.hazard(prev) != C.hazard(s):
			issues.append("warning re-aimed after publication")
		if prev.phase == "active" and s.phase == "recover" and s.tick != warning.zone.until_tick:
			issues.append("wrong recovery transition")
		frames.append(f)
		trace.append({"state": s, "events": r.events})
		if s.phase == "warning":
			phase_ticks += 1
		if s.phase == "active":
			if warning.is_empty() or C.hazard(s) != warning.zone or s.tick >= warning.zone.until_tick:
				issues.append("active geometry/timing drift")
		var i := 0
		for e: Dictionary in r.events:
			if e.tick != s.tick or e.seq != i or i >= C.MAX_EVENTS:
				issues.append("event bound/order")
			i += 1
			if e.kind == "warning":
				warns[e.skill_id] = warns.get(e.skill_id, 0) + 1
				warning = e
				struck = false
			if e.kind == "active":
				if warning.skill_id != e.skill_id or warning.zone != C.hazard(s) or warning.zone.from_tick != s.tick or s.tick - warning.tick != phase_ticks:
					issues.append("shape changed/timing mismatch")
				phase_ticks = 0
				checked_zones = true
			if e.kind == "damage":
				total[e.skill_id] = total.get(e.skill_id, 0) + e.amount
				if e.source == C.ENEMY:
					if struck or s.tick < warning.zone.from_tick or s.tick >= warning.zone.until_tick or not C.contains(warning.zone, s.x, s.y):
						issues.append("hostile hit outside active zone or repeated hit")
					struck = true
				if e.skill_id == "mine" and (e.source != C.MINE or not "prearmed" in e.tags or s.tick - prev.mine_placed <= C.MINE_ARM):
					issues.append("mine not prearmed")
	check(issues.is_empty() and checked_zones, origin + "/" + tactic + ": verified trigger and timeline " + str(issues))
	var replay := C.replay(origin, frames, context)
	check(replay.ok and replay.state == s and replay.trace == trace, origin + "/" + tactic + ": snapshots/events replay exactly")
	return {"state": s, "damage": total, "warnings": warns}

func _initialize() -> void:
	var catalog := Catalog.new()
	var patterns := Elite.patterns()
	check(patterns.size() == 2 and Elite.attack(catalog, "loom_keeper").is_empty(),
		"fail closed on control-only skill; no invented damage")
	for i in patterns.size():
		var p: Dictionary = patterns[i]
		var e: Dictionary = catalog.record("enemies", Elite.CYCLE[i])
		check(p.skill == e.skill_id and p.warning == e.telegraph_ticks and p.active == e.active_ticks and p.recovery == e.recovery_ticks,
			"integer timings consumed from verified catalogue")
	var box := {"shape": "strip", "x": -20, "y": 50, "half_x": 110, "half_y": 840}
	check(C.contains(box, -20, 179) and C.contains(box, 90, -790) and not C.contains(box, 91, -790)
		and not C.contains(box, -20, 891), "strip edges, long-axis avoidance differs from disk")
	var disk := {"shape": "disk", "x": -20, "y": 50, "radius": 112}
	check(not C.contains(disk, -20, 179) and C.contains(disk, 92, 50) and not C.contains(disk, 93, 50),
		"disk uses squared Euclidean distance with inclusive edge")
	check(C.initial_state("counter", "unknown").is_empty(), "unknown encounter rejected")
	var malformed := C.initial_state("counter", "quarry_elite")
	malformed.pattern = 829
	var rejected := C.step(malformed, frame(malformed, "counter"))
	check(not rejected.ok and rejected.error == "unknown_snapshot" and rejected.events.is_empty(),
		"invalid pattern index fails closed before dispatch")
	for origin in ["counter", "trapper"]:
		var old := run(origin, "old_walk_light", "fixture")
		check(old.state.outcome == "victory" and old.state.tick == 209 and old.state.hp == 12, "reproduce critic's original light-only control")
		var naive := run(origin, "old_walk_light", "quarry_elite")
		var improved := run(origin, "counter" if origin == "counter" else "mine", "quarry_elite")
		check(improved.state.outcome == "victory" and improved.state.hp == 12, "profile-aware win")
		var skill := "riposte" if origin == "counter" else "mine"
		check(improved.damage.get(skill, 0) == Elite.MAX_HP and improved.warnings.has("quarry_crosscut") and improved.warnings.has("sentinel_slam"),
			"profile produces all necessary damage and sees both attacks")
		check(naive.damage.get("light", 0) > 0, "elite can take ordinary damage")
		check(naive.damage.get("quarry_crosscut", 0) >= 6 and (naive.state.outcome != "victory" or naive.state.hp <= 6),
			"against both origins the unmodified walk+light ablation is meaningfully inferior")
		print("ELITE TRACE ", origin, " profile=", improved.state.outcome, "@", improved.state.tick,
			" hp=", improved.state.hp, " damage=", improved.damage, " naive=", naive.state.outcome, "@",
			naive.state.tick, " hp=", naive.state.hp, " damage=", naive.damage)
	if failures == 0:
		print("ELITE PASS checks=", checks)
	quit(0 if failures == 0 else 1)
