extends Control
## Passive expedition desk. Caller owns the session and the combat scene.
signal combat_requested(ticket: Dictionary)
const STONE := Color("#121c21")
const PANEL := Color("#203137")
const INK := Color("#edf3ec")
const QUIET := Color("#b3c8c6")
const GOLD := Color("#ffc878")
const CYAN := Color("#84d8cf")
const ROOM := {"landing":"Лагерь", "floodgate":"Затвор", "gallery":"Галерея", "gantry":"Мостки", "beacon":"Маяк", "gate":"Ворота", "spillway":"Водосброс", "breach":"Разлом", "lift":"Подъёмник"}
const RISK := {"rush":"Натиск", "shield":"Щитоносец", "crossfire":"Перекрёстный огонь", "ward_and_runner":"Сигнальщик", "paired_guard":"Парный дозор", "warden":"Страж разлома", "sweep":"Удар волны", "none":"Без боя"}
const OUTCOME := {"evacuated":"Эвакуация завершена", "dead":"Поход прерван", "boss_victory":"Разлом закрыт"}
const ITEM := {"echo_seal":"Печать эха", "angle_lens":"Угловая линза", "wayfarer_token":"Жетон путника", "trail_staff":"Путевой посох"}
const ORIGIN := {"counter":"Страж", "trapper":"Ловчий"}
var _session: Object
var _snapshot := {}
var _selected := "counter"
var _stage := ""
var _confirm := {}
var _confirm_focus := ""
var _requested := {}
var _planning := false
var _epoch := 0
var _memory := {}
var _buttons := {}
var _order: Array[Button] = []
var _layout: VBoxContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _alert: Label
var _notice := ""

class SurveyMark extends Control:
	# An etched quarry cross-section, not a texture or an interactive control.
	func _draw() -> void:
		for i in 3:
			var y := 4.0 + 5.0*i
			draw_polyline(PackedVector2Array([Vector2(1,y),Vector2(9,y),Vector2(16,y+4),Vector2(23,y+4),Vector2(30,y)]), Color("#84d8cf"),1.5,true)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = STONE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","bottom","top"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	_layout = VBoxContainer.new()
	_layout.add_theme_constant_override("separation", 9)
	margin.add_child(_layout)
	refresh()

func bind_session(coordinator: Object) -> void:
	_session = coordinator
	_confirm.clear()
	_requested.clear()
	_memory.clear()
	_planning = false
	_stage = ""
	_notice = ""
	if is_node_ready():
		refresh()

func _state() -> Dictionary:
	if not is_instance_valid(_session) or not _session.has_method("view") or not _session.has_method("dispatch"):
		return {}
	var s: Variant = _session.call("view")
	return s if s is Dictionary and s.get("ok",false) else {}

func _style(fill: Color, line: Color, weight := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = line
	box.set_border_width_all(weight)
	box.set_corner_radius_all(5)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 7
	box.content_margin_bottom = 7
	return box

func _label(parent: Container, value: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = value
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",size)
	parent.add_child(l)
	return l

func _action(id: String, title: String, fn: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = title
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.y = 46
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_color_override("font_color",GOLD if accent else INK)
	b.add_theme_color_override("font_focus_color",GOLD if accent else INK)
	b.add_theme_stylebox_override("normal",_style(PANEL, Color("#63796f") if accent else Color("#44595b")))
	b.add_theme_stylebox_override("hover",_style(Color("#2e4345"),CYAN))
	b.add_theme_stylebox_override("pressed",_style(Color("#354d4d"),GOLD))
	var ring := _style(Color.TRANSPARENT,CYAN,3)
	ring.draw_center = false
	b.add_theme_stylebox_override("focus",ring)
	b.set_meta("hub_id",id)
	_list.add_child(b)
	_buttons[id] = b
	_order.append(b)
	var e := _epoch
	b.pressed.connect(func():
		if e == _epoch and _buttons.get(id) == b:
			fn.call())
	b.focus_entered.connect(func():
		if e == _epoch:
			_memory[_stage] = id)
	return b

func _stamp(s: Dictionary) -> Array:
	return [s.get("run_id",""), s.get("phase",""), s.get("node",""), s.get("challenge","")]

func refresh(prefer := "") -> void:
	if not is_instance_valid(_layout): return
	_epoch += 1
	var s := _state()
	if _stamp(s) != _stamp(_snapshot):
		_confirm.clear()
		_requested.clear()
		_planning = false
	_snapshot = s.duplicate(true)
	for child in _layout.get_children():
		_layout.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_order.clear()
	var p: String = s.get("phase","offline")
	if _planning and p == "finished": p = "hub"
	_stage = p + (":confirm" if not _confirm.is_empty() else "")
	var mast := HBoxContainer.new()
	mast.add_theme_constant_override("separation",12)
	_layout.add_child(mast)
	var mark := SurveyMark.new()
	mark.custom_minimum_size = Vector2(32,21)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mast.add_child(mark)
	var imprint := _label(mast,"КАРЬЕР РАЗЛОМОВ    /    ЭКСПЕДИЦИЯ",14,CYAN)
	imprint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	imprint.autowrap_mode = TextServer.AUTOWRAP_OFF
	var badge: String = {"hub":"00   /   ЛАГЕРЬ","choose":"01   /   МАРШРУТ","battle":"02   /   БОЙ","offer":"03   /   МАЯК","finished":"04   /   ИТОГ"}.get(p,"—   /   НЕТ СВЯЗИ")
	_label(mast,badge,13,GOLD).autowrap_mode = TextServer.AUTOWRAP_OFF
	var heading: String = {"hub":"Лагерь экспедиции","choose":"Выбор пути","battle":"Боевой рубеж","offer":"Находка у маяка","finished":OUTCOME.get(s.get("outcome",""),"Итог похода")}.get(p,"Связь с лагерем")
	if not _confirm.is_empty(): heading = "Подтверждение"
	_label(_layout, heading,34,INK)
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 2
	rule.color = Color("#52716b")
	_layout.add_child(rule)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation",7)
	_scroll.add_child(_list)
	if not _confirm.is_empty():
		_label(_list, str(_confirm.text),20,INK)
		_action("cancel","Назад  ·  ничего не менять",_cancel)
		_action("accept",str(_confirm.label),func(): _send(_confirm.cmd),true)
	else:
		match p:
			"hub":
				_label(_list,"Выбери происхождение. Оба начинают без вещей: снаряжать и страховать нечего.",18,QUIET)
				for k in ORIGIN:
					var desc := "Контрудар после защиты" if k == "counter" else "Контроль дистанции ловушками"
					_action("origin_"+k,("%s   %s  /  %s" % ["●" if _selected == k else "○",ORIGIN[k],desc]),_choose_origin.bind(k),_selected==k)
				_action("launch","Начать поход  ·  " + str(ORIGIN[_selected]),_launch,true)
			"choose":
				_label(_list,"Сейчас: %s. Указатели описывают следующий зал." % ROOM.get(s.node,s.node),18,QUIET)
				for n in s.choices:
					var title := "%s    /    %s" % [ROOM.get(n.id,n.id),RISK.get(n.pressure,n.pressure)]
					if n.role == "evac": title += "    ·    Эвакуация"
					_action("room_"+str(n.id),title+"\n"+str(n.hint),_enter.bind(n.duplicate(true)))
			"battle":
				_label(_list,"%s  /  %s" % [ROOM.get(s.node,s.node), ORIGIN.get(s.archetype,s.archetype)],22,INK)
				if s.get("last_battle") == "draw":
					_label(_list,"Ничья. Рубеж удержан противником: нужен новый бой.",17,QUIET)
				_label(_list,"Бой проходит на арене; результат определяется записью действий.",17,QUIET)
				var resume := _action("fight","Перейти на арену",request_combat,true)
				if not _requested.is_empty():
					resume.text = "Арена открыта"
					resume.disabled = true
			"offer":
				_label(_list,"Закрепи одну находку. Маяк сохранит её даже при гибели.",19,QUIET)
				for item in s.offers:
					_action("item_"+str(item.instance_id),str(ITEM.get(item.base_id,item.base_id)),_secure.bind(item.duplicate(true)))
			"finished":
				var descriptions := {"evacuated":"Подъёмник вывез находки. Контракт на разлом не закрыт.","dead":"Эвакуации не было. Закреплённые находки остались в лагере.","boss_victory":"Страж побеждён, контракт закрыт."}
				_label(_list, descriptions.get(s.outcome,"Поход завершён."),21,INK)
				_label(_list,"В хранилище: %d   ·   Место: %s" % [s.owned.size(),ROOM.get(s.node,s.node)],17,QUIET)
				_action("camp","Вернуться в лагерь",_plan_again,true)
			_:
				_label(_list,"Сессия экспедиции недоступна. Поход не начат.",18,QUIET)
	_alert = _label(_layout,_notice,15,GOLD)
	_alert.visible = not _notice.is_empty()
	_label(_layout,"↑ ↓  Выбор     ·     Enter / A  Принять     ·     Esc / B  Назад",14,QUIET)
	for i in _order.size():
		var b := _order[i]
		var prev := _order[posmod(i-1,_order.size())]
		var next := _order[(i+1)%_order.size()]
		b.focus_neighbor_top = b.get_path_to(prev)
		b.focus_previous = b.get_path_to(prev)
		b.focus_neighbor_bottom = b.get_path_to(next)
		b.focus_next = b.get_path_to(next)
	var key: String = prefer if not prefer.is_empty() else _memory.get(_stage,"")
	var focus: Button = _buttons.get(key)
	if not is_instance_valid(focus) and not _order.is_empty(): focus = _order[0]
	if is_visible_in_tree() and is_instance_valid(focus) and not focus.disabled: focus.grab_focus()

func _choose_origin(k: String) -> void:
	_selected = k
	refresh("origin_"+k)

func _plan_again() -> void:
	_planning = true
	refresh("origin_"+_selected)

func _launch() -> void:
	var entropy := Crypto.new().generate_random_bytes(16)
	if entropy.size() != 16: return
	var run_id := "quarry-" + entropy.hex_encode()
	_send({"kind":"launch","run_id":run_id,"seed":int(entropy.decode_u32(0) & 0x7fffffff),"archetype":_selected,"selection":{},"insured":""})

func _enter(n: Dictionary) -> void:
	var cmd := {"kind":"enter","run_id":_snapshot.run_id,"from":_snapshot.node,"to":n.id}
	if n.role != "evac":
		_send(cmd)
	else:
		_ask(cmd,"Эвакуироваться на подъёмнике? Находки вернутся в лагерь, но этот поход завершится.","Завершить поход","room_"+str(n.id))

func _secure(item: Dictionary) -> void:
	_ask({"kind":"secure","run_id":_snapshot.run_id,"node":_snapshot.node,"choice":item.instance_id},"Закрепить «%s»? Вторая находка останется в карьере." % ITEM.get(item.base_id,item.base_id),"Закрепить находку","item_"+str(item.instance_id))

func _ask(cmd: Dictionary, text: String, label: String, source: String) -> void:
	_confirm = {"cmd":cmd,"text":text,"label":label}
	_confirm_focus = source
	refresh("cancel")

func _cancel() -> void:
	_confirm.clear()
	refresh(_confirm_focus)

func _unhandled_input(ev: InputEvent) -> void:
	if is_visible_in_tree() and not _confirm.is_empty() and ev.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()

func _send(cmd: Dictionary) -> Dictionary:
	if _stamp(_state()) != _stamp(_snapshot):
		_notice = "Состояние изменилось. Проверь обновлённый маршрут."
		refresh()
		return {"ok":false,"error":"stale_view"}
	_confirm.clear()
	var result: Dictionary = _session.call("dispatch",cmd.duplicate(true))
	_notice = "" if result.get("ok",false) else ("Действие не принято: " + str(result.get("error","недоступно")))
	refresh()
	return result

func request_combat() -> void:
	if _snapshot.get("phase") != "battle" or not _requested.is_empty(): return
	if _stamp(_state()) != _stamp(_snapshot):
		refresh()
		return
	_requested = {"run_id":_snapshot.run_id,"node":_snapshot.node,"challenge":_snapshot.challenge,"origin":_snapshot.archetype,"encounter":_snapshot.encounter}
	var ticket := _requested.duplicate(true)
	refresh()
	combat_requested.emit(ticket)

## Arena closed without a terminal recording: viewing the desk does not record a loss.
func cancel_combat(ticket: Dictionary) -> void:
	if _requested.is_empty() or ticket != _requested: return
	_requested.clear()
	refresh("fight")

func submit_battle_replay(ticket: Dictionary, frames: Array) -> Dictionary:
	if _requested.is_empty() or ticket != _requested:
		return {"ok":false,"error":"stale_ticket"}
	_requested.clear()
	return _send({"kind":"battle","run_id":ticket.run_id,"node":ticket.node,"challenge":ticket.challenge,"frames":frames})

# The host may hide the desk behind the arena; returning should not leave
# keyboard/gamepad users with no target, even when a ticket finished offscreen.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and is_visible_in_tree():
		call_deferred("restore_focus")

func restore_focus() -> void:
	if not is_inside_tree() or not is_visible_in_tree(): return
	var chosen: Button = _buttons.get(_memory.get(_stage,""))
	if not is_instance_valid(chosen) or chosen.disabled:
		for button in _order:
			if not button.disabled:
				chosen = button
				break
	if is_instance_valid(chosen) and not chosen.disabled: chosen.grab_focus()

# Godot's default ui_accept/ui_cancel include keyboard but not necessarily A/B.
# Consume only while this desk owns focus; never modify project-wide InputMap.
var _pad_latch := {}
func _input(ev: InputEvent) -> void:
	if not ev is InputEventJoypadButton or ev.button_index not in [JOY_BUTTON_A, JOY_BUTTON_B]: return
	var b: Control = get_viewport().gui_get_focus_owner()
	if not is_visible_in_tree() or not is_instance_valid(b) or not is_ancestor_of(b) or not b is Button:
		_pad_latch.clear()
		return
	get_viewport().set_input_as_handled()
	var id := str(ev.device) + ":" + str(ev.button_index)
	if ev.pressed:
		_pad_latch[id] = [b.get_instance_id(),_epoch]
		return
	if _pad_latch.get(id,[]) != [b.get_instance_id(),_epoch]: return
	_pad_latch.erase(id)
	if ev.button_index == JOY_BUTTON_A and not b.disabled:
		b.pressed.emit()
	elif ev.button_index == JOY_BUTTON_B and not _confirm.is_empty():
		_cancel()
