extends RefCounted
## Raw physical events in, one quantized command out. No game rules.
const C := preload("res://core/combat/fixture_combat.gd")
const KEYS := {KEY_SPACE: C.DASH, KEY_Q: C.GUARD, KEY_E: C.PLACE, KEY_F: C.LIGHT}
const PAD := {JOY_BUTTON_A: C.LIGHT, JOY_BUTTON_B: C.DASH, JOY_BUTTON_X: C.GUARD, JOY_BUTTON_Y: C.PLACE}

var held := {}
var buttons := {}
var pending := {}
var motion := Vector2.ZERO
var stick := Vector2.ZERO
var mouse_at := Vector2.ZERO
var aim_from_mouse := false
var mouse_attack := false

func accept_event(event: InputEvent) -> String:
	if event is InputEventKey and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		held[key] = event.pressed
		if event.pressed:
			if key in KEYS:
				pending[KEYS[key]] = true
			match key:
				KEY_1: return "counter"
				KEY_2: return "trapper"
				KEY_R: return "repeat"
	elif event is InputEventMouseMotion:
		mouse_at = event.position
		aim_from_mouse = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		mouse_at = event.position
		aim_from_mouse = true
		mouse_attack = event.pressed
		if event.pressed:
			pending[C.LIGHT] = true
	elif event is InputEventJoypadButton:
		buttons[event.button_index] = event.pressed
		if event.pressed:
			if event.button_index in PAD:
				pending[PAD[event.button_index]] = true
			match event.button_index:
				JOY_BUTTON_START: return "repeat"
				JOY_BUTTON_BACK: return "other"
	elif event is InputEventJoypadMotion:
		match event.axis:
			JOY_AXIS_LEFT_X: motion.x = event.axis_value
			JOY_AXIS_LEFT_Y: motion.y = event.axis_value
			JOY_AXIS_RIGHT_X: stick.x = event.axis_value
			JOY_AXIS_RIGHT_Y: stick.y = event.axis_value
		if _quantize(stick) != Vector2i.ZERO:
			aim_from_mouse = false
	return ""

static func _quantize(v: Vector2, deadzone: float = 0.3) -> Vector2i:
	if not v.is_finite() or v.length_squared() < deadzone * deadzone:
		return Vector2i.ZERO
	var dominant := maxf(absf(v.x), absf(v.y))
	return Vector2i(int(signf(v.x)) if absf(v.x) > dominant * 0.4142 else 0,
		int(signf(v.y)) if absf(v.y) > dominant * 0.4142 else 0)

func _key(k: int, alt: int) -> bool:
	return held.get(k, false) or held.get(alt, false)

func _button(a: int) -> bool:
	for k in KEYS:
		if KEYS[k] == a and held.get(k, false):
			return true
	for b in PAD:
		if PAD[b] == a and buttons.get(b, false):
			return true
	return pending.has(a) or (a == C.LIGHT and mouse_attack)

func frame(s: Dictionary, world_mouse: Vector2) -> Dictionary:
	var move := Vector2i(int(_key(KEY_D, KEY_RIGHT)) - int(_key(KEY_A, KEY_LEFT)),
		int(_key(KEY_S, KEY_DOWN)) - int(_key(KEY_W, KEY_UP)))
	if move == Vector2i.ZERO:
		move = _quantize(motion)
	var dpad := Vector2i(int(buttons.get(JOY_BUTTON_DPAD_RIGHT, false)) - int(buttons.get(JOY_BUTTON_DPAD_LEFT, false)),
		int(buttons.get(JOY_BUTTON_DPAD_DOWN, false)) - int(buttons.get(JOY_BUTTON_DPAD_UP, false)))
	if move == Vector2i.ZERO:
		move = dpad
	var aim := _quantize(world_mouse - Vector2(s.x, s.y), 4.0) if aim_from_mouse else _quantize(stick)
	if aim == Vector2i.ZERO:
		aim = move if move != Vector2i.ZERO else Vector2i(1, 0)
	var action := 0
	var specialty := C.GUARD if s.archetype == "counter" else C.PLACE
	for candidate in [specialty, C.DASH, C.LIGHT]:
		if _button(candidate):
			action = candidate
			break
	pending.clear()
	return {"tick": s.tick + 1, "actor_id": C.PLAYER, "move_x": move.x, "move_y": move.y,
		"aim_x": aim.x, "aim_y": aim.y, "action_bits": action}
