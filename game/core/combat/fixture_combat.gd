extends RefCounted
## Pure single-duel fixture reducer. The caller owns the clock and all I/O.
## Snapshot fields/tick boundaries and integration scope: see README.md here.

const HZ := 60
const SCALE := 256
const LIMIT := 2048
const MAX_TICK := 3600
const PLAYER := 1
const ENEMY := 2
const MINE := 3
const LIGHT := 1
const DASH := 2
const GUARD := 4
const PLACE := 8
const FRAME_KEYS := ["tick", "actor_id", "move_x", "move_y", "aim_x", "aim_y", "action_bits"]
const TELEGRAPH := 18
const ACTIVE := 3
const RECOVERY := 26
const MELEE_REACH := 224
const STRIKE_RADIUS := 112
const MINE_RADIUS := 80
const MINE_ARM := 8
const MAX_EVENTS := 12
# No event subscriber can enqueue another trigger. There are exactly three
# hit candidates: primary, one armed mine, one enemy strike, in that order.
const MAX_HIT_CANDIDATES := 3

static func initial_state(archetype: String) -> Dictionary:
	if archetype not in ["counter", "trapper"]:
		return {}
	return {
		"schema": 1, "archetype": archetype, "tick": 0, "outcome": "running",
		"x": 0, "y": 0, "hp": 12, "enemy_x": 960, "enemy_y": 0, "enemy_hp": 12,
		"phase": "approach", "warn_tick": -1, "strike_x": 0, "strike_y": 0,
		"strike_spent": false, "prev_action": 0, "dash_ready": 1, "dash_until": 0,
		"dash_x": 0, "dash_y": 0, "guard_ready": 1, "guard_until": 0,
		"riposte_until": 0, "light_ready": 1, "mine_ready": 1, "mine_placed": -1,
		"mine_x": 0, "mine_y": 0,
	}

static func _bad(s: Dictionary, msg: String) -> Dictionary:
	return {"ok": false, "state": s, "events": [], "error": msg}

static func _inside(x: int, y: int, cx: int, cy: int, radius: int) -> bool:
	var dx := x - cx
	var dy := y - cy
	return dx * dx + dy * dy <= radius * radius

static func _vector(x: int, y: int, straight: int, diagonal: int) -> Vector2i:
	var speed := diagonal if x != 0 and y != 0 else straight
	return Vector2i(x * speed, y * speed)

static func _towards(s: Dictionary, x: int, y: int, speed: int, diagonal: int) -> void:
	var dx: int = x - s.enemy_x
	var dy: int = y - s.enemy_y
	var v := _vector(signi(dx), signi(dy), speed, diagonal)
	s.enemy_x += signi(dx) * mini(absi(dx), absi(v.x))
	s.enemy_y += signi(dy) * mini(absi(dy), absi(v.y))

static func _emit(out: Array, t: int, source: int, target: int, kind: String,
		skill_id: String, effect_id: String, amount: int, tags: Array) -> void:
	out.append({"tick": t, "seq": out.size(), "source": source, "target": target,
		"kind": kind, "skill_id": skill_id, "effect_id": effect_id, "amount": amount,
		"tags": tags})

static func _validate_frame(s: Dictionary, f: Variant) -> String:
	if typeof(f) != TYPE_DICTIONARY or f.size() != FRAME_KEYS.size():
		return "frame_shape"
	for k in FRAME_KEYS:
		if typeof(f.get(k)) != TYPE_INT:
			return "frame_field"
	if f.tick != s.tick + 1 or f.actor_id != PLAYER:
		return "frame_identity"
	for k in ["move_x", "move_y", "aim_x", "aim_y"]:
		if f[k] < -1 or f[k] > 1:
			return "frame_axis"
	if f.action_bits not in [0, LIGHT, DASH, GUARD, PLACE]:
		return "frame_action"
	if f.action_bits == GUARD and s.archetype != "counter" or f.action_bits == PLACE and s.archetype != "trapper":
		return "unavailable_action"
	if f.action_bits in [LIGHT, DASH, PLACE] and f.aim_x == 0 and f.aim_y == 0:
		return "missing_aim"
	return ""

# Shape guard for external callers. This is not a deserializer or a proof that
# a loaded save is an authentic reachable state. Persist input frames to resume.
static func _valid_snapshot(s: Dictionary) -> bool:
	if s.get("archetype") not in ["counter", "trapper"]:
		return false
	var expected := initial_state(s.archetype)
	if s.size() != expected.size():
		return false
	for k: String in expected:
		if typeof(s.get(k)) != typeof(expected[k]):
			return false
	for k in ["x", "y", "enemy_x", "enemy_y", "mine_x", "mine_y", "strike_x", "strike_y"]:
		if s[k] < -LIMIT or s[k] > LIMIT:
			return false
	for k in ["tick", "warn_tick", "dash_ready", "dash_until", "guard_ready", "guard_until",
			"riposte_until", "light_ready", "mine_ready", "mine_placed"]:
		if s[k] < -1 or s[k] > MAX_TICK + 256:
			return false
	return s.schema == 1 and s.tick >= 0 and s.tick <= MAX_TICK \
		and (s.tick != MAX_TICK or s.outcome != "running") \
		and s.hp >= 0 and s.hp <= 12 and s.enemy_hp >= 0 and s.enemy_hp <= 12 \
		and s.prev_action in [0, LIGHT, DASH, GUARD, PLACE] \
		and s.dash_x in [-92, -65, 0, 65, 92] and s.dash_y in [-92, -65, 0, 65, 92] \
		and s.phase in ["approach", "warning", "active", "recover"] \
		and s.outcome in ["running", "victory", "death", "draw"]

static func step(state: Dictionary, frame: Variant) -> Dictionary:
	if not _valid_snapshot(state):
		return _bad(state, "unknown_snapshot")
	if state.outcome != "running":
		return _bad(state, "finished")
	var issue := _validate_frame(state, frame)
	if issue != "":
		return _bad(state, issue)
	var s := state.duplicate(true)
	var events: Array = []
	var t: int = frame.tick
	s.tick = t
	var old_ex: int = s.enemy_x
	var old_ey: int = s.enemy_y
	_input(s, frame, events)
	_enemy_motion(s, events)
	_hits(s, frame, events, old_ex, old_ey)
	if s.hp == 0 or s.enemy_hp == 0 or t == MAX_TICK:
		s.outcome = "victory" if s.enemy_hp == 0 else ("death" if s.hp == 0 else "draw")
		_emit(events, t, 0, 0, "outcome", "", s.outcome, 0, [])
	if events.size() > MAX_EVENTS:
		return _bad(state, "event_budget")
	return {"ok": true, "state": s, "events": events, "error": ""}

static func _input(s: Dictionary, f: Dictionary, e: Array) -> void:
	var t: int = s.tick
	var a: int = f.action_bits
	var pressed: bool = a != s.prev_action
	s.prev_action = a
	var move := _vector(f.move_x, f.move_y, 24, 17)
	if pressed and a == DASH and t >= s.dash_ready:
		var v := _vector(f.aim_x, f.aim_y, 92, 65)
		s.dash_x = v.x
		s.dash_y = v.y
		s.dash_until = t + 3  # exclusive
		s.dash_ready = t + 25
		s.guard_until = 0
		_emit(e, t, PLAYER, PLAYER, "dash", "dash", "evade", 0, ["movement"])
	if t < s.dash_until:
		move = Vector2i(s.dash_x, s.dash_y)
	s.x = clampi(s.x + move.x, -LIMIT, LIMIT)
	s.y = clampi(s.y + move.y, -LIMIT, LIMIT)
	if not pressed or t < s.dash_until:
		return
	if a == GUARD and t >= s.guard_ready:
		s.guard_until = t + 3 # one precise window; holding never re-arms
		s.guard_ready = t + 16
		_emit(e, t, PLAYER, PLAYER, "guard", "guard", "ready", 0, ["defence"])
	if a == PLACE and t >= s.mine_ready and s.mine_placed < 0:
		var offset := _vector(f.aim_x, f.aim_y, 128, 91)
		s.mine_x = clampi(s.x + offset.x, -LIMIT, LIMIT)
		s.mine_y = clampi(s.y + offset.y, -LIMIT, LIMIT)
		s.mine_placed = t
		s.mine_ready = t + 24
		_emit(e, t, PLAYER, MINE, "place", "mine", "placed", 0, ["trap"])

static func _enemy_motion(s: Dictionary, e: Array) -> void:
	var t: int = s.tick
	if s.phase == "approach":
		_towards(s, s.x, s.y, 24, 17)
		if _inside(s.enemy_x, s.enemy_y, s.x, s.y, 160):
			s.phase = "warning"
			s.warn_tick = t
			s.strike_x = s.x
			s.strike_y = s.y
			s.strike_spent = false
			_emit(e, t, ENEMY, PLAYER, "warning", "sentinel_slam", "intent", 0, ["area"])
			e.back()["zone"] = hazard(s)
	elif s.phase == "warning" and t >= s.warn_tick + TELEGRAPH:
		s.phase = "active"
		_emit(e, t, ENEMY, PLAYER, "active", "sentinel_slam", "open", 0, ["area"])
	elif s.phase == "active" and t >= s.warn_tick + TELEGRAPH + ACTIVE:
		s.phase = "recover"
	if s.phase == "recover":
		_towards(s, 960, 0, 32, 23)
		if t >= s.warn_tick + TELEGRAPH + ACTIVE + RECOVERY:
			s.phase = "approach"

## A value copy of the exact simulation-space disk; no prediction or scene access.
static func hazard(s: Dictionary) -> Dictionary:
	if s.phase not in ["warning", "active"]:
		return {}
	return {"shape": "disk", "x": s.strike_x, "y": s.strike_y, "radius": STRIKE_RADIUS,
		"from_tick": s.warn_tick + TELEGRAPH, "until_tick": s.warn_tick + TELEGRAPH + ACTIVE}

static func _enemy_damage(s: Dictionary, e: Array, source: int, skill: String, n: int, tags: Array) -> void:
	var dealt := mini(n, s.enemy_hp)
	s.enemy_hp -= dealt
	_emit(e, s.tick, source, ENEMY, "damage", skill, "hp_loss", dealt, tags)

static func _hits(s: Dictionary, f: Dictionary, e: Array, old_ex: int, old_ey: int) -> void:
	var t: int = s.tick
	if f.action_bits == LIGHT and t >= s.light_ready and t >= s.dash_until:
		s.light_ready = t + 16
		var forward: int = (s.enemy_x - s.x) * f.aim_x + (s.enemy_y - s.y) * f.aim_y
		if _inside(s.x, s.y, s.enemy_x, s.enemy_y, MELEE_REACH) and forward >= 0:
			if t < s.riposte_until:
				s.riposte_until = 0
				_enemy_damage(s, e, PLAYER, "riposte", 6, ["counter", "melee"])
			else:
				_enemy_damage(s, e, PLAYER, "light", 1, ["melee"])
		else:
			_emit(e, t, PLAYER, ENEMY, "miss", "light", "miss", 0, ["melee"])
	if s.mine_placed != -1 and t == s.mine_placed + MINE_ARM:
		_emit(e, t, MINE, MINE, "armed", "mine", "armed", 0, ["trap"])
	if s.mine_placed != -1 and t >= s.mine_placed + 130:
		s.mine_placed = -1
		_emit(e, t, MINE, MINE, "expire", "mine", "expire", 0, ["trap"])
	if s.enemy_hp > 0 and s.mine_placed != -1 and t > s.mine_placed + MINE_ARM:
		var entered := not _inside(old_ex, old_ey, s.mine_x, s.mine_y, MINE_RADIUS) and _inside(s.enemy_x, s.enemy_y, s.mine_x, s.mine_y, MINE_RADIUS)
		if entered:
			s.mine_placed = -1
			_enemy_damage(s, e, MINE, "mine", 6, ["trap", "prearmed"])
	if s.enemy_hp > 0 and s.phase == "active" and not s.strike_spent and _inside(s.x, s.y, s.strike_x, s.strike_y, STRIKE_RADIUS):
		s.strike_spent = true
		if t < s.dash_until:
			_emit(e, t, PLAYER, ENEMY, "evade", "dash", "evaded", 0, ["defence"])
		elif t < s.guard_until:
			s.guard_until = 0
			s.riposte_until = t + 9
			# Give a real follow-up opportunity even if a prior light is recovering.
			s.light_ready = t + 1
			_emit(e, t, PLAYER, ENEMY, "parry", "guard", "counter_window", 0, ["counter"])
		else:
			var dealt := mini(6, s.hp)
			s.hp -= dealt
			_emit(e, t, ENEMY, PLAYER, "damage", "sentinel_slam", "hp_loss", dealt, ["area"])

static func replay(archetype: String, frames: Array) -> Dictionary:
	var s := initial_state(archetype)
	var trace: Array = []
	if s.is_empty() or frames.size() > MAX_TICK:
		return {"ok": false, "state": s, "trace": trace, "error": "invalid_replay"}
	for f: Variant in frames:
		var result := step(s, f)
		if not result.ok:
			return {"ok": false, "state": s, "trace": trace, "error": result.error}
		s = result.state
		trace.append({"state": s, "events": result.events})
	return {"ok": true, "state": s, "trace": trace, "error": ""}
