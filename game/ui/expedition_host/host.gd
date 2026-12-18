extends Node
## Compose the desk and arena; only Coordinator validates a terminal replay.
const Coordinator := preload("res://core/expedition/coordinator.gd")
const Items := preload("res://core/items/item_resource.gd")
const Desk := preload("res://ui/hub/hub.tscn")
const Duel := preload("res://ui/duel/duel.tscn")
const PRACTICE := {
	"fan_practice":preload("res://training/fan_drill/drill.tscn"),
	"early_response_practice":preload("res://training/early_response/drill.tscn"),
	"quiet_excavation_practice":preload("res://training/quiet_excavation/camp.tscn"),
	"spillway_practice":preload("res://training/spillway_probe/camp.tscn"),
}

# Tests supply their own empty private directory before the node enters the tree.
var data_dir_override := ""
var server_profile_id:="local_player"
var server_ward_study:=false
var session := Coordinator.new()
var visual_effects := preload("res://ui/quarry/visual_effects.gd").new()
var desk: Control
var active_duel: Control
var _practice: Control
var _practice_source := ""
var _quiet_attempt:=0
var last_submission := {}
const TERMINAL_HOLD_SECONDS := 0.4
var _retired_duel: Control
var _retired_duel_id := 0
var _ticket := {}
var _paused := false
var _pause_button: Button
var _pause_panel: Control
const PauseSheet:=preload("res://ui/quarry/pause_panel.gd")
const EarnedKit:=preload("res://training/ward_v1_trial/ward_kernel.gd")
const QTheme:=preload("res://ui/quarry/skin.gd")
const ResumeNotice:=preload("res://ui/quarry/battle_resume_notice.gd")

func _ready() -> void:
	var dir := data_dir_override
	if dir.is_empty():
		dir = ProjectSettings.globalize_path("user://expedition_v2").simplify_path()
		var legacy := ProjectSettings.globalize_path("user://expedition_v1")
		if not DirAccess.dir_exists_absolute(dir) and DirAccess.dir_exists_absolute(legacy):
			_show_problem("Найден профиль прежнего формата. Новый профиль не создан: для продолжения нужна явная миграция.")
			return
	var opened := _open_profile(dir)
	if not opened.get("ok",false):
		if opened.get("error")=="profile_directory_create":
			_show_problem("Не удалось создать каталог сохранения.")
			return
		_show_problem(ResumeNotice.describe(str(opened.get("error","unknown")),true) + "\nПапка профиля: " + dir)
		return
	# Tests that override the journal directory never touch real preferences.
	if data_dir_override.is_empty():
		visual_effects.load_user_preferences()
	visual_effects.changed.connect(_on_visual_effects_changed)
	desk = _make_desk()
	desk.visual_effects = visual_effects
	desk.practice_lessons_available = true
	add_child(desk)
	desk.bind_session(session)
	desk.combat_requested.connect(_open_duel)
	desk.practice_requested.connect(_open_practice)

func _open_profile(dir: String) -> Dictionary:
	if not DirAccess.dir_exists_absolute(dir) and DirAccess.make_dir_recursive_absolute(dir)!=OK:
		return {"ok":false,"error":"profile_directory_create"}
	return session.open_session(dir,Items.copy_v1(),server_profile_id,[],server_ward_study)

func _make_desk() -> Control:
	return Desk.instantiate()

func _open_practice(lesson: String) -> void:
	if not PRACTICE.has(lesson) or is_instance_valid(_practice) or is_instance_valid(active_duel) or not _ticket.is_empty() or _retired_duel_id!=0:
		return
	if not is_instance_valid(desk) or not desk.is_visible_in_tree() or desk._stage!="hub" or session.view().get("phase") not in ["hub","finished"]:
		return
	var view: Control=PRACTICE[lesson].instantiate()
	if lesson=="quiet_excavation_practice":
		_quiet_attempt+=1
		if not view.prepare_camp(_quiet_attempt,desk.camp_practice_pad()):
			view.free()
			return
	if lesson=="spillway_practice" and not view.prepare_camp(desk.camp_practice_pad()):
		view.free()
		return
	_practice=view
	_practice_source=lesson
	# Scenes receive only presentation state and a return callback: no
	# Coordinator, profile path, ticket, or combat result signal.
	if view.has_method("set_camp_return"): view.set_camp_return()
	view.close_requested.connect(_close_practice.bind(view))
	desk.hide()
	add_child(view)
	view.set_reduced_effects(visual_effects.reduced)

func _close_practice(source: Control) -> void:
	if not is_instance_valid(source) or source!=_practice: return
	var prior:=_practice_source
	_practice=null
	_practice_source=""
	source.set_process_input(false)
	source.set_process_unhandled_input(false)
	source.set_physics_process(false)
	source.hide()
	source.queue_free()
	if is_instance_valid(desk):
		desk.show()
		desk.restore_focus(prior)

func _show_problem(message: String) -> void:
	var status := Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = message
	add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	status.offset_left = 22
	status.offset_top = 22
	status.offset_right = -22
	status.offset_bottom = -22

func _make_duel(_selected:Dictionary)->Control:
	return Duel.instantiate()

func _open_duel(ticket: Dictionary) -> void:
	if _retired_duel_id != 0 or is_instance_valid(_practice):
		desk.cancel_combat(ticket)
		return
	if is_instance_valid(active_duel) or not _ticket.is_empty():
		return
	# A Duel validates shape; only the current Coordinator can vouch for
	# the chapter, tier, and exact challenge presented by the desk.
	if ticket.is_empty() or ticket != session.challenge_ticket():
		desk.cancel_combat(ticket)
		return
	var progress := session.resume_battle(ticket)
	if not progress.ok:
		desk.report_battle_checkpoint(ticket,progress.error)
		return
	var view: Control = _make_duel(ticket)
	if not view.begin_challenge(ticket,progress.frames,session.record_battle_frame.bind(ticket.duplicate(true))):
		view.free()
		desk.cancel_combat(ticket)
		return
	_ticket = ticket.duplicate(true)
	last_submission = {}
	active_duel = view
	view.challenge_finished.connect(_on_terminal.bind(view))
	view.checkpoint_failed.connect(_on_checkpoint_failed.bind(view))
	desk.hide()
	add_child(view)
	# The stock inlay remains on any verified Gallery ticket.
	var gallery:bool=ticket.get("node")=="gallery" and ticket.get("encounter")=="fixture"
	view.arena.set_gallery_detail(gallery)
	# Canonical mounted session, not the launcher's transport defaults. Water
	# inherits local_player and a false ward flag before mounting its own script.
	if gallery and session.get_script()==Coordinator and session._profile_id=="local_player" and not session._ward_study:
		view.arena.set_ordinary_gallery_strata(true)
	view.arena.set_ordinary_elite_visual(ticket.get("node")=="gate" and ticket.get("encounter")=="quarry_elite")
	view.arena.set_reduced_effects(visual_effects.reduced)
	_pause_button = Button.new()
	_pause_button.text = "Пауза"
	QTheme.button(_pause_button)
	_pause_button.add_theme_font_size_override("font_size",14)
	_pause_button.icon=QTheme.icon("pause")
	_pause_button.tooltip_text = "Пауза / продолжить: Esc или Back"
	_pause_button.focus_mode = Control.FOCUS_ALL
	view.add_child(_pause_button)
	_pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause_button.offset_left = -99
	_pause_button.offset_top = 9
	_pause_button.offset_right = -8
	_pause_button.offset_bottom = 42
	_pause_button.pressed.connect(_toggle_pause)

func _on_checkpoint_failed(error: String, origin: Control) -> void:
	if not is_instance_valid(active_duel) or origin != active_duel or _ticket.is_empty():
		return
	var ticket := _ticket.duplicate(true)
	_close_duel()
	desk.report_battle_checkpoint(ticket,error)
	desk.restore_focus()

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
	# Close input and the replay ticket before dispatch. No animation timer is allowed
	# to delay Coordinator validation, the durable journal write or a refusal.
	var ticket := _ticket.duplicate(true)
	_ticket = {}
	origin.set_process_input(false)
	origin.set_process_unhandled_input(false)
	origin.set_physics_process(false)
	origin.clear_live_input()
	if is_instance_valid(_pause_button):
		_pause_button.disabled = true
		_pause_button.hide()
	last_submission = desk.submit_battle_replay(ticket, payload.frames)
	var terminal: bool = origin.snapshot.get("outcome") in ["victory","death","draw"]
	if last_submission.get("ok",false) and terminal and _terminal_linger_enabled():
		active_duel = null
		_paused = false
		_pause_button = null
		_retired_duel = origin
		_retired_duel_id = origin.get_instance_id()
		_arm_terminal_timer(_retired_duel_id)
		return
	_close_duel()
	desk.restore_focus()

func _terminal_linger_enabled() -> bool:
	# Native players see the settling tableau. Source/PCK tests that deliberately
	# dispatch a terminal envelope still return synchronously in headless mode.
	return DisplayServer.get_name() != "headless"

func _arm_terminal_timer(view_id: int) -> void:
	get_tree().create_timer(TERMINAL_HOLD_SECONDS,false).timeout.connect(_end_terminal_linger.bind(view_id))

func _end_terminal_linger(view_id: int) -> void:
	if view_id == 0 or _retired_duel_id != view_id:
		return
	var view := _retired_duel
	_retired_duel = null
	_retired_duel_id = 0
	if is_instance_valid(view):
		view.hide()
		view.queue_free()
	if is_instance_valid(desk):
		desk.show()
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
	_pause_panel = null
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

func _on_visual_effects_changed(reduced: bool) -> void:
	if is_instance_valid(active_duel):
		active_duel.arena.set_reduced_effects(reduced)

	if is_instance_valid(_practice):
		_practice.set_reduced_effects(reduced)

func _toggle_pause() -> void:
	if not is_instance_valid(active_duel):
		return
	_paused = not _paused
	active_duel.clear_live_input()
	active_duel.set_process_input(not _paused)
	active_duel.set_physics_process(not _paused)
	_pause_button.visible=not _paused
	if _paused:
		var earned_control:=""
		if server_ward_study:
			match EarnedKit.snapshot_mode(active_duel.snapshot):
				EarnedKit.TRAIL:earned_control="Ложный след"
				EarnedKit.WARD:earned_control="Заслон"
		_pause_panel=PauseSheet.build(active_duel.snapshot.archetype,active_duel.hud.pad_mode,visual_effects,earned_control)
		active_duel.add_child(_pause_panel)
		_pause_panel.resume_requested.connect(_toggle_pause)
		_pause_panel.resume_button.grab_focus()
	elif is_instance_valid(_pause_panel):
		_pause_panel.hide()
		_pause_panel.queue_free()
		_pause_panel=null

func _input(event:InputEvent)->void:
	if _paused and is_instance_valid(active_duel):
		active_duel.observe_paused_ward_input(event)

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(active_duel):
		return
	var pad_back: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK
	var escape: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	# In combat B is a dash, even on a profile that maps it to UI cancel.
	var resume_pad: bool=_paused and event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_A
	if pad_back or escape or resume_pad:
		get_viewport().set_input_as_handled()
		if resume_pad and is_instance_valid(_pause_panel):
			_pause_panel.activate_focused()
		else:
			_toggle_pause()
