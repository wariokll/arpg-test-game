extends Node
## Compose the desk and arena; only Coordinator validates a terminal replay.
const Coordinator := preload("res://core/expedition/coordinator.gd")
const Items := preload("res://core/items/item_resource.gd")
const Desk := preload("res://ui/hub/hub.tscn")
const Duel := preload("res://ui/duel/duel.tscn")

# Tests supply their own empty private directory before the node enters the tree.
var data_dir_override := ""
var session := Coordinator.new()
var desk: Control
var active_duel: Control
var last_submission := {}
var _ticket := {}
var _paused := false
var _pause_button: Button

func _ready() -> void:
	var dir := data_dir_override
	if dir.is_empty():
		dir = ProjectSettings.globalize_path("user://expedition_v2").simplify_path()
		var legacy := ProjectSettings.globalize_path("user://expedition_v1")
		if not DirAccess.dir_exists_absolute(dir) and DirAccess.dir_exists_absolute(legacy):
			_show_problem("Найден профиль прежнего формата. Новый профиль не создан: для продолжения нужна явная миграция.")
			return
	if not DirAccess.dir_exists_absolute(dir):
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			_show_problem("Не удалось создать каталог сохранения.")
			return
	var opened := session.open_session(dir, Items.copy_v1(), "local_player", [])
	if not opened.get("ok",false):
		_show_problem("Не удалось открыть профиль. Существующие сохранения не заменены.\nКод: " + str(opened.get("error","unknown")))
		return
	desk = Desk.instantiate()
	add_child(desk)
	desk.bind_session(session)
	desk.combat_requested.connect(_open_duel)

func _show_problem(message: String) -> void:
	var status := Label.new()
	status.position = Vector2(22,22)
	status.text = message
	add_child(status)

func _open_duel(ticket: Dictionary) -> void:
	if is_instance_valid(active_duel) or not _ticket.is_empty():
		return
	var view: Control = Duel.instantiate()
	if not view.begin_challenge(ticket):
		view.free()
		desk.cancel_combat(ticket)
		return
	_ticket = ticket.duplicate(true)
	last_submission = {}
	active_duel = view
	view.challenge_finished.connect(_on_terminal.bind(view))
	desk.hide()
	add_child(view)
	_pause_button = Button.new()
	_pause_button.text = "Пауза"
	_pause_button.tooltip_text = "Пауза / продолжить: Esc или Back"
	_pause_button.focus_mode = Control.FOCUS_ALL
	view.add_child(_pause_button)
	_pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause_button.offset_left = -160
	_pause_button.offset_top = 14
	_pause_button.offset_right = -14
	_pause_button.offset_bottom = 52
	_pause_button.pressed.connect(_toggle_pause)

func _on_terminal(payload: Dictionary, origin: Control) -> void:
	if not is_instance_valid(active_duel) or origin != active_duel or _ticket.is_empty():
		return
	if payload.get("kind") != "battle" or not payload.get("frames") is Array:
		_return_without_result()
		return
	for k in ["run_id","node","challenge"]:
		if payload.get(k) != _ticket.get(k):
			_return_without_result()
			return
	var ticket := _ticket.duplicate(true)
	_close_duel()
	last_submission = desk.submit_battle_replay(ticket, payload.frames)
	desk.restore_focus()

func _close_duel() -> void:
	if is_instance_valid(active_duel):
		active_duel.set_process_input(false)
		active_duel.set_physics_process(false)
		active_duel.hide()
		active_duel.queue_free()
	active_duel = null
	_paused = false
	_pause_button = null
	_ticket = {}
	if is_instance_valid(desk):
		desk.show()

func _return_without_result() -> void:
	if not is_instance_valid(active_duel):
		return
	var ticket := _ticket.duplicate(true)
	_close_duel()
	desk.cancel_combat(ticket)
	desk.restore_focus()

func _toggle_pause() -> void:
	if not is_instance_valid(active_duel):
		return
	_paused = not _paused
	active_duel.clear_live_input()
	active_duel.set_process_input(not _paused)
	active_duel.set_physics_process(not _paused)
	_pause_button.text = "Продолжить" if _paused else "Пауза"

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(active_duel):
		return
	var pad_back: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK
	var escape: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	# In combat B is a dash, even on a profile that maps it to UI cancel.
	if pad_back or escape:
		get_viewport().set_input_as_handled()
		_toggle_pause()
