extends Control
## Training view. Owns the fixture clock and controls, not simulation rules.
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

func _ready() -> void:
	_layout()
	start("counter")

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
	counter_button.pressed.connect(func(): start("counter"))
	trapper_button.pressed.connect(func(): start("trapper"))
	repeat_button.pressed.connect(func(): start(snapshot.archetype))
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
	vitals.add_child(_label("Часовой", 15))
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

func start(origin: String) -> void:
	var initial := C.initial_state(origin)
	if initial.is_empty():
		return
	snapshot = initial
	last_events = []
	last_frame = {}
	remainder = 0.0
	input = InputAdapter.new()
	_sync_view()

func route_event(event: InputEvent) -> void:
	var command: String = input.accept_event(event)
	if command in ["counter", "trapper"]:
		start(command)
	elif command == "repeat" and not snapshot.is_empty():
		start(snapshot.archetype)
	elif command == "other" and not snapshot.is_empty():
		start("trapper" if snapshot.archetype == "counter" else "counter")

func _input(event: InputEvent) -> void:
	if arena == null:
		return
	if event is InputEventMouseButton and event.pressed:
		if not arena.get_global_rect().has_point(event.position):
			return # HUD clicks cannot accidentally attack behind a button.
	route_event(event)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		input = InputAdapter.new()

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
		count += 1
		_sync_view()
	return count

func _sync_view() -> void:
	arena.snapshot = snapshot
	arena.queue_redraw()
	player_hp.value = snapshot.hp
	enemy_hp.value = snapshot.enemy_hp
	counter_button.disabled = snapshot.archetype == "counter"
	trapper_button.disabled = snapshot.archetype == "trapper"
	instruction.text = "WASD / левый стик: ходьба    Мышь / правый стик: прицел    ЛКМ / A: удар    Пробел / B: рывок\n"
	if snapshot.archetype == "counter":
		instruction.text += "Q / X: парируйте в момент удара, затем ударьте в открывшееся окно."
	else:
		instruction.text += "E / Y: поставьте мину на пути Часового до его подхода."
	instruction.text += "    Start: повтор    Back: смена"
	if snapshot.outcome != "running":
		state_label.text = {"victory": "Победа", "death": "Поражение", "draw": "Ничья"}[snapshot.outcome] + "   /   R или Start: повторить"
		return
	if snapshot.tick < snapshot.riposte_until:
		state_label.text = "КОНТРАТАКА   ·   ударьте в открывшееся окно"
		return
	match snapshot.phase:
		"warning":
			state_label.text = "ПРЕДУПРЕЖДЕНИЕ   ·   пунктирная зона   ·   %d тиков" % (snapshot.warn_tick + C.TELEGRAPH - snapshot.tick)
		"active":
			state_label.text = "УДАР   ·   сплошная зона"
		"recover":
			state_label.text = "ВОССТАНОВЛЕНИЕ   ·   Часовой отходит"
		_:
			state_label.text = "СБЛИЖЕНИЕ   ·   %s" % ("Страж" if snapshot.archetype == "counter" else "Ловчий")
