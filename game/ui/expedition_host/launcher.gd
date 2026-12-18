extends "res://ui/expedition_host/host.gd"
## Standard startup. Each choice enters the same Host/Hub; no default campaign.
const Kit := preload("res://training/ward_v1_trial/ward_kernel.gd")
const CommittedCampaign := preload("committed_campaign.gd")
const CAMPAIGN_HOME := "quarry_campaign"
const CAMPAIGN_ID := "ward_study_campaign"
var _menu: Control
var _panel: VBoxContainer
var _rows: Array[Button] = []
var _menu_epoch := 0
var _held := {}
var _back_enabled := false
var _mount_mode := ""
var _mount_problem := ""

func _ready() -> void:
	if not data_dir_override.is_empty(): # Existing scoped integration runners.
		super._ready()
		return
	_show_profiles()

func _campaign_path() -> String:
	return ProjectSettings.globalize_path("user://").path_join(CAMPAIGN_HOME).path_join(CAMPAIGN_ID).simplify_path()

## A chooser probe, not admission. Verified journal + Kit resolver still own
## typed origin, Lift provenance, selected item/slot and exact combat ticket.
func _slot() -> String:
	var path := _campaign_path()
	var home := path.get_base_dir()
	var user := DirAccess.open(home.get_base_dir())
	if user == null or user.is_link(CAMPAIGN_HOME) or user.file_exists(CAMPAIGN_HOME): return "blocked"
	if not user.dir_exists(CAMPAIGN_HOME): return "absent"
	var slots := DirAccess.open(home)
	if slots == null or slots.is_link(CAMPAIGN_ID) or slots.file_exists(CAMPAIGN_ID): return "blocked"
	if not slots.dir_exists(CAMPAIGN_ID): return "absent"
	var d := DirAccess.open(path)
	if d == null or d.is_link("genesis") or d.is_link("000000.tip") or d.is_link("ledger") \
			or not d.file_exists("000000.tip") or not d.dir_exists("ledger"):
		return "blocked"
	var f := FileAccess.open(path.path_join("genesis"),FileAccess.READ)
	if f == null or f.get_length()<1 or f.get_length()>Coordinator.MAX_EVENT: return "blocked"
	var bytes := f.get_buffer(f.get_length())
	f.close()
	var v: Variant = bytes_to_var(bytes)
	if not v is Dictionary or not v.get("data") is Dictionary or v.size()!=2 or var_to_bytes(v)!=bytes: return "blocked"
	var g: Dictionary = v.data
	var catalog := Items.copy_v1()
	var a := Coordinator.A
	if not a._shape(g,["format","adapter","profile_id","items","catalog"]) \
			or g.format!=Kit.JOURNAL or g.profile_id!=CAMPAIGN_ID or g.adapter!=a.ADAPTER \
			or not g.items is Array or not g.items.is_empty() or g.catalog!=a.digest(catalog) \
			or v.get("digest")!=a.digest(g):
		return "blocked"
	return "present"

func _drop_menu() -> void:
	_menu_epoch += 1
	_rows.clear()
	if is_instance_valid(_menu):
		remove_child(_menu)
		_menu.queue_free()
		_menu=null

func _choice(title: String, action: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text=title
	b.custom_minimum_size.y=50
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	QTheme.button(b,accent)
	_panel.add_child(b)
	_rows.append(b)
	var epoch := _menu_epoch
	b.pressed.connect(func():
		if epoch==_menu_epoch and b in _rows: action.call())
	b.focus_exited.connect(_clear_accept_owner)
	return b

func _line(value: String, sz: int, color: Color) -> void:
	var l := QTheme.label(value,sz,color)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(l)

func _show_profiles(confirm := false, failure := "") -> void:
	_drop_menu()
	_back_enabled=confirm or not failure.is_empty()
	var menu := MarginContainer.new()
	menu.name="ProfileMenu"
	_menu=menu
	add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top","left","bottom","right"]:
		menu.add_theme_constant_override("margin_"+side,24)
	var surround := QTheme.box(QTheme.BG,QTheme.EDGE,24,24)
	menu.add_child(surround)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	surround.add_child(scroll)
	_panel=VBoxContainer.new()
	_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_panel.add_theme_constant_override("separation",10)
	scroll.add_child(_panel)
	_line("КАРЬЕР  /  ЭКСПЕДИЦИЯ",16,QTheme.AMBER)
	if not failure.is_empty():
		_line("Профиль не открыт",32,QTheme.INK)
		_line(failure,18,QTheme.AMBER)
		_choice("Назад к выбору профиля",_show_profiles)
	elif confirm:
		_draw_new_profile_confirmation()
	else:
		_line("Выбрать экспедицию",32,QTheme.INK)
		_line("Выбор профиля не переносит и не перезаписывает сохранения.",18,QTheme.SOFT)
		_choice("Обычный профиль",_open_ordinary)
		match _slot():
			"present":
				_choice("Продолжить экспедицию",_open_campaign.bind(false),true)
			"absent":
				_choice("Новая экспедиция",_show_profiles.bind(true),true)
			_:
				_line("Не удалось распознать сохранение экспедиции. Оно оставлено без изменений.",18,QTheme.AMBER)
		_append_optional_profiles()
	_line("↑ ↓  Выбор    ·    Enter / A  Принять" + ("    ·    Esc / B  Назад" if _back_enabled else ""),15,QTheme.SOFT)
	for i: int in _rows.size():
		var b := _rows[i]
		var before := _rows[posmod(i-1,_rows.size())]
		var next := _rows[(i+1)%_rows.size()]
		b.focus_previous=b.get_path_to(before)
		b.focus_neighbor_top=b.focus_previous
		b.focus_next=b.get_path_to(next)
		b.focus_neighbor_bottom=b.focus_next
	_rows[0].grab_focus()

func _draw_new_profile_confirmation() -> void:
	_line("Новая экспедиция",32,QTheme.INK)
	_line("Кампания начнётся налегке в отдельном профиле. Обычное сохранение останется на месте.",18,QTheme.SOFT)
	_choice("Назад",_cancel_new)
	_choice("Начать новую экспедицию",_open_campaign.bind(true),true)

func _append_optional_profiles() -> void:
	pass

func _cancel_new() -> void:
	_show_profiles()
	if _rows.size()>1: _rows[1].grab_focus()

func _open_ordinary() -> void:
	_mount_selected("ordinary") # Includes the original old-format fence and ordinary defaults.

func _open_campaign(create: bool) -> void:
	var path := _campaign_path()
	var slot := _slot()
	if create:
		if slot!="absent":
			_show_profiles(false,"Слот уже существует. Новое сохранение не создано.")
			return
		var folder := path.get_base_dir()
		var user := DirAccess.open(folder.get_base_dir())
		if user==null or (not user.dir_exists(CAMPAIGN_HOME) and user.make_dir(CAMPAIGN_HOME)!=OK) \
				or _slot()!="absent" or DirAccess.make_dir_absolute(path)!=OK:
			_show_profiles(false,"Не удалось создать отдельное сохранение.")
			return
		# Revalidate the just-created, empty slot before handing it to Host.
		var parent := DirAccess.open(folder)
		var fresh := Coordinator.Store._root(path)
		if user.is_link(CAMPAIGN_HOME) or parent==null or parent.is_link(CAMPAIGN_ID) or fresh==null \
				or not fresh.get_files().is_empty() or not fresh.get_directories().is_empty():
			_show_profiles(false,"Не удалось проверить пустой слот экспедиции.")
			return
	elif slot!="present":
		_show_profiles(false,"Сохранение не открыто. Новый профиль не создан.")
		return
	data_dir_override=path
	server_profile_id=CAMPAIGN_ID
	server_ward_study=true
	# Both player-selected profiles observe the existing global presentation
	# preference; only explicit player toggles save it, outside either journal.
	visual_effects.load_user_preferences()
	_mount_selected("new_campaign" if create else "continue_campaign")

func _mount_selected(mode: String) -> void:
	_drop_menu()
	_mount_mode=mode
	_mount_problem=""
	super._ready()
	_mount_mode=""
	if not is_instance_valid(desk):
		# No fallback: the user must actively return to the chooser.
		session=Coordinator.new()
		data_dir_override=""
		server_profile_id="local_player"
		server_ward_study=false
		_show_profiles(false,_mount_problem)

func _make_desk() -> Control:
	var view:=super._make_desk()
	if _mount_mode in ["new_campaign","continue_campaign"]:
		view.set_meta("campaign_heart_trophy",true)
	elif _mount_mode=="ordinary":
		view.set_meta("ordinary_echo_result",true)
		view.set_meta("ordinary_loadout_owner",server_profile_id)
	return view

func _make_duel(ticket:Dictionary)->Control:
	var view:=super._make_duel(ticket)
	if server_ward_study and server_profile_id==CAMPAIGN_ID and ticket.get("origin")=="counter":
		view.set_meta("campaign_riposte_hud",true)
	if server_ward_study and server_profile_id==CAMPAIGN_ID and ticket.get("node")=="breach" and ticket.get("encounter")=="quarry_boss":
		view.set_meta("campaign_player_notch",true)
		view.set_meta("campaign_breach_dressing",true)
		view.set_meta("campaign_heart_anticipation",true)
		view.set_meta("campaign_heart_lunge",true)
	return view

func _open_profile(dir: String) -> Dictionary:
	if _mount_mode=="continue_campaign":
		# No mkdir or recovery before the locked committed-only admission.
		var candidate := CommittedCampaign.new()
		session=candidate
		return candidate.open_committed(dir,Items.copy_v1(),server_profile_id)
	return super._open_profile(dir)

func _show_problem(message: String) -> void:
	if not _mount_mode.is_empty():
		_mount_problem=message.get_slice("\n",0)
	else:
		super._show_problem(message)

func _clear_accept_owner() -> void:
	for id in _held: _held[id]=[]

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_accept_owner()

func _input(event: InputEvent) -> void:
	if not is_instance_valid(_menu):
		super._input(event)
		return
	var accept := false
	var back := false
	var direction := 0
	var id := ""
	if event is InputEventKey:
		var code: Key = event.physical_keycode if event.physical_keycode!=KEY_NONE else event.keycode
		accept=code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]
		back=code==KEY_ESCAPE
		id="key:%d:%d" % [event.device,code]
	elif event is InputEventJoypadButton:
		accept=event.button_index==JOY_BUTTON_A
		back=event.button_index==JOY_BUTTON_B
		if event.button_index in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
			direction=-1 if event.button_index==JOY_BUTTON_DPAD_UP else 1
		id="pad:%d:%d" % [event.device,event.button_index]
	if not accept and not back and direction==0: return
	get_viewport().set_input_as_handled()
	var focus := get_viewport().gui_get_focus_owner()
	if direction!=0:
		if event.pressed:
			var index := _rows.find(focus)
			_rows[posmod(index+direction,_rows.size())].grab_focus()
		return
	if event.pressed:
		if (event is InputEventKey and event.echo) or _held.has(id):return
		_held[id]=[_menu_epoch,focus]
		return
	var owner: Array = _held.get(id,[])
	_held.erase(id)
	if owner.size()!=2 or owner[0]!=_menu_epoch or not is_instance_valid(owner[1]) or owner[1]!=focus: return
	if accept and focus in _rows:
		focus.pressed.emit()
	elif back and _back_enabled:
		if _rows.size()==1:
			_show_profiles()
		else:
			_cancel_new()
