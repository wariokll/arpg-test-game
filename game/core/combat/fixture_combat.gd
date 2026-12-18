extends RefCounted
## Pure single-duel fixture reducer. The caller owns the clock and all I/O.
## Snapshot fields/tick boundaries and integration scope: see README.md here.

const Elite := preload("res://core/combat/quarry_elite.gd")
static var _elite_patterns := Elite.patterns()
const Boss := preload("res://core/combat/quarry_boss.gd")
const Signatures := preload("res://core/combat/signature_rules.gd")
static var _boss_patterns := Boss.patterns()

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

const FIXTURE_PATTERN := {
	"shape": "disk", "warning": TELEGRAPH, "active": ACTIVE, "recovery": RECOVERY,
	"skill": "sentinel_slam", "damage": 6, "tags": ["area"],
}

static func initial_state(archetype: String, encounter: String = "fixture", threat: Variant = 0, equipped_rule_ids: Variant = []) -> Dictionary:
	if archetype not in ["counter", "trapper"] or encounter not in ["fixture", "quarry_elite", "quarry_boss"]:
		return {}
	var tier := Boss.resolve_threat(threat)
	if tier < 0 or (tier != 0 and encounter != "quarry_boss"):
		return {}
	if encounter == "quarry_elite" and _elite_patterns.size() != Elite.CYCLE.size():
		return {}
	if encounter == "quarry_boss" and _boss_patterns.size() != Boss.SCHEDULES.size():
		return {}
	var normalized := Signatures.normalize(archetype,equipped_rule_ids)
	if not normalized.ok:
		return {}
	var result := _base_state(archetype)
	if normalized.active != "":
		result.active_signature = normalized.active
	if normalized.active == Signatures.TRAP:
		result.mine_aim_x = 1
		result.mine_aim_y = 0
	if encounter != "fixture":
		result.encounter = encounter
		result.pattern = 0
		result.lane_along_y = true
		result.enemy_hp = Elite.MAX_HP
	if encounter == "quarry_boss":
		result.enemy_hp = Boss.MAX_HP
		result.boss_phase = 0
		result.threat = tier
		result.lunge_x = 0
		result.lunge_y = 0
	return result

static func _base_state(archetype: String) -> Dictionary:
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

static func _towards(s: Dictionary, x: int, y: int, speed: int, diagonal: int, permit:Callable=Callable(), route:Callable=Callable()) -> void:
	var dx: int = x - s.enemy_x
	var dy: int = y - s.enemy_y
	var v := _vector(signi(dx), signi(dy), speed, diagonal)
	var start:=Vector2i(s.enemy_x,s.enemy_y)
	var end:=start+Vector2i(signi(dx)*mini(absi(dx),absi(v.x)),signi(dy)*mini(absi(dy),absi(v.y)))
	if route.is_valid(): end=route.call(start,end,Vector2i(x,y),speed,diagonal)
	if permit.is_valid() and not permit.call(start,end): return
	s.enemy_x=end.x
	s.enemy_y=end.y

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
	var expected := _base_state(s.archetype)
	var advanced := s.has("encounter")
	var boss: bool = s.get("encounter") == "quarry_boss"
	if advanced:
		if s.encounter not in ["quarry_elite", "quarry_boss"] or typeof(s.get("pattern")) != TYPE_INT \
			or s.pattern < 0 or typeof(s.get("lane_along_y")) != TYPE_BOOL:
			return false
		if boss:
			var level := Boss.resolve_threat(s.get("threat"))
			if level < 0 or level >= _boss_patterns.size() or typeof(s.get("boss_phase")) != TYPE_INT \
				or s.boss_phase not in [0, 1] or s.pattern >= _boss_patterns[level][s.boss_phase].size():
				return false
			for k in ["lunge_x", "lunge_y"]:
				if typeof(s.get(k)) != TYPE_INT or s[k] not in [-1, 0, 1]:
					return false
			if absi(s.lunge_x) + absi(s.lunge_y) > 1:
				return false
		elif s.pattern >= _elite_patterns.size():
			return false
	var signature_fields := 0
	if s.has("active_signature"):
		var expected_rule := Signatures.COUNTER if s.archetype == "counter" else Signatures.TRAP
		if typeof(s.active_signature) != TYPE_STRING or s.active_signature != expected_rule:
			return false
		signature_fields = 1
		if expected_rule == Signatures.TRAP:
			for k in ["mine_aim_x", "mine_aim_y"]:
				if typeof(s.get(k)) != TYPE_INT or s[k] not in [-1,0,1]:
					return false
			if s.mine_aim_x == 0 and s.mine_aim_y == 0:
				return false
			signature_fields = 3
	if s.size() != expected.size() + (7 if boss else (3 if advanced else 0)) + signature_fields:
		return false
	for k: String in expected:
		if typeof(s.get(k)) != typeof(expected[k]):
			return false
	for k in ["x", "y", "enemy_x", "enemy_y", "mine_x", "mine_y", "strike_x", "strike_y"]:
		var bounds := LIMIT + Boss.LUNGE_HALF_LENGTH if boss and k in ["strike_x", "strike_y"] else LIMIT
		if s[k] < -bounds or s[k] > bounds:
			return false
	for k in ["tick", "warn_tick", "dash_ready", "dash_until", "guard_ready", "guard_until",
			"riposte_until", "light_ready", "mine_ready", "mine_placed"]:
		if s[k] < -1 or s[k] > MAX_TICK + 256:
			return false
	return s.schema == 1 and s.tick >= 0 and s.tick <= MAX_TICK \
		and (s.tick != MAX_TICK or s.outcome != "running") \
		and s.hp >= 0 and s.hp <= 12 and s.enemy_hp >= 0 and s.enemy_hp <= (Boss.MAX_HP if boss else (Elite.MAX_HP if advanced else 12)) \
		and s.prev_action in [0, LIGHT, DASH, GUARD, PLACE] \
		and s.dash_x in [-92, -65, 0, 65, 92] and s.dash_y in [-92, -65, 0, 65, 92] \
		and (s.phase in ["approach", "warning", "active", "recover"] or (boss and s.boss_phase == 1 and s.phase == "relocate")) \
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

static func _input(s: Dictionary, f: Dictionary, e: Array, defer_mine:=false) -> bool:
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
		return false
	if a == GUARD and t >= s.guard_ready:
		s.guard_until = t + 3 # one precise window; holding never re-arms
		s.guard_ready = t + 16
		_emit(e, t, PLAYER, PLAYER, "guard", "guard", "ready", 0, ["defence"])
	if a == PLACE and t >= s.mine_ready and s.mine_placed < 0:
		if defer_mine: return true
		_place_mine(s,f,e)
	return false

static func _place_mine(s:Dictionary,f:Dictionary,e:Array,permit:Callable=Callable())->void:
	var t:int=s.tick
	var offset := _vector(f.aim_x, f.aim_y, 128, 91)
	var target:=Vector2i(clampi(s.x+offset.x,-LIMIT,LIMIT),clampi(s.y+offset.y,-LIMIT,LIMIT))
	if permit.is_valid() and not permit.call(Vector2i(s.x,s.y),target):
		_emit(e,t,PLAYER,PLAYER,"mine_blocked","mine","room_boundary",0,["trap","room"])
		return
	s.mine_x=target.x
	s.mine_y=target.y
	s.mine_placed = t
	s.mine_ready = t + 24
	if s.get("active_signature") == Signatures.TRAP:
		s.mine_aim_x = f.aim_x
		s.mine_aim_y = f.aim_y
		_emit(e, t, PLAYER, MINE, "place", "mine", "placed", 0, ["trap", Signatures.TRAP])
		e.back()["mine_zone"] = mine_geometry(s)
	else:
		_emit(e, t, PLAYER, MINE, "place", "mine", "placed", 0, ["trap"])

static func _pattern(s: Dictionary) -> Dictionary:
	match s.get("encounter"):
		"quarry_boss": return _boss_patterns[s.threat][s.boss_phase][s.pattern]
		"quarry_elite": return _elite_patterns[s.pattern]
	return FIXTURE_PATTERN

static func _enemy_motion(s: Dictionary, e: Array, permit:Callable=Callable(), approach_route:Callable=Callable()) -> void:
	var t: int = s.tick
	var p := _pattern(s)
	var boss: bool = s.get("encounter") == "quarry_boss"
	var home := Boss.FLANK if boss and s.boss_phase == 1 else Vector2i(960, 0)
	if s.phase == "relocate":
		_towards(s, home.x, home.y, 48, 34, permit)
		if s.enemy_x == home.x and s.enemy_y == home.y:
			s.phase = "approach"
			_emit(e, t, ENEMY, 0, "reposition", "", "quarry_flank_reached", 0, ["movement"])
			e.back()["position"] = {"x": s.enemy_x, "y": s.enemy_y}
		return
	if s.phase == "approach":
		_towards(s, s.x, s.y, 24, 17, permit, approach_route)
		if _inside(s.enemy_x, s.enemy_y, s.x, s.y, 160):
			s.phase = "warning"
			s.warn_tick = t
			s.strike_x = s.x
			s.strike_y = s.y
			s.strike_spent = false
			if p.skill == Boss.LUNGE_SKILL:
				var dx: int = s.x - s.enemy_x
				var dy: int = s.y - s.enemy_y
				s.lane_along_y = absi(dy) > absi(dx)
				s.lunge_x = 0 if s.lane_along_y else (-1 if dx == 0 else signi(dx))
				s.lunge_y = signi(dy) if s.lane_along_y else 0
				s.strike_x = s.enemy_x + s.lunge_x * Boss.LUNGE_HALF_LENGTH
				s.strike_y = s.enemy_y + s.lunge_y * Boss.LUNGE_HALF_LENGTH
			elif p.shape == "strip":
				# Commit the perpendicular to the dominant approach axis once.
				s.lane_along_y = absi(s.enemy_x - s.x) >= absi(s.enemy_y - s.y)
			_emit(e, t, ENEMY, PLAYER, "warning", p.skill, "intent", 0, p.tags.duplicate())
			e.back()["zone"] = hazard(s)
	elif s.phase == "warning" and t >= s.warn_tick + p.warning:
		s.phase = "active"
		_emit(e, t, ENEMY, PLAYER, "active", p.skill, "open", 0, p.tags.duplicate())
	elif s.phase == "active" and t >= s.warn_tick + p.warning + p.active:
		s.phase = "recover"
	if s.phase == "active" and p.skill == Boss.LUNGE_SKILL:
		# Movement begins only in the warned active corridor; neither the corridor
		# nor the heading chases the player after commitment.
		s.enemy_x = clampi(s.enemy_x + s.lunge_x * Boss.LUNGE_STEP, -LIMIT, LIMIT)
		s.enemy_y = clampi(s.enemy_y + s.lunge_y * Boss.LUNGE_STEP, -LIMIT, LIMIT)
	if s.phase == "recover":
		_towards(s, home.x, home.y, 32, 23, permit)
		if t >= s.warn_tick + p.warning + p.active + p.recovery:
			s.phase = "approach"
			if boss:
				var n: int = _boss_patterns[s.threat][s.boss_phase].size()
				if s.boss_phase == 0 and s.pattern == n - 1 and s.enemy_hp <= Boss.SHIFT_HP:
					s.boss_phase = 1
					s.pattern = 0
					s.phase = "relocate"
					_emit(e, t, ENEMY, 0, "phase_shift", "", "quarry_frenzy", 1, ["phase"])
					e.back()["destination"] = {"x": Boss.FLANK.x, "y": Boss.FLANK.y}
				else:
					s.pattern = (s.pattern + 1) % n
			elif s.has("encounter"):
				s.pattern = (s.pattern + 1) % _elite_patterns.size()

## A detached value copy of exact simulation geometry; interval [from, until).
static func hazard(s: Dictionary) -> Dictionary:
	if s.get("phase") not in ["warning", "active"]:
		return {}
	var p := _pattern(s)
	var z := {"shape": p.shape, "x": s.strike_x, "y": s.strike_y,
		"from_tick": s.warn_tick + p.warning, "until_tick": s.warn_tick + p.warning + p.active}
	if p.shape == "disk":
		z.radius = STRIKE_RADIUS
	elif p.skill == Boss.LUNGE_SKILL:
		z.half_x = Boss.LUNGE_HALF_WIDTH if s.lane_along_y else Boss.LUNGE_HALF_LENGTH
		z.half_y = Boss.LUNGE_HALF_LENGTH if s.lane_along_y else Boss.LUNGE_HALF_WIDTH
		z.heading_x = s.lunge_x
		z.heading_y = s.lunge_y
		z.behavior = "lunge"
	else:
		z.half_x = Elite.STRIP_SHORT if s.lane_along_y else Elite.STRIP_LONG
		z.half_y = Elite.STRIP_LONG if s.lane_along_y else Elite.STRIP_SHORT
	return z

## Arena point containment for an authoritative zone from hazard()/warning.
static func contains(zone: Dictionary, x: int, y: int) -> bool:
	match zone.get("shape"):
		"disk":
			return _inside(x, y, zone.x, zone.y, zone.radius)
		"strip":
			return absi(x - zone.x) <= zone.half_x and absi(y - zone.y) <= zone.half_y
	return false

static func _enemy_damage(s: Dictionary, e: Array, source: int, skill: String, n: int, tags: Array) -> void:
	var dealt := mini(n, s.enemy_hp)
	s.enemy_hp -= dealt
	_emit(e, s.tick, source, ENEMY, "damage", skill, "hp_loss", dealt, tags)

static func _mine_arm(s: Dictionary) -> int:
	return Signatures.FAN_ARM_TICKS if s.get("active_signature") == Signatures.TRAP else MINE_ARM

## Exact data for a presentation adapter; no extra events in neutral replays.
static func mine_geometry(s: Dictionary) -> Dictionary:
	if s.mine_placed < 0:
		return {}
	var fan: bool = s.get("active_signature") == Signatures.TRAP
	var geometry := {"shape": "fan" if fan else "disk", "x": s.mine_x, "y": s.mine_y,
		"radius": Signatures.FAN_RANGE if fan else MINE_RADIUS,
		"armed_tick": s.mine_placed + _mine_arm(s), "expires_tick": s.mine_placed + 130}
	if fan:
		geometry.heading_x = s.mine_aim_x
		geometry.heading_y = s.mine_aim_y
	return geometry

static func _mine_contains(s: Dictionary, x: int, y: int) -> bool:
	if s.get("active_signature") == Signatures.TRAP:
		return Signatures.fan_contains(x-s.mine_x, y-s.mine_y, s.mine_aim_x, s.mine_aim_y)
	return _inside(x, y, s.mine_x, s.mine_y, MINE_RADIUS)

static func _hits(s: Dictionary, f: Dictionary, e: Array, old_ex: int, old_ey: int, sight:Callable=Callable(), mine_sight:Callable=Callable()) -> void:
	var t: int = s.tick
	if f.action_bits == LIGHT and t >= s.light_ready and t >= s.dash_until:
		s.light_ready = t + 16
		var dx: int = s.enemy_x - s.x
		var dy: int = s.enemy_y - s.y
		var followup: bool = t < s.riposte_until
		var pulse: bool = followup and s.get("active_signature") == Signatures.COUNTER
		var forward: int = dx * f.aim_x + dy * f.aim_y
		var hit: bool = (forward >= 0 and _inside(s.x, s.y, s.enemy_x, s.enemy_y, MELEE_REACH)) if not pulse else Signatures.pulse_contains(dx, dy, f.aim_x, f.aim_y)
		if hit and (not sight.is_valid() or sight.call(Vector2i(s.x,s.y),Vector2i(s.enemy_x,s.enemy_y))):
			if followup:
				s.riposte_until = 0
				_enemy_damage(s, e, PLAYER, "riposte", 6, ["counter", "melee", Signatures.COUNTER] if pulse else ["counter", "melee"])
			else:
				_enemy_damage(s, e, PLAYER, "light", 1, ["melee"])
		elif pulse:
			_emit(e, t, PLAYER, ENEMY, "miss", "riposte", "miss", 0, ["counter", Signatures.COUNTER])
		else:
			_emit(e, t, PLAYER, ENEMY, "miss", "light", "miss", 0, ["melee"])
	if s.mine_placed != -1 and t == s.mine_placed + _mine_arm(s):
		var fan: bool = s.get("active_signature") == Signatures.TRAP
		_emit(e, t, MINE, MINE, "armed", "mine", "armed", 0, ["trap", Signatures.TRAP] if fan else ["trap"])
		if fan:
			e.back()["mine_zone"] = mine_geometry(s)
	if s.mine_placed != -1 and t >= s.mine_placed + 130:
		s.mine_placed = -1
		_emit(e, t, MINE, MINE, "expire", "mine", "expire", 0, ["trap"])
	if s.enemy_hp > 0 and s.mine_placed != -1 and t > s.mine_placed + _mine_arm(s):
		var before := _mine_contains(s, old_ex, old_ey)
		var after := _mine_contains(s, s.enemy_x, s.enemy_y)
		if mine_sight.is_valid():
			var center:=Vector2i(s.mine_x,s.mine_y)
			before=before and mine_sight.call(center,Vector2i(old_ex,old_ey))
			after=after and mine_sight.call(center,Vector2i(s.enemy_x,s.enemy_y))
		var entered := not before and after
		if entered:
			var fan: bool = s.get("active_signature") == Signatures.TRAP
			var mine_zone := mine_geometry(s) if fan else {}
			s.mine_placed = -1
			_enemy_damage(s, e, MINE, "mine", 6, ["trap", "prearmed", Signatures.TRAP] if fan else ["trap", "prearmed"])
			if fan:
				e.back()["mine_zone"] = mine_zone
	if s.enemy_hp > 0 and s.phase == "active" and not s.strike_spent and contains(hazard(s), s.x, s.y):
		var p := _pattern(s)
		s.strike_spent = true
		if sight.is_valid() and not sight.call(Vector2i(s.enemy_x,s.enemy_y),Vector2i(s.x,s.y)):
			_emit(e,t,ENEMY,PLAYER,"cover_stops_contact",p.skill,"room_pillar",0,["cover"])
		elif t < s.dash_until:
			_emit(e, t, PLAYER, ENEMY, "evade", "dash", "evaded", 0, ["defence"])
		elif t < s.guard_until:
			s.guard_until = 0
			s.riposte_until = t + 9
			# Give a real follow-up opportunity even if a prior light is recovering.
			s.light_ready = t + 1
			_emit(e, t, PLAYER, ENEMY, "parry", "guard", "counter_window", 0, ["counter"])
		else:
			var dealt := mini(p.damage, s.hp)
			s.hp -= dealt
			_emit(e, t, ENEMY, PLAYER, "damage", p.skill, "hp_loss", dealt, p.tags.duplicate())

static func replay(archetype: String, frames: Array, encounter: String = "fixture", threat: Variant = 0, equipped_rule_ids: Variant = []) -> Dictionary:
	var s := initial_state(archetype, encounter, threat, equipped_rule_ids)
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
