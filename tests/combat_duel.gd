extends SceneTree
const C := preload("res://core/combat/fixture_combat.gd")

var checks := 0
var failures := 0

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func frame(t: int, a: int = 0, mx: int = 0, my: int = 0, ax: int = 1, ay: int = 0) -> Dictionary:
	return {"tick": t, "actor_id": C.PLAYER, "move_x": mx, "move_y": my,
		"aim_x": ax, "aim_y": ay, "action_bits": a}

func scenario(archetype: String, tactic: String) -> Dictionary:
	var s := C.initial_state(archetype)
	var frames: Array = []
	var trace: Array = []
	var totals := {"light": 0, "riposte": 0, "mine": 0, "sentinel_slam": 0}
	var warnings: Array = []
	var last_warn := -1
	var events_ok := true
	while s.outcome == "running" and s.tick < 310:
		var t: int = s.tick + 1
		var a := 0
		if tactic == "counter":
			if s.phase == "warning" and t == s.warn_tick + C.TELEGRAPH:
				a = C.GUARD
			elif t < s.riposte_until:
				a = C.LIGHT
		elif tactic == "trap":
			if s.phase == "approach" and s.mine_placed < 0 and s.enemy_x > 500 and t >= s.mine_ready:
				a = C.PLACE
		elif tactic == "hold_guard":
			a = C.GUARD
		var f := frame(t, a)
		var prev := s.duplicate(true)
		var result := C.step(s, f)
		if not result.ok:
			expect(false, "valid strategy rejected: " + result.error)
			break
		events_ok = events_ok and s == prev and result.events.size() <= C.MAX_EVENTS
		s = result.state
		frames.append(f)
		trace.append({"state": s, "events": result.events})
		for i in result.events.size():
			var ev: Dictionary = result.events[i]
			events_ok = events_ok and ev.tick == t and ev.seq == i
			for key in ["skill_id", "effect_id", "source", "target", "tags", "amount", "kind"]:
				events_ok = events_ok and ev.has(key)
			if ev.kind == "warning":
				last_warn = t
				warnings.append(ev.zone)
			if ev.kind == "active":
				events_ok = events_ok and t == last_warn + C.TELEGRAPH and warnings.back() == C.hazard(s)
			if ev.kind == "damage":
				totals[ev.skill_id] += ev.amount
				if ev.skill_id == "mine":
					events_ok = events_ok and ev.source == C.MINE and "prearmed" in ev.tags and t - prev.mine_placed >= C.MINE_ARM
				if ev.skill_id == "sentinel_slam":
					events_ok = events_ok and t >= last_warn + C.TELEGRAPH and t < last_warn + C.TELEGRAPH + C.ACTIVE
	expect(events_ok, tactic + ": stable event order, shape, geometry, bounded work, immutability")
	return {"trace": trace, "state": s, "frames": frames, "damage": totals}

func bad(s: Dictionary, f: Variant, label: String) -> void:
	var original := s.duplicate(true)
	var r := C.step(s, f)
	expect(not r.ok and not r.error.is_empty() and r.events.is_empty() and r.state == original and s == original, label)

func _initialize() -> void:
	var s := C.initial_state("counter")
	expect(C.initial_state("unknown").is_empty(), "unknown origin")
	for f in [null, [], {}, frame(0), frame(2), frame(1, 16), frame(1, C.LIGHT | C.DASH),
			frame(1, C.PLACE), frame(1, C.DASH, 0, 0, 0, 0), frame(1, 0, 2)]:
		bad(s, f, "invalid frame " + str(f))
	var extra := frame(1)
	extra["not_in_schema"] = 1
	bad(s, extra, "extra frame field")
	for value in [true, 1.0, "1", 2]:
		var f := frame(1)
		f.actor_id = value
		bad(s, f, "invalid actor id")
	bad({"schema": 1, "tick": 0, "outcome": "running"}, frame(1), "short snapshot")
	var malformed := s.duplicate(true)
	malformed.x = 9000000000000000000
	bad(malformed, frame(1), "invalid coordinate")
	var r := C.step(s, frame(1, 0, 1, 1))
	expect(r.ok and r.state.x == 17 and r.state.y == 17, "quantized diagonal")
	expect(s.x == 0 and s.y == 0, "caller snapshot intact")
	r = C.step(s, frame(1, C.DASH, 0, 0, -1, 0))
	for t in range(2, 31):
		r = C.step(r.state, frame(t, C.DASH, 0, 0, 1, 0))
	expect(r.state.x == -276 and r.state.y == 0, "dash direction latched; holding does not re-arm")
	var counter := scenario("counter", "counter")
	expect(counter.state.outcome == "victory" and counter.damage.riposte == 12 and counter.state.hp == 12, "timed parry followed by riposte wins")
	var trap := scenario("trapper", "trap")
	expect(trap.state.outcome == "victory" and trap.damage.mine == 12 and trap.damage.light == 0, "prospective placement wins correctly attributed")
	for game: Dictionary in [counter, trap]:
		var rep := C.replay(game.state.archetype, game.frames)
		expect(rep.ok and rep.trace == game.trace and rep.state == game.state, "all replay snapshots and ordered events identical")
		bad(game.state, frame(game.state.tick + 1), "terminal rejects extra command")
		var halfway: int = game.frames.size() >> 1
		var resumed: Dictionary = game.trace[halfway - 1].state
		for i in range(halfway, game.frames.size()):
			resumed = C.step(resumed, game.frames[i]).state
		expect(resumed == game.state, "resume from an intermediate simulation snapshot")
	var passive := scenario("counter", "hold_guard")
	expect(passive.state.outcome == "death" and passive.damage.sentinel_slam == 12 and passive.damage.riposte == 0, "holding guard from spawn loses without counter")
	var lock := _until_warning()
	var zone := C.hazard(lock)
	for i in C.TELEGRAPH + C.ACTIVE:
		lock = C.step(lock, frame(lock.tick + 1, 0, -1, 0)).state
		if i < C.TELEGRAPH + C.ACTIVE - 1:
			expect(C.hazard(lock) == zone, "locked disk does not track movement")
	expect(lock.hp == 12, "walking out of locked disk avoids damage")
	lock = _until_warning()
	var first_active: int = lock.warn_tick + C.TELEGRAPH
	while lock.tick < first_active - 1:
		lock = C.step(lock, frame(lock.tick + 1)).state
	r = C.step(lock, frame(first_active, C.DASH))
	expect(r.state.hp == 12 and r.events.any(func(e): return e.kind == "evade"), "dash immunity valid inside disk")
	var early := C.step(lock, frame(first_active, C.LIGHT, 0, 0, -1, 0))
	expect(early.state.enemy_hp == 12 and early.state.hp == 6, "facing away misses; active strike hurts")
	var late := C.initial_state("trapper")
	while late.phase != "warning":
		late = C.step(late, frame(late.tick + 1)).state
	late = C.step(late, frame(late.tick + 1, C.PLACE)).state
	for i in C.MINE_ARM + 2:
		late = C.step(late, frame(late.tick + 1)).state
	expect(late.enemy_hp == 12 and late.mine_placed > 0, "planting on top of a stationary enemy is not an entry trigger")
	var partial := C.replay("trapper", [frame(1), frame(1)])
	expect(not partial.ok and partial.trace.size() == 1 and partial.state.tick == 1, "bad replay stops at last accepted frame")
	var wrong: Array = []
	wrong.resize(C.MAX_TICK + 1)
	expect(not C.replay("counter", wrong).ok, "replay memory bound")
	var hold := C.initial_state("counter")
	var parries := 0
	for tick in range(1, C.MAX_TICK + 1):
		var action := 0
		if hold.phase == "warning" and tick == hold.warn_tick + C.TELEGRAPH:
			action = C.GUARD
		var draw_tick := C.step(hold, frame(tick, action))
		if not draw_tick.ok:
			expect(false, "valid draw run rejected")
			break
		hold = draw_tick.state
		for e in draw_tick.events:
			if e.kind == "parry":
				parries += 1
	expect(hold.outcome == "draw" and hold.tick == C.MAX_TICK and parries > 10, "guard without counter cannot win; hard time limit is a draw, not death")
	var ordered := frame(1, C.LIGHT, 1)
	var differently_ordered := {}
	var ks := ordered.keys()
	ks.reverse()
	for k in ks:
		differently_ordered[k] = ordered[k]
	expect(C.step(s, ordered) == C.step(s, differently_ordered), "input dictionary insertion order does not change processing")
	if failures == 0:
		print("COMBAT PASS checks=%d counter_tick=%d trap_tick=%d defeat_tick=%d" % [checks, counter.state.tick, trap.state.tick, passive.state.tick])
	quit(0 if failures == 0 else 1)

func _until_warning() -> Dictionary:
	var s := C.initial_state("counter")
	for t in range(1, 100):
		s = C.step(s, frame(t)).state
		if s.phase == "warning":
			break
	return s
