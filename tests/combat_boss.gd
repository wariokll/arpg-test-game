extends SceneTree
const C := preload("res://core/combat/fixture_combat.gd")
const B := preload("res://core/combat/quarry_boss.gd")
const Catalog := preload("res://core/content/catalog.gd")

var checks := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", description)

func policy(s: Dictionary, behavior: String) -> Dictionary:
	var f := {"tick":s.tick+1,"actor_id":C.PLAYER,"move_x":0,"move_y":0,
		"aim_x":signi(s.enemy_x-s.x),"aim_y":signi(s.enemy_y-s.y),"action_bits":0}
	if f.aim_x == 0 and f.aim_y == 0:
		f.aim_x = 1
	var zone := C.hazard(s)
	match behavior:
		"counter":
			if s.phase == "warning" and f.tick == zone.from_tick:
				f.action_bits = C.GUARD
			elif f.tick < s.riposte_until and s.phase != "active":
				# Aim at the actual position after a committed lunge, not at its old marker.
				f.action_bits = C.LIGHT
		"mine":
			var span := maxi(absi(s.enemy_x-s.x), absi(s.enemy_y-s.y))
			if s.phase == "approach" and s.mine_placed < 0 and span > 340 and f.tick >= s.mine_ready:
				f.action_bits = C.PLACE
			if s.phase in ["recover", "relocate"]:
				f.move_x = -signi(s.x)
				f.move_y = -signi(s.y)
			elif not zone.is_empty() and C.contains(zone, s.x, s.y):
				if zone.shape == "strip" and zone.half_x < zone.half_y:
					f.move_x = -1
				else:
					f.move_y = 1
		"old_walk_light":
			# The independent control that beat the training fixture.
			f.action_bits = C.LIGHT
			f.move_x = signi(s.enemy_x - s.x) if absi(s.enemy_x - s.x) > 160 else 0
			if s.phase in ["warning","active"]:
				f.move_x = 0
				f.move_y = 1 if s.y < s.strike_y + 129 else 0
			else:
				f.move_y = -signi(s.y)
	return f

func simulate(origin: String, behavior: String, threat: int) -> Dictionary:
	var s := C.initial_state(origin, "quarry_boss", threat)
	var inputs := []
	var trace := []
	var announced := {}
	var warned := [[], []]
	var last_zone := {}
	var overlaps := 0
	var shifts := 0
	var lunge_movement := 0
	var dealt := {}
	var relocated := false
	var reaches := 0
	var lunge_record := Catalog.new().record("enemies","quarry_boss_lunge")
	var problems := []
	var phase_at_start := -1
	while s.outcome == "running" and s.tick < 1500:
		var f := policy(s, behavior)
		var prior := s
		var copy := prior.duplicate()
		var r := C.step(prior, f)
		if not r.ok or prior != copy:
			problems.append("failed step or mutation")
			break
		s = r.state
		inputs.append(f)
		trace.append({"state":s,"events":r.events})
		if s.phase == "relocate":
			relocated = true
			if not C.hazard(s).is_empty():
				problems.append("unannounced danger during relocation")
		if prior.phase == "relocate" and s.phase == "approach" and Vector2i(s.enemy_x,s.enemy_y) != B.FLANK:
			problems.append("approach has wrong point of origin")
		if prior.phase == "warning" and (prior.enemy_x != s.enemy_x or prior.enemy_y != s.enemy_y) and s.phase == "warning":
			problems.append("movement during windup")
		if not last_zone.is_empty() and s.phase in ["warning","active"] and prior.phase in ["warning","active"] and C.hazard(s) != last_zone:
			problems.append("altered geometry after commitment")
		if s.phase == "active" and last_zone.get("behavior") == "lunge":
			var dx: int = s.enemy_x - prior.enemy_x
			var dy: int = s.enemy_y - prior.enemy_y
			if not C.contains(last_zone,s.enemy_x,s.enemy_y) or dx*last_zone.heading_x + dy*last_zone.heading_y < 0 or dx*last_zone.heading_y != dy*last_zone.heading_x:
				problems.append("lunge left defined corridor or changed heading")
			if dx != 0 or dy != 0:
				lunge_movement += 1
		for i in r.events.size():
			var e: Dictionary = r.events[i]
			if e.seq != i or e.tick != s.tick or i >= C.MAX_EVENTS:
				problems.append("unstable event order or budget")
			if e.kind == "warning":
				announced = e
				last_zone = e.zone
				warned[s.boss_phase].append(e.skill_id)
				phase_at_start = s.boss_phase
				overlaps = 0
				if e.skill_id == B.LUNGE_SKILL:
					if last_zone.from_tick-e.tick != lunge_record.telegraph_ticks or last_zone.until_tick-last_zone.from_tick != lunge_record.active_ticks:
						problems.append("lunge not using declared warning/active timing")
					var corner := Vector2i(last_zone.x+last_zone.half_x, last_zone.y-last_zone.half_y)
					if not C.contains(last_zone,corner.x,corner.y) or C.contains(last_zone,corner.x+1,corner.y):
						problems.append("misaligned lunge bounds")
			if e.kind == "active" and (last_zone != C.hazard(s) or e.tick != last_zone.from_tick or phase_at_start != s.boss_phase):
				problems.append("active without identical preceding warning")
			if e.kind == "phase_shift":
				shifts += 1
				if prior.phase != "recover" or s.phase != "relocate" or e.destination != {"x":B.FLANK.x,"y":B.FLANK.y}:
					problems.append("phase shift interrupted an existing attack or wrong location")
			if e.kind == "reposition":
				reaches += 1
				if prior.phase != "relocate" or s.phase != "approach" or e.position != {"x":B.FLANK.x,"y":B.FLANK.y}:
					problems.append("reposition event does not reflect physical arrival")
			if e.kind == "damage":
				dealt[e.skill_id] = dealt.get(e.skill_id, 0) + e.amount
				if e.source == C.ENEMY:
					overlaps += 1
					if overlaps > 1 or not C.contains(announced.zone,s.x,s.y) or e.tick < announced.zone.from_tick or e.tick >= announced.zone.until_tick:
						problems.append("hostile damage outside commitment or applied twice")
				if e.source == C.MINE and (not "prearmed" in e.tags or e.tick - prior.mine_placed <= C.MINE_ARM):
					problems.append("mine not prearmed")
	var label := origin + "/" + behavior + "/" + str(threat)
	check(problems.is_empty(), label + " geometry & order " + str(problems).left(200))
	var rep := C.replay(origin, inputs, "quarry_boss", threat)
	check(rep.ok and rep.state == s and rep.trace == trace, label + " exact command replay")
	print("BOSS TRACE ", label, " ", s.outcome, "@", s.tick, " player=", s.hp, " boss=", s.enemy_hp, " dealt=", dealt, " attacks=", warned, " shifted=", shifts, " lunge_moves=", lunge_movement)
	return {"s":s, "warned":warned, "damage":dealt, "shifts":shifts, "moved":lunge_movement, "relocated":relocated, "reaches":reaches}

func _initialize() -> void:
	check(C.initial_state("counter","quarry_boss",-1).is_empty() and C.initial_state("counter","quarry_boss",1.0).is_empty() and C.initial_state("counter","quarry_elite",1).is_empty(), "strict opt-in threat id")
	for level in [0,1]:
		for origin: String in ["counter","trapper"]:
			var strat := "counter" if origin == "counter" else "mine"
			var r := simulate(origin,strat,level)
			var id := "riposte" if origin == "counter" else "mine"
			check(r.s.outcome == "victory" and r.s.hp > 0 and r.damage.get(id) == B.MAX_HP, origin + ": no equipment win only by profile")
			check(r.shifts == 1 and r.relocated and r.reaches == 1 and r.warned[0].size() >= 2 and r.warned[1].size() >= 2 and r.warned[1][0] == B.LUNGE_SKILL and r.moved > 1,
				origin + ": both phases, flank relocation and committed lunge observed")
			if r.warned[0].size() >= 2 and r.warned[1].size() >= 2:
				check(r.warned[0][0] == ("quarry_crosscut" if level == 1 else "sentinel_slam") and
					r.warned[1][1] == ("quarry_crosscut" if level == 1 else "sentinel_slam"), "threat changes declared sequence, not hidden timings")
			var ablation := simulate(origin,"old_walk_light",level)
			check(ablation.s.outcome != "victory" and ablation.damage.get("light",0) > 0, "fixed light-only control loses, ordinary hits still work")
	if failures == 0:
		print("BOSS PASS checks=",checks)
	quit(0 if failures == 0 else 1)
