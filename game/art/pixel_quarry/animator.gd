extends RefCounted
## Presentation-only animation driven by accepted combat states and confirmed events.
const C := preload("res://core/combat/fixture_combat.gd")
const POSES := ["idle_b","walk_a","walk_b","walk_c","windup","attack","recover","hit","dash","death_a","death_b"]
const STRIDE_WORLD := 120.0
const HURT_TICKS := 6
const ATTACK_TICKS := 4
const RECOVER_TICKS := 8
const IMPACT_TICKS := 9
const FALL_SECONDS := 0.12
const TERMINAL_SECONDS := 0.25

var impacts: Array = []
var last_travel: Array[Vector2] = []
var motion := {}
var hit_at := {}
var swing_at := -200
var place_at := -200
var settled := 0.0

func reset() -> void:
	impacts.clear()
	last_travel.clear()
	motion.clear()
	hit_at.clear()
	swing_at = -200
	place_at = -200
	settled = 0.0

func _step_motion(id: int, from: Vector2, to: Vector2) -> void:
	var traveled := to.distance_to(from)
	var entry: Dictionary = motion.get(id,{"distance":0.0})
	var distance: float = fposmod(entry.distance+traveled, STRIDE_WORLD*3.0)
	motion[id] = {"distance":distance,"moving":traveled > 0.0,"speed":traveled*C.HZ}

func observe(before: Dictionary, after: Dictionary, events: Array) -> void:
	if before.is_empty() or after.is_empty() or after.tick < before.tick 			or after.archetype != before.archetype or after.get("encounter") != before.get("encounter"):
		reset()
		return
	if after.tick == before.tick:
		return # Re-layout/resize/duplicate snapshots never replay confirmed impact.
	var tick: int = after.tick
	var prev_p := Vector2(before.x,before.y)
	var cur_p := Vector2(after.x,after.y)
	var cur_e := Vector2(after.enemy_x,after.enemy_y)
	_step_motion(C.PLAYER,prev_p,cur_p)
	_step_motion(C.ENEMY,Vector2(before.enemy_x,before.enemy_y),cur_e)
	if tick < after.dash_until and prev_p != cur_p:
		last_travel.append(prev_p)
		while last_travel.size() > 3:
			last_travel.pop_front()
	else:
		last_travel.clear()
	impacts = impacts.filter(func(item: Dictionary) -> bool: return tick-item.tick < IMPACT_TICKS)
	var touched := {}
	for event: Dictionary in events:
		if event.get("tick",-1) != tick:
			continue
		var id: int = event.get("target",0)
		var kind: String = event.get("kind","")
		if event.get("source")==C.PLAYER:
			if event.get("skill_id") in ["light","riposte"] and kind in ["miss","damage"]:
				swing_at = tick # No fabricated lead-in to the instantaneous reducer attack.
			elif kind=="place":
				place_at = tick
		if kind!="damage" or event.get("amount",0)<=0 or id not in [C.PLAYER,C.ENEMY] or touched.has(id):
			continue
		# The event must correspond to a decrease in the real snapshot, never to a block/miss.
		var hp_key := "hp" if id==C.PLAYER else "enemy_hp"
		if after[hp_key]>=before[hp_key]:
			continue
		touched[id]=true
		hit_at[id] = tick
		impacts.append({"tick":tick, "at":cur_p if id==C.PLAYER else cur_e,
			"key":"hurt" if id==C.PLAYER else "hit"})

func tick_terminal(delta: float) -> bool:
	var prior := settled
	settled = minf(TERMINAL_SECONDS,settled+maxf(0.0,delta))
	# At most one new corpse frame, even if tick_terminal is called repeatedly.
	return prior < FALL_SECONDS and settled >= FALL_SECONDS

func frame(s: Dictionary, enemy: bool) -> String:
	var tick: int = s.tick
	var id := C.ENEMY if enemy else C.PLAYER
	if (s.enemy_hp <= 0 if enemy else s.hp <= 0):
		return "death_a" if settled < FALL_SECONDS else "death_b"
	if enemy:
		# Preserve the timing/shape distinction even if a counter hits during warning.
		match s.phase:
			"warning": return "windup"
			"active": return "attack"
			"recover": return "hit" if tick-int(hit_at.get(id,-1000))<HURT_TICKS else "recover"
		if tick-int(hit_at.get(id,-1000))<HURT_TICKS:
			return "hit"
	else:
		if tick < s.dash_until:
			return "dash"
		if tick-int(hit_at.get(id,-1000))<HURT_TICKS:
			return "hit"
		if tick < s.guard_until or tick-place_at < 2:
			return "windup"
		if tick-swing_at < ATTACK_TICKS:
			return "attack"
		if tick-swing_at < RECOVER_TICKS or tick-place_at < 5:
			return "recover"
	var entry: Dictionary = motion.get(id,{})
	if entry.get("moving",false):
		return ["walk_a","walk_b","walk_c"][mini(2,floori(entry.distance/STRIDE_WORLD))]
	return "idle_a" if tick%36<18 else "idle_b"
