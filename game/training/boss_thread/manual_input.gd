extends RefCounted
## Reuse the existing physical movement/aim adapter; only the action wire is V2.
const Movement := preload("res://ui/duel/duel_input.gd")
const V := preload("res://core/skills/skill_frames_v2.gd")
const THREAD := V.LAST_OPTIONAL
const MINE := V.FIRST_OPTIONAL + 1
const KEY_SLOTS := {KEY_Q:THREAD, KEY_E:MINE, KEY_SPACE:V.SHARED_DASH, KEY_F:V.SHARED_LIGHT}
const PAD_SLOTS := {JOY_BUTTON_RIGHT_SHOULDER:THREAD, JOY_BUTTON_Y:MINE, JOY_BUTTON_B:V.SHARED_DASH, JOY_BUTTON_A:V.SHARED_LIGHT}
var motion := Movement.new()
var _held := {}
var _queued: Array[int] = []
var _blocked := {}

func suspend() -> void:
	# Held before pause is NOT a new press afterward. Gate each involved
	# physical binding until release, without retaining movement or intent.
	for binding in _held: _blocked[binding]=true
	_held.clear()
	_queued.clear()
	motion=Movement.new()

func accept_event(ev: InputEvent, live := true) -> void:
	if live: motion.accept_event(ev)
	if ev is InputEventKey and not ev.echo:
		var key: int = ev.physical_keycode if ev.physical_keycode else ev.keycode
		if KEY_SLOTS.has(key):
			_update("k"+str(key),KEY_SLOTS[key],ev.pressed,live)
	elif ev is InputEventJoypadButton and PAD_SLOTS.has(ev.button_index):
		_update("j"+str(ev.device)+":"+str(ev.button_index),PAD_SLOTS[ev.button_index],ev.pressed,live)
	elif ev is InputEventMouseButton and ev.button_index==MOUSE_BUTTON_LEFT:
		_update("m1",V.SHARED_LIGHT,ev.pressed,live)

func _update(binding: String, slot: int, down: bool, live: bool) -> void:
	if down:
		if not live:
			_blocked[binding]=true
			return
		if _blocked.has(binding): return
		if not _held.has(binding) and not slot in _held.values() and not _queued.has(slot):
			_queued.append(slot)
		_held[binding]=slot
	else:
		_held.erase(binding)
		_blocked.erase(binding)

func frame(s: Dictionary, world_mouse: Vector2) -> Dictionary:
	var axes := motion.frame(s.boss,world_mouse)
	var slot: int = s.pressed
	var edge := V.NONE
	if slot != V.NONE:
		# Pending intents wait through RELEASE; a quick tap isn't dropped when
		# switching from another skill. One frame can only carry one edge.
		edge = V.HOLD if slot in _held.values() and _queued.is_empty() else V.RELEASE
	else:
		if not _queued.is_empty():
			slot = _queued.pop_front()
		elif V.SHARED_LIGHT in _held.values():
			# Light can continue after releasing a competing action; only a
			# fresh queued physical edge may start a one-shot skill.
			slot = V.SHARED_LIGHT
		if slot != V.NONE: edge = V.PRESS
	return {"version":V.VERSION,"tick":axes.tick,"actor_id":V.ACTOR,
		"move_x":axes.move_x,"move_y":axes.move_y,"aim_x":axes.aim_x,"aim_y":axes.aim_y,
		"action_slot":slot,"edge":edge}
