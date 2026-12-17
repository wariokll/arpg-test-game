extends Control
## Training or one externally assigned encounter; owns no result authority.
signal challenge_finished(payload: Dictionary)
const CHALLENGE_KEYS := ["run_id", "node", "challenge", "origin", "encounter"]
const C := preload("res://core/combat/fixture_combat.gd")
const InputAdapter := preload("res://ui/duel/duel_input.gd")
const Arena := preload("res://ui/duel/duel_arena.gd")
const DT := 1.0 / C.HZ
const ACCUM_EPS := 0.0000000001

var snapshot := {}
var last_events: Array = []
var last_frame := {}
var remainder := 0.0
var input := InputAdapter.new()
var arena: Control
var player_hp: ProgressBar
var enemy_hp: ProgressBar
var state_label: Label
var instruction: Label
var counter_button: Button
var trapper_button: Button
var repeat_button: Button
var title_label: Label
var enemy_name: Label
var _encounter := "fixture"
var _challenge := {}
var _frames: Array = []
var _emitted := false
var _pending_start := {}

func _ready() -> void:
	_layout()
	if _pending_start.is_empty():
		start("counter")
	else:
		var initial := _pending_start
		_pending_start = {}
		_start_from(initial)

func _label(words: String, size_px: int) -> Label:
	var l := Label.new()
	l.text = words
	l.add_theme_font_size_override("font_size", size_px)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(words: String) -> Button:
	var b := Button.new()
	b.text = words
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(110, 38)
	return b

func _layout() -> void:
	var back := ColorRect.new()
	back.color = Color("#132024")
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pad := MarginContainer.new()
	add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top", "bottom", "left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 14)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	pad.add_child(column)
	var menu := HBoxContainer.new()
	menu.add_theme_constant_override("separation", 8)
	column.add_child(menu)
	title_label = _label("КАРЬЕР   /   ТРЕНИРОВКА", 20)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.add_child(title_label)
	counter_button = _button("1  Страж")
	trapper_button = _button("2  Ловчий")
	repeat_button = _button("R  Повторить")
	menu.add_child(counter_button)
	menu.add_child(trapper_button)
	menu.add_child(repeat_button)
	counter_button.pressed.connect(func(): start("counter", _encounter))
	trapper_button.pressed.connect(func(): start("trapper", _encounter))
	repeat_button.pressed.connect(func(): start(snapshot.archetype, _encounter))
	var vitals := HBoxContainer.new()
	vitals.add_theme_constant_override("separation", 10)
	column.add_child(vitals)
	vitals.add_child(_label("Вы", 15))
	player_hp = ProgressBar.new()
	enemy_hp = ProgressBar.new()
	for bar in [player_hp, enemy_hp]:
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.max_value = 12
		bar.show_percentage = false
		bar.custom_minimum_size.y = 12
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill := StyleBoxFlat.new()
		fill.bg_color = Arena.WARD if bar == player_hp else Arena.THREAT
		bar.add_theme_stylebox_override("fill", fill)
	vitals.add_child(player_hp)
	enemy_name = _label("Часовой", 15)
	vitals.add_child(enemy_name)
	vitals.add_child(enemy_hp)
	state_label = _label("", 20)
	column.add_child(state_label)
	arena = Arena.new()
	arena.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arena.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.clip_contents = true
	column.add_child(arena)
	instruction = _label("", 15)
	instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(instruction)

func start(origin: String, encounter: String = "fixture") -> bool:
	if not _challenge.is_empty():
		return false
	var initial := C.initial_state(origin, encounter)
	if initial.is_empty():
		return false
	_encounter = encounter
	if arena == null:
		_pending_start = initial
	else:
		_start_from(initial)
	return true

static func _identifier(value: Variant, digits: String, min_length: int, max_length: int) -> bool:
	if typeof(value) != TYPE_STRING or value.length() < min_length or value.length() > max_length:
		return false
	for ch in value:
		if not digits.contains(ch):
			return false
	return true

## One host-issued ticket per Duel instance; IDs are not a proof of authorization.
## The coordinator must check the ticket and re-run the frames itself.
func begin_challenge(ticket: Variant) -> bool:
	if not _challenge.is_empty() or typeof(ticket) != TYPE_DICTIONARY or ticket.size() != CHALLENGE_KEYS.size():
		return false
	for key: String in CHALLENGE_KEYS:
		if typeof(ticket.get(key)) != TYPE_STRING:
			return false
	for key in ["run_id", "node"]:
		if not _identifier(ticket[key], "abcdefghijklmnopqrstuvwxyz0123456789-_", 1, 96):
			return false
	if not _identifier(ticket.challenge, "0123456789abcdef", 64, 64):
		return false
	var initial := C.initial_state(ticket.origin, ticket.encounter)
	if initial.is_empty():
		return false
	_challenge = ticket.duplicate() # All fields are strings; no caller-owned state references.
	_encounter = _challenge.encounter
	if arena == null:
		_pending_start = initial
	else:
		_start_from(initial)
	return true

func _start_from(initial: Dictionary) -> void:
	snapshot = initial
	last_events = []
	last_frame = {}
	remainder = 0.0
	input = InputAdapter.new()
	_frames.clear()
	enemy_hp.max_value = initial.enemy_hp
	_sync_view()

func _publish_terminal() -> void:
	if _challenge.is_empty() or _emitted or snapshot.outcome == "running":
		return
	_emitted = true # Mark first; a re-entrant signal handler cannot emit again.
	var replay := _frames
	_frames = [] # Own no aliases to arrays or frame dictionaries once published.
	challenge_finished.emit({"kind": "battle", "run_id": _challenge.run_id,
		"node": _challenge.node, "challenge": _challenge.challenge, "frames": replay})

func route_event(event: InputEvent) -> void:
	var command: String = input.accept_event(event)
	if not _challenge.is_empty():
		return # Intent to switch/retry is never a second world-issued battle.
	if command in ["counter", "trapper"]:
		start(command, _encounter)
	elif command == "repeat" and not snapshot.is_empty():
		start(snapshot.archetype, _encounter)
	elif command == "other" and not snapshot.is_empty():
		start("trapper" if snapshot.archetype == "counter" else "counter", _encounter)

func _input(event: InputEvent) -> void:
	if arena == null:
		return
	if event is InputEventMouseButton and event.pressed:
		if not arena.get_global_rect().has_point(event.position):
			return # HUD clicks cannot accidentally attack behind a button.
	route_event(event)

func clear_live_input() -> void:
	input = InputAdapter.new()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		clear_live_input()

func _physics_process(delta: float) -> void:
	advance_seconds(delta)

func advance_seconds(delta: float) -> int:
	if not is_finite(delta) or delta < 0 or snapshot.is_empty() or snapshot.outcome != "running":
		return 0
	remainder += delta
	var count := 0
	# Bound frame work without discarding accumulated time; inputs are sampled per tick.
	while count < 8 and remainder + ACCUM_EPS >= DT and snapshot.outcome == "running":
		remainder = maxf(0, remainder - DT)
		var player := Vector2(snapshot.x, snapshot.y)
		var world_mouse: Vector2 = arena.pointer_world_at(arena.get_global_transform_with_canvas().affine_inverse() * input.mouse_at, player)
		var next_frame := input.frame(snapshot, world_mouse)
		var r := C.step(snapshot, next_frame)
		if not r.ok:
			set_physics_process(false)
			state_label.text = "Ошибка ввода: " + r.error
			break
		snapshot = r.state
		last_events = r.events
		last_frame = next_frame
		if not _challenge.is_empty():
			_frames.append(next_frame.duplicate())
		count += 1
		_sync_view()
		if snapshot.outcome != "running":
			_publish_terminal()
			return count
	return count

func _sync_view() -> void:
	arena.snapshot = snapshot
	arena.queue_redraw()
	player_hp.value = snapshot.hp
	enemy_hp.value = snapshot.enemy_hp
	var outward := not _challenge.is_empty()
	for button in [counter_button, trapper_button, repeat_button]:
		button.visible = not outward
	counter_button.disabled = outward or snapshot.archetype == "counter"
	trapper_button.disabled = outward or snapshot.archetype == "trapper"
	repeat_button.disabled = outward
	title_label.text = "КАРЬЕР   /   ВЫЛЕТ" if outward else "КАРЬЕР   /   ТРЕНИРОВКА"
	enemy_name.text = "Страж разлома" if _encounter == "quarry_elite" else "Часовой"
	var boss := _encounter == "quarry_boss"
	if boss:
		enemy_name.text = "Сердце шлюза"
		title_label.text = "СЕРДЦЕ ШЛЮЗА   /   ФАЗА " + ("II" if snapshot.boss_phase == 1 else "I")
	instruction.text = "WASD / левый стик: ходьба    Мышь / правый стик: прицел    ЛКМ / A: удар    Пробел / B: рывок\n"
	if snapshot.archetype == "counter":
		instruction.text += "Q / X: парируйте в момент удара, затем ударьте в открывшееся окно."
	else:
		instruction.text += "E / Y: поставьте мину на пути противника до его подхода." if boss else "E / Y: поставьте мину на пути Часового до его подхода."
	if not outward:
		instruction.text += "    Start: повтор    Back: смена"
	if snapshot.outcome != "running":
		state_label.text = {"victory": "Победа", "death": "Поражение", "draw": "Ничья"}[snapshot.outcome] + ("   /   Конец боя" if outward else "   /   R или Start: повторить")
		return
	if snapshot.tick < snapshot.riposte_until:
		state_label.text = "КОНТРАТАКА   ·   ударьте в открывшееся окно"
		return
	match snapshot.phase:
		"warning":
			var zone := C.hazard(snapshot)
			var label := "полоса" if zone.shape == "strip" else ("круг" if _encounter != "fixture" else "пунктирная зона")
			if zone.get("behavior") == "lunge":
				label = "выпад по стрелке"
			state_label.text = "ПРЕДУПРЕЖДЕНИЕ   ·   %s   ·   %d тиков" % [label, zone.from_tick - snapshot.tick]
		"active":
			state_label.text = "ВЫПАД   ·   сплошная полоса" if C.hazard(snapshot).get("behavior") == "lunge" else "УДАР   ·   сплошная зона"
		"relocate":
			state_label.text = "СМЕНА ФАЗЫ   ·   Сердце уходит на фланг"
		"recover":
			state_label.text = "ВОССТАНОВЛЕНИЕ   ·   %s отходит" % enemy_name.text
		_:
			state_label.text = "СБЛИЖЕНИЕ   ·   %s" % ("Страж" if snapshot.archetype == "counter" else "Ловчий")
