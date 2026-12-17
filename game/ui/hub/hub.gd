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
const Items := preload("res://core/items/items.gd")
const Catalog := preload("res://core/items/item_catalog.gd")
const Meta := preload("res://core/meta/expedition.gd")
const SLOT := {"relic_1":"Реликвия I", "relic_2":"Реликвия II", "main_hand":"Основная рука", "off_hand":"Вторая рука", "head":"Голова", "body":"Корпус", "hands":"Перчатки", "feet":"Обувь"}
const RULE := {"counterpulse":"Ответный импульс", "trap_fan":"Веер ловушек"}
const ORIGIN := {"counter":"Страж", "trapper":"Ловчий"}
var _session: Object
var _snapshot := {}
var _selected := "counter"
var _stage := ""
var _confirm := {}
var _confirm_focus := ""
var _requested := {}
var _planning := false
var _catalog: Variant
var _bases := {}
var _gear_open := false
var _gear_slot := ""
var _prepared_gear := {}
var _insured := ""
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

func bind_session(coordinator: Object, raw_catalog: Dictionary = {}) -> void:
	_session = coordinator
	var raw: Variant = raw_catalog
	if raw_catalog.is_empty():
		raw = JSON.parse_string(FileAccess.get_file_as_string("res://core/items/catalog_v1.json"))
	var built := Items.prepare_catalog(raw)
	_catalog = built.get("catalog")
	_bases.clear()
	if built.ok:
		for row in raw.bases:
			_bases[row.id] = row.duplicate(true)
	_reset_gear()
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
	l.size.x = maxf(1.0,parent.size.x)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",size)
	parent.add_child(l)
	return l

func _action(id: String, title: String, fn: Callable, accent := false) -> Button:
	var b := Button.new()
	b.text = title
	b.size.x = maxf(1.0,_list.size.x)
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
		_reset_gear()
	_snapshot = s.duplicate(true)
	for child in _layout.get_children():
		_layout.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_order.clear()
	var p: String = s.get("phase","offline")
	if _planning and p == "finished": p = "hub"
	if p == "hub" and _gear_open: p = "gear"
	_stage = ("gear:"+_gear_slot if p == "gear" and not _gear_slot.is_empty() else p) + (":confirm" if not _confirm.is_empty() else "")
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
	var badge: String = {"hub":"00   /   ЛАГЕРЬ","gear":"00   /   КОМПЛЕКТ","choose":"01   /   МАРШРУТ","battle":"02   /   БОЙ","offer":"03   /   МАЯК","finished":"04   /   ИТОГ"}.get(p,"—   /   НЕТ СВЯЗИ")
	_label(mast,badge,13,GOLD).autowrap_mode = TextServer.AUTOWRAP_OFF
	var heading: String = {"hub":"Лагерь экспедиции","gear":"Подготовка к походу","choose":"Выбор пути","battle":"Боевой рубеж","offer":"Находка у маяка","finished":OUTCOME.get(s.get("outcome",""),"Итог похода")}.get(p,"Связь с лагерем")
	if not _confirm.is_empty(): heading = "Подтверждение"
	_label(_layout, heading,34,INK).autowrap_mode = TextServer.AUTOWRAP_OFF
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
	_list.size.x = maxf(1.0,size.x-64)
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
				_label(_list,"Выбери происхождение. В поход можно отправиться налегке или взять трофеи из хранилища.",18,QUIET)
				for k in ORIGIN:
					var desc := "Контрудар после защиты" if k == "counter" else "Контроль дистанции ловушками"
					_action("origin_"+k,("%s   %s  /  %s" % ["●" if _selected == k else "○",ORIGIN[k],desc]),_choose_origin.bind(k),_selected==k)
				if _catalog != null and not s.owned.is_empty():
					_action("gear","Снаряжение  ·  " + (_gear_summary() if not _prepared_gear.is_empty() else "выбрать трофеи"),_open_gear)
				if not _prepared_gear.is_empty():
					_action("launch_geared","Начать с комплектом  ·  " + str(ORIGIN[_selected]),_launch,true)
				_action("launch","Выйти налегке  ·  " + str(ORIGIN[_selected]),_launch.bind(true),true)
			"gear":
				_gear_view(s.owned)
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
	_label(_layout,"↑ ↓  Выбор     ·     Enter / A  Принять     ·     Esc / B  Назад",14,QUIET).autowrap_mode = TextServer.AUTOWRAP_OFF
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

func _reset_gear() -> void:
	_gear_open = false
	_gear_slot = ""
	_prepared_gear.clear()
	_insured = ""

func _item_name(item: Dictionary) -> String:
	return str(ITEM.get(item.base_id,item.base_id))

func _gear_summary() -> String:
	var res := _preview_gear(_snapshot, _prepared_gear, _insured)
	if not res.ok: return _gear_error(res)
	return "%d предм.  ·  настройка %d/%d  ·  страховка: %s" % [_prepared_gear.size(),res.capacity_used,Meta.LIMITS.relic_capacity,"есть" if not _insured.is_empty() else "нет"]

func _gear_error(res: Dictionary) -> String:
	if res.get("error") == "capacity_exceeded":
		return "Требуется %d из %d ед. настройки%s" % [res.required_capacity,Meta.LIMITS.relic_capacity," (+1 за два разных сигнатурных правила)" if res.activation_surcharge else ""]
	return str({"unowned_item":"Предмет больше не доступен в хранилище","wrong_slot":"Предмет не подходит в этот слот","insurance_not_deployed":"Застраховать можно только взятый предмет","duplicate_instance":"Этот предмет уже в комплекте"}.get(res.get("error"),"Комплект не подтверждён"))

func _preview_gear(s: Dictionary, selection: Dictionary, insured: String) -> Dictionary:
	if not insured.is_empty() and not insured in selection.values():
		return {"ok":false,"error":"insurance_not_deployed"}
	return Items.select_loadout_prepared(_catalog,s.get("owned",{}),selection,Meta.LIMITS)

func _compatible(owned: Dictionary, slot: String) -> Array:
	var desired := "relic" if slot in Catalog.RELIC_SLOTS else slot
	var out := []
	for id in owned:
		var item: Variant = owned[id]
		if item is Dictionary and item.get("instance_id") == id and _bases.get(item.get("base_id"),{}).get("slot") == desired:
			out.append(item)
	out.sort_custom(func(a,b): return a.instance_id < b.instance_id if _item_name(a) == _item_name(b) else _item_name(a) < _item_name(b))
	return out

func _open_gear() -> void:
	_gear_open = true
	_notice = ""
	refresh("gear_back")

func _open_slot(slot: String) -> void:
	_gear_slot = slot
	_notice = ""
	refresh("slot_back")

func _leave_gear() -> void:
	_notice = ""
	if not _gear_slot.is_empty():
		var source := "slot_"+_gear_slot
		_gear_slot = ""
		refresh(source)
	else:
		_gear_open = false
		refresh("gear")

func _set_gear(slot: String, item_id: String) -> void:
	var edit := _prepared_gear.duplicate()
	var insured := _insured
	# An occupied slot must be emptied first; no action silently replaces gear.
	if item_id.is_empty():
		if edit.get(slot) == insured: insured = ""
		edit.erase(slot)
	elif not edit.has(slot):
		edit[slot] = item_id
	else:
		return
	var result := _preview_gear(_state(),edit,insured)
	if not item_id.is_empty() and not result.ok:
		_notice = _gear_error(result)
		refresh("equip_"+item_id)
		return
	_prepared_gear = edit
	_insured = insured
	_leave_gear()

func _toggle_insurance(id: String) -> void:
	var target := "" if _insured == id else id
	var result := _preview_gear(_state(),_prepared_gear,target)
	if result.ok: _insured = target
	_notice = "" if result.ok else _gear_error(result)
	refresh("insurance")

func _gear_view(owned: Dictionary) -> void:
	_label(_list,_gear_summary(),17,CYAN)
	if _gear_slot.is_empty():
		_action("gear_back","Назад в лагерь  ·  сохранить выбор до старта",_leave_gear)
		_label(_list,"Две разные сигнатуры: +1 ед. настройки, если обе взяты. Страхуется один взятый предмет от износа.",16,QUIET)
		for slot in Catalog.MAIN_SLOTS + Catalog.RELIC_SLOTS:
			var id: String = _prepared_gear.get(slot,"")
			if id.is_empty() and _compatible(owned,slot).is_empty(): continue
			var item: Dictionary = owned.get(id,{})
			var title := ("Пусто" if id.is_empty() else (_item_name(item) if not item.is_empty() else "Предмет недоступен"))
			if not id.is_empty() and id == _insured: title += "  ·  застраховано"
			_action("slot_"+slot,str(SLOT[slot])+"  /  "+title,_open_slot.bind(slot))
		if not _prepared_gear.is_empty():
			_action("gear_reset","Снять всё и отказаться от страховки",_clear_selection)
		return
	_action("slot_back","Назад к слотам  ·  "+str(SLOT[_gear_slot]),_leave_gear)
	var current: String = _prepared_gear.get(_gear_slot,"")
	if not current.is_empty():
		var title := _item_name(owned[current]) if owned.has(current) else "Предмет недоступен"
		_label(_list,title,21,INK)
		if owned.has(current):
			var insurance := ("Убрать страховку" if _insured == current else ("Застраховать" if _insured.is_empty() else "Перенести страховку на этот предмет"))
			_action("insurance",insurance,_toggle_insurance.bind(current))
		_action("unequip","Освободить слот",_set_gear.bind(_gear_slot,""))
		return
	for item in _compatible(owned,_gear_slot):
		var rules := PackedStringArray()
		for id in item.rule_ids:
			rules.append(str(RULE.get(id,id)))
		var label := "%s   ·   %s
Настройка: %d  ·  %s" % [_item_name(item),item.instance_id.left(6),_bases[item.base_id].capacity,"Нет особого правила" if rules.is_empty() else ", ".join(rules)]
		var selection := _prepared_gear.duplicate()
		selection[_gear_slot] = item.instance_id
		var fit := _preview_gear(_snapshot,selection,_insured)
		if not fit.ok: label += "
"+_gear_error(fit)
		# The callback revalidates with fresh ownership and does not clear an occupied slot.
		_action("equip_"+str(item.instance_id),label,_set_gear.bind(_gear_slot,item.instance_id))

func _clear_selection() -> void:
	_prepared_gear.clear()
	_insured = ""
	_notice = ""
	refresh("gear_back")

func _launch(light := false) -> Dictionary:
	var gear: Dictionary = {} if light else _prepared_gear.duplicate()
	var insurance := "" if light else _insured
	if not light:
		var result := _preview_gear(_state(),gear,insurance)
		if not result.ok:
			_notice = _gear_error(result)
			refresh()
			return result
	var entropy := Crypto.new().generate_random_bytes(16)
	if entropy.size() != 16: return {"ok":false,"error":"entropy"}
	var run_id := "quarry-" + entropy.hex_encode()
	return _send({"kind":"launch","run_id":run_id,"seed":int(entropy.decode_u32(0) & 0x7fffffff),"archetype":_selected,"selection":gear,"insured":insurance})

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
	if is_visible_in_tree() and (not _confirm.is_empty() or _gear_open) and ev.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()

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
	elif ev.button_index == JOY_BUTTON_B:
		_go_back()

func _go_back() -> void:
	if not _confirm.is_empty(): _cancel()
	elif _gear_open: _leave_gear()
