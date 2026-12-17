extends Control
## Training or one externally assigned encounter; owns no result authority.
signal challenge_finished(payload: Dictionary)
signal checkpoint_failed(error: String)
const CHALLENGE_KEYS := ["run_id", "node", "challenge", "origin", "encounter"]
const C := preload("res://core/combat/fixture_combat.gd")
const SignaturePolicy := preload("res://core/expedition/signature_policy.gd")
const InputAdapter := preload("res://ui/duel/duel_input.gd")
const Arena := preload("res://ui/duel/duel_arena.gd")
const DT := 1.0 / C.HZ
const ACCUM_EPS := 0.0000000001

var hud := preload("res://ui/quarry/combat_hud.gd").new()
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
var _pending_frames: Array = []
var _checkpoint := Callable()
var _checkpoint_blocked := false

func _ready() -> void:
	_layout()
	if _pending_start.is_empty():
		start("counter")
	else:
		var initial := _pending_start
		_pending_start = {}
		_start_from(initial,_pending_frames)
		_pending_frames = []

func _layout() -> void:
	arena = Arena.new()
	hud.build(self, arena)
	player_hp = hud.player_bar
	player_hp.max_value = 12
	enemy_hp = hud.enemy_bar
	state_label = hud.state_text
	instruction = hud.instruction
	title_label = hud.title
	enemy_name = hud.enemy_name
	counter_button = hud.origin_buttons[0]
	trapper_button = hud.origin_buttons[1]
	repeat_button = hud.origin_buttons[2]
	counter_button.pressed.connect(func(): start("counter", _encounter))
	trapper_button.pressed.connect(func(): start("trapper", _encounter))
	repeat_button.pressed.connect(func(): start(snapshot.archetype, _encounter))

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
func begin_challenge(ticket: Variant, confirmed_frames: Array = [], record: Callable = Callable()) -> bool:
	if not _challenge.is_empty() or typeof(ticket) != TYPE_DICTIONARY:
		return false
	var has_threat: bool = ticket.has("threat")
	var has_signature: bool = ticket.has(SignaturePolicy.TICKET_KEY)
	if ticket.size() != CHALLENGE_KEYS.size()+int(has_threat)+int(has_signature):
		return false
	if has_threat and (typeof(ticket.threat) != TYPE_INT or ticket.threat != 1):
		return false
	for key: String in CHALLENGE_KEYS:
		if typeof(ticket.get(key)) != TYPE_STRING:
			return false
	for key in ["run_id", "node"]:
		if not _identifier(ticket[key], "abcdefghijklmnopqrstuvwxyz0123456789-_", 1, 96):
			return false
	if not _identifier(ticket.challenge, "0123456789abcdef", 64, 64):
		return false
	var profile := SignaturePolicy.decode_ticket(ticket.origin,ticket)
	if not profile.ok:
		return false
	var initial := C.initial_state(ticket.origin, ticket.encounter, ticket.get("threat",0),profile.rule_ids)
	if initial.is_empty():
		return false
	if confirmed_frames.size() > C.MAX_TICK:
		return false
	for frame in confirmed_frames:
		var step := C.step(initial,frame)
		if not step.ok:
			return false
		initial=step.state
	_checkpoint=record
	_challenge = ticket.duplicate(true) # The optional companion is nested and detached.
	_encounter = _challenge.encounter
	if arena == null:
		_pending_start = initial
		_pending_frames = confirmed_frames.duplicate(true)
	else:
		_start_from(initial,confirmed_frames)
	return true

func _start_from(initial: Dictionary, confirmed_frames: Array = []) -> void:
	snapshot = initial
	last_events = []
	last_frame = {}
	remainder = 0.0
	input = InputAdapter.new()
	_frames = confirmed_frames.duplicate(true)
	_checkpoint_blocked = false
	var profile := SignaturePolicy.decode_ticket(initial.archetype,_challenge)
	var pristine := C.initial_state(initial.archetype,_encounter,_challenge.get("threat",0),profile.rule_ids)
	enemy_hp.max_value = pristine.enemy_hp
	_sync_view()
	if not _challenge.is_empty() and snapshot.outcome != "running":
		# Last frame was durable but the process died before route settlement.
		_publish_terminal.call_deferred()

func _publish_terminal() -> void:
	if _challenge.is_empty() or _emitted or snapshot.outcome == "running":
		return
	_emitted = true # Mark first; a re-entrant signal handler cannot emit again.
	var replay := _frames
	_frames = [] # Own no aliases to arrays or frame dictionaries once published.
	challenge_finished.emit({"kind": "battle", "run_id": _challenge.run_id,
		"node": _challenge.node, "challenge": _challenge.challenge, "frames": replay})

func route_event(event: InputEvent) -> void:
	hud.observe_input(event)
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
	if _checkpoint_blocked or not is_finite(delta) or delta < 0 or snapshot.is_empty() or snapshot.outcome != "running":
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
		if _checkpoint.is_valid():
			var confirmed: Dictionary = _checkpoint.call(next_frame)
			if not confirmed.get("ok",false):
				_checkpoint_blocked = true
				set_physics_process(false)
				checkpoint_failed.emit(confirmed.get("error","battle_progress_write"))
				return count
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
	arena.observe_snapshot(snapshot,last_events,last_frame)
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
	hud.sync(snapshot,outward)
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
			state_label.text = "ПРЕДУПРЕЖДЕНИЕ   ·   %s   ·   через %.1f с" % [label, ceilf(float(zone.from_tick - snapshot.tick)*10.0/C.HZ)/10.0]
		"active":
			state_label.text = "ВЫПАД   ·   сплошная полоса" if C.hazard(snapshot).get("behavior") == "lunge" else "УДАР   ·   сплошная зона"
		"relocate":
			state_label.text = "СМЕНА ФАЗЫ   ·   Сердце уходит на фланг"
		"recover":
			state_label.text = "ВОССТАНОВЛЕНИЕ   ·   %s отходит" % enemy_name.text
		_:
			state_label.text = "СБЛИЖЕНИЕ   ·   %s" % ("Страж" if snapshot.archetype == "counter" else "Ловчий")
