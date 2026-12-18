extends Control
## Passive expedition desk. Caller owns the session and the combat scene.
signal combat_requested(ticket: Dictionary)
signal practice_requested(lesson: String)
signal crossing_requested(ticket: Dictionary, seat: int)
const QuarrySkin := preload("res://ui/quarry/skin.gd")
const Folio := preload("res://ui/quarry/folio.gd")
const ResumeNotice := preload("res://ui/quarry/battle_resume_notice.gd")
const STONE := QuarrySkin.BG
const PANEL := QuarrySkin.PLATE
const INK := QuarrySkin.INK
const QUIET := QuarrySkin.SOFT
const GOLD := QuarrySkin.AMBER
const CYAN := QuarrySkin.ICE
const ROOM := {"landing":"Лагерь", "floodgate":"Затвор", "gallery":"Галерея", "gantry":"Мостки", "beacon":"Маяк", "gate":"Ворота", "spillway":"Водосброс", "breach":"Разлом", "lift":"Подъёмник"}
const RISK := {"rush":"Натиск", "shield":"Щитоносец", "crossfire":"Перекрёстный огонь", "ward_and_runner":"Сигнальщик", "paired_guard":"Парный дозор", "warden":"Страж разлома", "sweep":"Удар волны", "none":"Без боя"}
const OUTCOME := {"evacuated":"Эвакуация завершена", "dead":"Поход прерван", "boss_victory":"Разлом закрыт"}
const ITEM := {"echo_seal":"Печать эха", "angle_lens":"Угловая линза", "wayfarer_token":"Жетон путника", "trail_staff":"Путевой посох"}
const Items := preload("res://core/items/items.gd")
const Catalog := preload("res://core/items/item_catalog.gd")
const Meta := preload("res://core/meta/expedition.gd")
const SignaturePolicy := preload("res://core/expedition/signature_policy.gd")
const WorldGraph := preload("res://core/world/expedition_graph.gd")
const SLOT := {"relic_1":"Реликвия I", "relic_2":"Реликвия II", "main_hand":"Основная рука", "off_hand":"Вторая рука", "head":"Голова", "body":"Корпус", "hands":"Перчатки", "feet":"Обувь"}
const ORIGIN := {"counter":"Страж", "trapper":"Ловчий"}
var practice_lessons_available := false
var campaign_crossing_available := false
var visual_effects: Object # Provided by the host; independent of the save and coordinator.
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
var _selected_threat := 0
var _epoch := 0
var _memory := {}
var _buttons := {}
var _order: Array[Button] = []
var _layout: VBoxContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _alert: Label
var _notice := ""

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
		margin.add_theme_constant_override("margin_" + side, 16)
	_layout = VBoxContainer.new()
	_layout.add_theme_constant_override("separation", 6)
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
	QuarrySkin.button(b,accent)
	var symbol:=Folio.action_icon(id)
	if not symbol.is_empty():
		b.icon=QuarrySkin.icon(symbol)
		b.add_theme_constant_override("icon_max_width",24)
		b.add_theme_constant_override("h_separation",10)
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
	if _gear_open and p in ["hub","finished"]: p = "gear"
	_stage = ("gear:"+_gear_slot if p == "gear" and not _gear_slot.is_empty() else p) + (":confirm" if not _confirm.is_empty() else "")
	var mast := HBoxContainer.new()
	mast.add_theme_constant_override("separation",12)
	_layout.add_child(mast)
	mast.add_child(QuarrySkin.glyph("camp",24))
	var imprint := _label(mast,"КАРЬЕР РАЗЛОМОВ    /    ЭКСПЕДИЦИЯ",14,CYAN)
	imprint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	imprint.autowrap_mode = TextServer.AUTOWRAP_OFF
	var badge: String = {"hub":"00   /   ЛАГЕРЬ","gear":"00   /   КОМПЛЕКТ","choose":"01   /   МАРШРУТ","battle":"02   /   БОЙ","crossing":"02   /   СБРОС","offer":"03   /   МАЯК","finished":"04   /   ИТОГ"}.get(p,"—   /   НЕТ СВЯЗИ")
	_label(mast,badge,13,GOLD).autowrap_mode = TextServer.AUTOWRAP_OFF
	var heading: String = {"hub":"Лагерь экспедиции","gear":"Подготовка к походу","choose":"Выбор пути","battle":"Боевой рубеж","crossing":"Водная переправа","offer":"Находка у маяка","finished":OUTCOME.get(s.get("outcome",""),"Итог похода")}.get(p,"Связь с лагерем")
	if not _confirm.is_empty(): heading = "Подтверждение"
	_label(_layout, heading,30,INK).autowrap_mode = TextServer.AUTOWRAP_OFF
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 2
	rule.color = QuarrySkin.EDGE
	_layout.add_child(rule)
	var spread:=HBoxContainer.new()
	spread.size_flags_vertical=Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation",16)
	_layout.add_child(spread)
	var receipt:=_beacon_cue(s,p)
	var role:=""
	if receipt.is_empty() and _confirm.is_empty() and ((p=="choose" and s.node=="landing") \
			or (p=="battle" and s.node in ["floodgate","gallery","gantry"])):
		role=s.get("archetype","")
	var settled_outcome:String=s.get("outcome","") if s.get("ok",false) and s.get("phase")=="finished" and p=="finished" else ""
	var heart_trophy:=_campaign_heart_trophy(s,p)
	spread.add_child(Folio.banner(p,not _confirm.is_empty(),receipt.get("name",""),role,settled_outcome,heart_trophy))
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	spread.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size.x = maxf(1.0,size.x-204)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation",5)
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
				_show_threat()
				_show_launch_actions(s)
				if practice_lessons_available:
					_action("fan_practice","Полигон  ·  Мина-веер",func(): practice_requested.emit("fan_practice"))
					_action("early_response_practice","Полигон  ·  Ранний ответ",func(): practice_requested.emit("early_response_practice"))
					var q:=_action("quiet_excavation_practice","Полигон · Тихая выемка · без наград",func(): practice_requested.emit("quiet_excavation_practice"))
					q.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
					q.tooltip_text="Тренировка без наград. Сохранение не меняется."
				if is_instance_valid(visual_effects):
					var effects:=_action("visual_effects",visual_effects.caption(),_toggle_visual_effects)
					effects.tooltip_text=visual_effects.hint()
				if practice_lessons_available:
					var spill:=_action("spillway_practice","Полигон · Сброс · без наград",func(): practice_requested.emit("spillway_practice"))
					spill.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
					spill.tooltip_text="Тренировка без наград. Сохранение не меняется."
			"gear":
				_gear_view(s.owned)
			"choose":
				_show_landing_note(s)
				var first_route:=_first_route_guide(s)
				if not first_route.is_empty():_show_first_route_guide(first_route)
				if s.get("threat",0) == 1:
					_label(_list,"Угроза 1: Страж разлома меняет порядок атак. Остальной маршрут без усиления.",17,GOLD)
				_label(_list,"Сейчас: %s. Указатели описывают следующий зал." % ROOM.get(s.node,s.node),18,QUIET)
				var pending_names := _pending_trophy_names(s)
				if not pending_names.is_empty():
					var possible := _next_pending_trophy_rule(s.pending.values()[0]) if pending_names.size()==1 else ""
					_show_pending_trophies(pending_names,possible)
				for n in s.choices:
					var title := "%s    /    %s" % [ROOM.get(n.id,n.id),RISK.get(n.pressure,n.pressure)]
					var hint := str(n.hint)
					if not first_route.is_empty():
						title="%s    /    Первый бой" % ROOM[n.id]
						hint="После победы — Маяк."
					if campaign_crossing_available and n.id=="spillway":
						title="Сброс  ·  Водная переправа"
						hint="Перейдите по воде к Разлому. На переправе нет трофея."
					if n.role == "evac":
						title += "    ·    Эвакуация"
						if not pending_names.is_empty() and n.id=="lift" and n.pressure=="none" and n.get("response")=="extract":
							hint="Сохранит незакреплённое. Поход завершится."
					_action("room_"+str(n.id),title+"\n"+hint,_enter.bind(n.duplicate(true)))
			"battle":
				_label(_list,"%s  /  %s" % [ROOM.get(s.node,s.node), ORIGIN.get(s.archetype,s.archetype)],22,INK)
				if s.get("last_battle") == "draw":
					_label(_list,"Ничья. Рубеж удержан противником: нужен новый бой.",17,QUIET)
				_label(_list,"Бой проходит на арене; результат определяется записью действий.",17,QUIET)
				var resume := _action("fight","Продолжить бой" if s.get("battle_resumable",false) else "Перейти на арену",request_combat,true)
				if not _requested.is_empty():
					resume.text = "Арена открыта"
					resume.disabled = true
				var control_hint:=_battle_control_line(s.get("ticket",{}))
				if not control_hint.is_empty():_label(_list,control_hint,17,CYAN)
			"crossing":
				_show_campaign_crossing(s)
			"offer":
				_label(_list,"Выбери один трофей: он сохранится даже при гибели. Второй останется в карьере.",19,QUIET)
				for item in s.offers:
					var row: String=str(ITEM.get(item.base_id,item.base_id))
					var tip:=Folio.trait_line(item,_bases.get(item.base_id,{}))+"\n"+_offer_compare(item,s)
					var effect:=Folio.Signature.item_text(item,s.get("archetype",""))
					if not effect.is_empty():tip+="\n"+effect
					var choice:=_action("item_"+str(item.instance_id),row+"\n"+tip,_secure.bind(item.duplicate(true)))
					choice.tooltip_text=row+"\n"+tip
			"finished":
				var descriptions := {"evacuated":"Подъёмник вывез находки. Контракт на разлом не закрыт.","dead":"Эвакуации не было. Закреплённые находки остались в лагере.","boss_victory":"Страж побеждён, контракт закрыт."}
				if s.outcome=="evacuated" and receipt.get("none_evacuated",false):
					descriptions.evacuated="Поход завершён. Контракт на разлом не закрыт."
				var result: String = "Сердце шлюза повержено, контракт закрыт." if not heart_trophy.is_empty() else descriptions.get(s.outcome,"Поход завершён.")
				_label(_list,result,21,INK)
				_label(_list,"В хранилище: %d   ·   Место: %s" % [s.owned.size(),ROOM.get(s.node,s.node)],17,QUIET)
				var stake:=_gate_settlement_text(s)
				if not stake.is_empty():_label(_list,stake,15,QUIET).name="GateSettlementReceipt"
				_action("camp","Вернуться в лагерь",_plan_again,true)
				var echo_id := _ordinary_echo_id(s)
				if not echo_id.is_empty():
					var trophy := _label(_list,"Печать эха · в хранилище",18,CYAN)
					trophy.name = "OrdinaryEchoTrophy"
					var tradeoff := _label(_list,"У Стража с экипированной Печатью контрудар после парирования достаёт дальше перед собой, но больше не задевает цели сбоку. Обычный удар не меняется.",16,QUIET)
					tradeoff.name = "OrdinaryEchoTradeoff"
					_action("heart_gear","Открыть снаряжение",_open_echo_gear.bind(echo_id))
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

# Presentation hooks for the explicitly configured private desk. Ordinary
# Hub launch actions, order, and navigation are otherwise unmodified.
func _show_launch_actions(_s:Dictionary) -> void:
	if not _prepared_gear.is_empty():
		_action("launch_geared","Начать с комплектом  ·  угроза %d  ·  %s" % [_selected_threat,ORIGIN[_selected]],_launch,true)
	_action("launch","Выйти налегке  ·  угроза 0  ·  " + str(ORIGIN[_selected]),_launch.bind(true),true)

# The ordinary first two approach nodes use the same fixture opponent.
# Confirm the current launch and graph; do not treat ambient route flavour
# as a mechanic, or show advice for an undeployed signature/advanced skill.
func _first_route_guide(s:Dictionary)->String:
	if not get_meta("ordinary_echo_result",false) or not _confirm.is_empty() \
			or typeof(s.get("ok"))!=TYPE_BOOL or not s.ok or s.get("phase")!="choose" \
			or s.get("node")!="landing" or s.get("adapter")!="sluice_duel_elite_v1" \
			or not s.get("seed") is int or not s.get("run_id") is String or s.run_id.is_empty() \
			or typeof(s.get("threat"))!=TYPE_INT or s.threat!=0:
		return ""
	var role:Variant=s.get("archetype")
	var owner:Variant=get_meta("ordinary_loadout_owner")
	var receipts:Variant=s.get("receipts")
	var kit:Variant=s.get("loadout")
	if role not in ["counter","trapper"] or not owner is String or owner.is_empty() \
			or not receipts is Array or receipts.size()!=1 or not kit is Dictionary:
		return ""
	if not _stake_receipt(receipts[0],s.run_id,"launch") or receipts[0].profile_id!=owner \
			or receipts[0].profile_rev!=1 or receipts[0].run_rev!=1 \
			or not SignaturePolicy._typed_equal(receipts[0].outcome.get("rating"),0) \
			or not SignaturePolicy._typed_equal(kit.get("rating"),0) or kit.get("equipped")!={} \
			or kit.get("rule_ids")!=[] or s.get("ticket")!={} or s.get("pending")!={} or s.get("owned")!={}:
		return ""
	if not SignaturePolicy._typed_equal(s,_state()):return ""
	var graph:=WorldGraph.for_run(s.run_id,s.seed)
	var options:=WorldGraph.preview(graph,"landing")
	if options.size()!=2 or not SignaturePolicy._typed_equal(s.get("choices"),options):return ""
	for n:Dictionary in options:
		if n.role!="approach" or n.id not in WorldGraph.INGRESS or graph.nodes[n.id].next!=["beacon"]:
			return ""
	return role

func _show_first_route_guide(role:String)->void:
	var panel:=QuarrySkin.box(QuarrySkin.DEEP,QuarrySkin.EDGE,9,7)
	panel.name="FirstRouteGuide"
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_list.add_child(panel)
	var words:=VBoxContainer.new()
	words.mouse_filter=Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation",3)
	panel.add_child(words)
	_label(words,"Оба входа ведут к Маяку",18,CYAN).name="FirstRouteDestination"
	_label(words,"Сначала — бой с одним противником. Выбор входа меняет зал.",16,QUIET).name="FirstRouteMeaning"
	var tip:="Страж: нажми Q / X перед самым ударом. После парирования быстро ответь F / A вблизи." \
		if role=="counter" else "Ловчий: заранее поставь мину E / Y на пути врага. Она сработает, когда враг войдёт в уже взведённую зону."
	_label(words,tip,16,INK).name="FirstRouteMove"

func _show_landing_note(s:Dictionary) -> void:
	var rows:=_committed_landing_kit(s)
	if rows.is_empty():return
	_label(_list,"В комплекте этого вылета",18,CYAN).name="LandingCommittedKit"
	for row:Dictionary in rows:
		_add_landing_kit_row(row)

func _add_landing_kit_row(row:Dictionary)->Label:
	var l:=_label(_list,"%s · %s · %s" % [SLOT[row.slot],row.title,row.short_uid],16,QUIET)
	l.name="LandingEquipped_"+row.slot
	# Tooltip is available to the pointer without adding a keyboard/pad stop.
	l.mouse_filter=Control.MOUSE_FILTER_PASS
	l.focus_mode=Control.FOCUS_NONE
	l.tooltip_text=row.uid
	return l

func _landing_item_uid(id:String,owned:Dictionary)->String:
	var short_id:=id.left(8)
	for other:Variant in owned:
		if other is String and other!=id and other.begins_with(short_id):
			return id
	return short_id

# Presentation of the loaded, committed run. Never infer effects from an
# item's name or a draft, and never write inventory or launch from this note.
func _committed_landing_kit(s:Dictionary)->Array[Dictionary]:
	if not get_meta("ordinary_echo_result",false) or _catalog==null or not _confirm.is_empty() \
			or typeof(s.get("ok"))!=TYPE_BOOL or not s.ok or s.get("phase")!="choose" \
			or s.get("node")!="landing" or s.get("adapter")!="sluice_duel_elite_v1":return []
	var owner:Variant=get_meta("ordinary_loadout_owner","")
	if not owner is String or owner.is_empty():return []
	# Coordinator.view() returns the current admitted state in memory.
	# Detached or stale rows must match it exactly, including receipt ID,
	# revisions, inventory and the lack of a battle ticket. No new disk read.
	if not SignaturePolicy._typed_equal(s,_state()):return []
	var run:Variant=s.get("run_id")
	var receipts:Variant=s.get("receipts")
	var kit:Variant=s.get("loadout")
	var owned:Variant=s.get("owned")
	var pending:Variant=s.get("pending")
	var ticket:Variant=s.get("ticket")
	if not run is String or run.is_empty() or not receipts is Array or receipts.size()!=1 \
			or not kit is Dictionary or not owned is Dictionary or not pending is Dictionary \
			or not pending.is_empty() or not ticket is Dictionary or not ticket.is_empty():return []
	var receipt:Variant=receipts[0]
	if not _stake_receipt(receipt,run,"launch") or receipt.profile_id!=owner or receipt.outcome.size()!=2 \
			or not receipt.outcome.get("risk") is Dictionary or not receipt.outcome.get("rating") is int \
			or not kit.get("rating") is int or receipt.outcome.rating!=kit.rating:return []
	var eq:Variant=kit.get("equipped")
	if not eq is Dictionary or eq.is_empty() or eq.size()>SLOT.size():return []
	var rows:Array[Dictionary]=[]
	var seen:Dictionary={}
	for slot:String in Catalog.MAIN_SLOTS+Catalog.RELIC_SLOTS:
		if not eq.has(slot):continue
		var deployed:Variant=eq[slot]
		if not deployed is Dictionary:return []
		var id:Variant=deployed.get("instance_id")
		var item:=_stake_owned(owned,id)
		if item.is_empty() or seen.has(id) or item!=deployed \
				or not Items.check_instance_prepared(_catalog,deployed).ok:return []
		var expected_slot:="relic" if slot in Catalog.RELIC_SLOTS else slot
		if _bases.get(item.base_id,{}).get("slot")!=expected_slot:return []
		seen[id]=true
		rows.append({"slot":slot,"title":_item_name(item),"uid":id,"short_uid":_landing_item_uid(id,owned)})
	return rows if rows.size()==eq.size() else []

## Display only the companion in the route's issued ticket, never an item preview.
static func _battle_control_line(ticket:Variant)->String:
	if not ticket is Dictionary:return ""
	var earned:Variant=ticket.get("ward_study")
	if not earned is Dictionary:return ""
	match earned.get("skill"):
		"false_trail":return "В этом бою: Ложный след [G / RB]"
		"ward_post":return "В этом бою: Заслон [G / RB]"
	return ""

func _toggle_visual_effects() -> void:
	if is_instance_valid(visual_effects):
		visual_effects.toggle()
		refresh("visual_effects")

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
	_selected_threat = 0

func _threat_preview() -> Dictionary:
	if not is_instance_valid(_session) or not _session.has_method("threat_preview"): return {}
	var preview: Dictionary = _session.call("threat_preview",_prepared_gear.duplicate())
	return preview if preview.get("ok",false) else {}

func _show_threat() -> void:
	var preview := _threat_preview()
	if not preview.is_empty() and preview.allowed:
		_action("threat_toggle","Угроза %d  ·  переключить на %d" % [_selected_threat,1-_selected_threat],_toggle_threat,_selected_threat==1)
		_label(_list,"Угроза 1 добровольна: Страж начинает с дорожки Жнеца и возвращается к ней после наскока. Здоровье и урон не повышаются.",16,QUIET)
		return
	_selected_threat = 0
	var reason: String = preview.get("capability",{}).get("voluntary",{}).get("reason","")
	var locked := "Угроза 1 недоступна для выбранного комплекта."
	if reason == "first_contract_not_cleared":
		locked = "Угроза 1 закрыта: победи Стража и закрой первый разлом."
	elif reason == "equipped_rating_too_low":
		locked = "Угроза 1 закрыта: рейтинг выбранного снаряжения %d, нужно не менее %d." % [preview.gear.rating,preview.capability.voluntary.min_rating]
	var label := _label(_list,"Угроза 0 — базовая. " + locked,16,QUIET)
	label.name = "ThreatAvailability"

func _toggle_threat() -> void:
	if not _threat_preview().get("allowed",false):
		return
	_selected_threat = 1-_selected_threat
	refresh("threat_toggle")

# Display only unattached finds from the currently confirmed route snapshot.
# This panel does not preview, award, or alter either Meta outcome.
func _pending_trophy_names(s: Dictionary) -> PackedStringArray:
	if s.get("phase")!="choose" or not s.get("pending") is Dictionary or not s.get("owned") is Dictionary:
		return PackedStringArray()
	var protected: Dictionary = {}
	var loadout: Variant = s.get("loadout")
	if loadout is Dictionary and loadout.get("equipped") is Dictionary:
		for item: Variant in loadout.equipped.values():
			if item is Dictionary and item.get("instance_id") is String: protected[item.instance_id]=true
	var names := PackedStringArray()
	var several: bool = s.pending.size()>1
	for id: Variant in s.pending:
		var item: Variant = s.pending[id]
		if not id is String or id.length()!=64 or not item is Dictionary or not item.get("instance_id") is String \
				or item.instance_id!=id or not item.get("base_id") is String or item.base_id.is_empty() \
				or s.owned.has(id) or protected.has(id) or (s.get("wear") is Dictionary and s.wear.has(id)):
			return PackedStringArray()
		var title := _item_name(item)
		names.append("%s (%s)" % [title,id.left(6)] if several else title)
	names.sort()
	return names

func _next_pending_trophy_rule(item: Dictionary) -> String:
	if item.get("base_id")!="angle_lens" or _bases.get(item.base_id,{}).get("slot")!="relic" \
			or not item.get("rule_ids") is Array or item.rule_ids!=["trap_fan"] \
			or _catalog==null or not Items.check_instance_prepared(_catalog,item).ok:return ""
	var known:Dictionary=Folio.Signature.DISPLAY["trap_fan"]
	return "В следующем походе: «%s» у Ловчего, если вынести и экипировать." % known.title

func _show_pending_trophies(names: PackedStringArray, possible: String) -> void:
	var panel := QuarrySkin.box(QuarrySkin.DEEP,QuarrySkin.EDGE,9,5)
	panel.name = "PendingTrophyCue"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",8)
	panel.add_child(row)
	var icon := QuarrySkin.glyph("relic",21)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation",1)
	row.add_child(words)
	var title := QuarrySkin.label(" / ".join(names)+"  ·  не закреплено",16,INK)
	title.name = "PendingTrophySummary"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(title)
	var risk := QuarrySkin.label("При гибели находка потеряется." if names.size()==1 else "При гибели эти находки потеряются.",14,GOLD)
	risk.name = "PendingTrophyRisk"
	risk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(risk)
	if not possible.is_empty():
		var hint:=QuarrySkin.label(possible,14,QUIET)
		hint.name="PendingTrophyPossibleRule"
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		words.add_child(hint)

func _item_name(item: Dictionary) -> String:
	return str(ITEM.get(item.base_id,item.base_id))

func _stake_hex(v:Variant)->bool:
	if not v is String or v.length()!=64:return false
	for c in v:
		if "0123456789abcdef".find(c)<0:return false
	return true

func _stake_receipt(v:Variant,run:String,kind:String)->bool:
	return v is Dictionary and v.size()==7 and v.has_all(["op_id","kind","profile_id","run_id","profile_rev","run_rev","outcome"]) \
		and v.run_id==run and v.kind==kind and v.profile_id is String and not v.profile_id.is_empty() \
		and v.op_id is String and v.op_id.begins_with("rt_") and _stake_hex(v.op_id.substr(3)) \
		and v.profile_rev is int and v.profile_rev>=0 and v.run_rev is int and v.run_rev>0 and v.outcome is Dictionary

func _stake_owned(owned:Dictionary,id:Variant)->Dictionary:
	if not _stake_hex(id):return {}
	var item:Variant=owned.get(id)
	if not item is Dictionary or item.get("instance_id")!=id or not ITEM.has(item.get("base_id")):return {}
	return item

func _gate_settlement_text(s:Dictionary)->String:
	if not get_meta("ordinary_echo_result",false) or not _confirm.is_empty() or typeof(s.get("ok"))!=TYPE_BOOL \
			or not s.ok or s.get("phase")!="finished" or s.get("adapter")!="sluice_duel_elite_v1":return ""
	var plan:Array={"evacuated":["lift","victory",1,"evacuate"],"dead":["breach","death",1,"die"], \
		"boss_victory":["breach","victory",2,"evacuate"]}.get(s.get("outcome"),[])
	if plan.is_empty() or s.get("node")!=plan[0] or s.get("last_battle")!=plan[1]:return ""
	var run:Variant=s.get("run_id")
	var rs:Variant=s.get("receipts")
	var owned:Variant=s.get("owned")
	var pending:Variant=s.get("pending")
	var repair:Variant=s.get("repair")
	var wins:Variant=s.get("contract_wins")
	if not run is String or run.is_empty() or not rs is Array or rs.size()!=plan[2] \
			or not owned is Dictionary or not pending is Dictionary or not pending.is_empty() \
			or not repair is Dictionary or not repair.get("profile_revision") is int or not wins is Dictionary:return ""
	var r:Variant=rs[-1]
	if not _stake_receipt(r,run,plan[3]) or r.profile_rev!=repair.profile_revision:return ""
	var o:Dictionary=r.outcome
	if o.size()!=4 or not o.has_all(["secured_now","lost","landmark_choice","wear"]) \
			or not o.secured_now is Array or not o.lost is Array or not o.wear is Dictionary:return ""
	var beacon:=_stake_owned(owned,o.landmark_choice)
	if beacon.is_empty() or beacon.get("run_id")!=run or beacon.get("drop_id") not in ["w1_landmark_a","w1_landmark_b"]:return ""
	if s.outcome=="dead":
		if wins.has(run) or not o.secured_now.is_empty() or o.lost.size()!=1 or not _stake_hex(o.lost[0]) or owned.has(o.lost[0]):return ""
		var result:="Потеряно незакреплённых трофеев: 1."
		var w:Dictionary=o.wear
		if w.is_empty():return result
		if w.size()!=4 or not w.has_all(["instance_id","affix_id","from","to"]) or not w.affix_id is String \
				or not w.from is int or not w.to is int or w.to<0 or w.from!=w.to+1:return ""
		var item:=_stake_owned(owned,w.instance_id)
		var all_wear:Variant=s.get("wear")
		var loadout:Variant=s.get("loadout")
		if item.is_empty() or not all_wear is Dictionary or all_wear.get(w.instance_id)!=w \
				or not loadout is Dictionary or not loadout.get("equipped") is Dictionary or not item.get("explicit_rolls") is Array:return ""
		if not loadout.equipped.values().any(func(x:Variant)->bool:return x is Dictionary and x.get("instance_id")==w.instance_id):return ""
		var axis:=""
		for roll:Variant in item.explicit_rolls:
			if roll is Dictionary and roll.get("affix_id")==w.affix_id and roll.get("value") is int and roll.value==w.from:
				if not axis.is_empty():return ""
				axis=Folio.AXES.get(roll.get("axis"),"")
		if axis.is_empty():return ""
		return result+"\nИзнос: %s · %s — %s %d → %d."%[_item_name(item),str(w.instance_id).left(6),axis,w.from,w.to]
	if not o.lost.is_empty() or not o.wear.is_empty() or o.secured_now.size()!=plan[2]:return ""
	var by_drop:={}
	for id:Variant in o.secured_now:
		var item:=_stake_owned(owned,id)
		if item.is_empty() or item.get("run_id")!=run or item.get("drop_id") not in ["w1_gate","w1_breach"] or by_drop.has(item.drop_id):return ""
		by_drop[item.drop_id]=item
	if not by_drop.has("w1_gate"):return ""
	if s.outcome=="evacuated":
		return ("С Ворот в хранилище: %s."%_item_name(by_drop.w1_gate)) if not wins.has(run) else ""
	if wins.get(run)!="close_sluice" or not by_drop.has("w1_breach"):return ""
	var found:Variant=rs[0]
	if not _stake_receipt(found,run,"found") or found.profile_id!=r.profile_id or found.op_id==r.op_id \
			or found.run_rev+1!=r.run_rev or found.profile_rev+1!=r.profile_rev or found.outcome.size()!=1 \
			or found.outcome.get("pending")!=by_drop.w1_breach.instance_id:return ""
	return "В хранилище: с Ворот — %s; из Разлома — %s."%[_item_name(by_drop.w1_gate),_item_name(by_drop.w1_breach)]

# A cold view proves the trophy, not which historical boss reducer ran.
func _ordinary_echo_id(s: Dictionary) -> String:
	if not get_meta("ordinary_echo_result",false) or _catalog == null or not _confirm.is_empty() \
			or typeof(s.get("ok"))!=TYPE_BOOL or not s.ok or s.get("phase")!="finished" \
			or s.get("outcome")!="boss_victory" or s.get("last_battle")!="victory" or s.get("node")!="breach":
		return ""
	var run:Variant=s.get("run_id")
	var wins:Variant=s.get("contract_wins")
	var receipts:Variant=s.get("receipts")
	var pending:Variant=s.get("pending")
	var owned:Variant=s.get("owned")
	if not run is String or run.is_empty() or not wins is Dictionary or wins.get(run)!="close_sluice" \
			or not receipts is Array or receipts.size()!=2 or not pending is Dictionary or not pending.is_empty() or not owned is Dictionary:
		return ""
	var found:Variant=receipts[0]
	var saved:Variant=receipts[1]
	if not found is Dictionary or not saved is Dictionary or found.get("run_id")!=run or saved.get("run_id")!=run \
			or found.get("kind")!="found" or saved.get("kind")!="evacuate" \
			or not found.get("outcome") is Dictionary or not saved.get("outcome") is Dictionary:
		return ""
	var id:Variant=found.outcome.get("pending")
	var secure:Variant=saved.outcome.get("secured_now")
	if not id is String or id.is_empty() or not secure is Array or secure.count(id)!=1:return ""
	var item:Variant=owned.get(id)
	if not item is Dictionary or item.get("instance_id")!=id or item.get("run_id")!=run \
			or item.get("run_seed")!=s.get("seed") or item.get("drop_id")!="w1_breach" \
			or item.get("base_id")!="echo_seal" or item.get("rule_ids")!=["counterpulse"] \
			or not Items.check_instance_prepared(_catalog,item).ok:return ""
	return id

func _open_echo_gear(id:String)->void:
	var s:=_state()
	if _stage!="finished" or _stamp(s)!=_stamp(_snapshot) or _ordinary_echo_id(s)!=id:
		refresh()
		return
	_open_gear()

# Labels one confirmed trophy without awarding or moving any item.
func _campaign_heart_trophy(s:Dictionary,visible_phase:String)->String:
	if not get_meta("campaign_heart_trophy",false) or visible_phase!="finished" or not _confirm.is_empty():
		return ""
	if not s.get("ok",false) or s.get("phase")!="finished" or s.get("outcome")!="boss_victory" or s.get("node")!="breach":
		return ""
	var run:Variant=s.get("run_id")
	var receipts:Variant=s.get("receipts")
	var owned:Variant=s.get("owned")
	var pending:Variant=s.get("pending")
	if not run is String or run.is_empty() or not receipts is Array or receipts.size()!=2 or not owned is Dictionary or not pending is Dictionary:
		return ""
	var found:Variant=receipts[0]
	var evacuated:Variant=receipts[1]
	if not found is Dictionary or not evacuated is Dictionary or found.get("run_id")!=run or evacuated.get("run_id")!=run:
		return ""
	if found.get("kind")!="found" or evacuated.get("kind")!="evacuate" or not found.get("outcome") is Dictionary or not evacuated.get("outcome") is Dictionary:
		return ""
	var id:Variant=found.outcome.get("pending")
	var secured:Variant=evacuated.outcome.get("secured_now")
	if not id is String or id.is_empty() or not secured is Array or secured.count(id)!=1 or pending.has(id):
		return ""
	var item:Variant=owned.get(id)
	if not item is Dictionary or item.get("instance_id")!=id or item.get("run_id")!=run or not ITEM.has(item.get("base_id")):
		return ""
	return _item_name(item)

# This is a label for one admission receipt, not a second source of
# truth for inventory, rewards or equipment. The UI never grants an item.
func _beacon_cue(s:Dictionary,visible_phase:String)->Dictionary:
	if not s.get("run_id") is String or s.run_id.is_empty() or not s.get("receipts") is Array \
			or not s.get("owned") is Dictionary or not s.get("pending") is Dictionary:
		return {}
	var phase:String=s.get("phase","")
	var branch:=""
	if phase=="choose" and s.get("node")=="beacon" and visible_phase=="choose":
		branch="landmark"
	elif phase=="finished" and visible_phase in ["finished","hub","gear"]:
		if s.get("outcome") in ["evacuated","boss_victory"]: branch="evacuate"
		elif s.get("outcome")=="dead": branch="die"
	if branch.is_empty(): return {}
	var found:Dictionary={}
	for receipt:Variant in s.receipts:
		if not receipt is Dictionary or receipt.get("run_id")!=s.run_id or receipt.get("kind")!=branch \
				or not receipt.get("outcome") is Dictionary:
			continue
		var outcome:Dictionary=receipt.outcome
		var id:Variant=outcome.get("secured" if branch=="landmark" else "landmark_choice")
		if not id is String or id.is_empty() or s.pending.has(id): return {}
		var owned:Variant=s.owned.get(id)
		if not owned is Dictionary or owned.get("instance_id")!=id or not ITEM.has(owned.get("base_id")): return {}
		if not found.is_empty(): return {} # ambiguous receipt, not a claim
		found={"name":_item_name(owned),"none_evacuated":branch=="evacuate" and outcome.get("secured_now") is Array \
			and outcome.secured_now.is_empty()}
	return found

# Compare against the authenticated deployed kit, never arbitrary stash contents.
# Relics can occupy either slot; neither comparison is silently substituted.
func _offer_compare(item: Dictionary, s: Dictionary) -> String:
	var desired: String=_bases.get(item.get("base_id",""),{}).get("slot","")
	if desired.is_empty(): return "Свойства недоступны"
	var eq: Dictionary=s.get("loadout",{}).get("equipped",{})
	var slots: Array=Catalog.RELIC_SLOTS if desired=="relic" else [desired]
	var rows:=PackedStringArray()
	var had_item:=false
	for slot in slots:
		var current: Variant=eq.get(slot)
		if current is Dictionary and not current.is_empty():
			had_item=true
			var rolls: Variant=s.get("loadout",{}).get("effective_rolls",{}).get(current.instance_id)
			rows.append(Folio.compare(item,Folio.effective_item(current,rolls),str(SLOT[slot])))
	if not had_item:
		rows.append(Folio.compare(item,{},("Реликвия" if desired=="relic" else str(SLOT.get(desired,desired)))))
	return "\n".join(rows)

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
		refresh("heart_gear" if _gear_returns_to_result() else "gear")

func _gear_returns_to_result() -> bool:
	return not _planning and _snapshot.get("phase") == "finished"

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

func _repair_wear(s:Dictionary,id:String)->Dictionary:
	var item: Variant=s.get("owned",{}).get(id)
	var wear: Variant=s.get("wear",{}).get(id)
	if s.get("phase")!="finished" or not item is Dictionary or item.instance_id!=id or not wear is Dictionary \
			or _bases.get(item.base_id,{}).get("slot")!="relic":
		return {}
	return wear

func _request_repair(id:String) -> void:
	var s:=_snapshot
	var wear:=_repair_wear(s,id)
	var status:Dictionary=s.get("repair",{})
	if not _gear_open or not _gear_slot.is_empty() or wear.is_empty() or status.get("charges",0)<1 \
			or not status.get("profile_revision") is int:
		return
	var item:Dictionary=s.owned[id]
	var title:="%s · %s"%[_item_name(item),id.left(6)]
	var axis:="Свойство"
	for roll:Dictionary in item.explicit_rolls:
		if roll.affix_id==wear.affix_id:
			axis=Folio.AXES.get(roll.axis,"Свойство")
			break
	_ask({"kind":"repair","run_id":s.run_id,"expected_profile_revision":status.profile_revision,"instance_id":id},
		"Починить «%s»? %s: %d → %d. Будет потрачен 1 заряд ремонта."%[title,axis,wear.to,wear.from],
		"Починить · 1 заряд","repair_"+id)

func _repair_list(owned:Dictionary)->void:
	var status:Dictionary=_snapshot.get("repair",{})
	if status.is_empty(): return
	var worn:Array=[]
	for id:String in owned:
		if not _repair_wear(_snapshot,id).is_empty(): worn.append(id)
	if worn.is_empty(): return
	worn.sort()
	_label(_list,"Ремонт реликвий  ·  зарядов: %d"%status.charges,17,CYAN)
	for id:String in worn:
		var title:="%s · %s"%[_item_name(owned[id]),id.left(6)]
		if status.charges>0:
			_action("repair_"+id,"Починить  /  "+title,_request_repair.bind(id))
		else:
			_label(_list,"Изношено: "+title+"  ·  нет заряда ремонта",16,QUIET)

func _gear_view(owned: Dictionary) -> void:
	_label(_list,_gear_summary(),17,CYAN)
	if _gear_slot.is_empty():
		_action("gear_back","Назад к итогу" if _gear_returns_to_result() else "Назад в лагерь  ·  сохранить выбор до старта",_leave_gear)
		_label(_list,"За две разные сигнатуры: +1 к настройке. При гибели незакреплённая добыча пропадает; одно свойство незастрахованного предмета может ослабнуть на 1. Страхуется один взятый предмет.",16,QUIET)
		_repair_list(owned)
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
			var effect:=Folio.Signature.item_text(owned[current],_selected)
			if not effect.is_empty(): _label(_list,effect,15,QUIET)
			# Browsing alternatives is read-only. Occupied slots still require explicit removal.
			for alt in _compatible(owned,_gear_slot):
				if alt.instance_id!=current:
					var a:=Folio.effective_item(alt,null,_snapshot.get("wear",{}).get(alt.instance_id,{}))
					var c:=Folio.effective_item(owned[current],null,_snapshot.get("wear",{}).get(current,{}))
					_label(_list,_item_name(alt)+"   /   "+Folio.compare(a,c,str(SLOT[_gear_slot])),14,QUIET)

			var insurance := ("Убрать страховку" if _insured == current else ("Застраховать" if _insured.is_empty() else "Перенести страховку на этот предмет"))
			_action("insurance",insurance,_toggle_insurance.bind(current))
		_action("unequip","Освободить слот",_set_gear.bind(_gear_slot,""))
		return
	for item in _compatible(owned,_gear_slot):
		var rules:=Folio.Signature.item_names(item)
		var label := "%s   ·   %s
Настройка: %d  ·  %s" % [_item_name(item),item.instance_id.left(6),_bases[item.base_id].capacity,"Нет особого правила" if rules.is_empty() else ", ".join(rules)]
		var brief:=Folio.Signature.item_brief(item,_selected)
		if not brief.is_empty(): label+="\n"+brief
		var selection := _prepared_gear.duplicate()
		selection[_gear_slot] = item.instance_id
		var fit := _preview_gear(_snapshot,selection,_insured)
		if not fit.ok: label += "
"+_gear_error(fit)
		# The callback revalidates with fresh ownership and does not clear an occupied slot.
		var option:=_action("equip_"+str(item.instance_id),label,_set_gear.bind(_gear_slot,item.instance_id))
		var effect:=Folio.Signature.item_text(item,_selected)
		if not effect.is_empty():option.tooltip_text=effect

func _clear_selection() -> void:
	_prepared_gear.clear()
	_insured = ""
	_notice = ""
	refresh("gear_back")

func _launch_entropy() -> PackedByteArray:
	return Crypto.new().generate_random_bytes(16)

func _launch(light := false) -> Dictionary:
	var gear: Dictionary = {} if light else _prepared_gear.duplicate()
	var insurance := "" if light else _insured
	if not light:
		var result := _preview_gear(_state(),gear,insurance)
		if not result.ok:
			_notice = _gear_error(result)
			refresh()
			return result
	var entropy := _launch_entropy()
	if entropy.size() != 16: return {"ok":false,"error":"entropy"}
	var run_id := "quarry-" + entropy.hex_encode()
	var command := {"kind":"launch","run_id":run_id,"seed":int(entropy.decode_u32(0) & 0x7fffffff),"archetype":_selected,"selection":gear,"insured":insurance}
	# Light is explicitly labelled tier 0 even after selecting tier 1 for gear.
	if not light and _selected_threat == 1:
		command.threat = 1
	return _send(command)

func _enter(n: Dictionary) -> void:
	var cmd := {"kind":"enter","run_id":_snapshot.run_id,"from":_snapshot.node,"to":n.id}
	if n.role != "evac":
		_send(cmd)
	else:
		var prompt:="Эвакуироваться на подъёмнике? Находки вернутся в лагерь, но этот поход завершится."
		if _snapshot.get("pending",{}).is_empty() and not _beacon_cue(_snapshot,"choose").is_empty():
			prompt="Эвакуироваться на подъёмнике? Этот поход завершится."
		_ask(cmd,prompt,"Завершить поход","room_"+str(n.id))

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
	if cmd.get("kind")=="repair":
		if result.get("ok",false):
			var item:Dictionary=result.owned[cmd.instance_id]
			_notice="Починено: "+_item_name(item)+". Потрачен 1 заряд."
		else:
			_notice=str({"repair_already_applied":"Этот ремонт уже подтверждён. Заряд повторно не списан.",
				"repair_stale":"Состояние изменилось. Проверь реликвию снова.",
				"repair_unavailable":"Нет заряда или реликвия больше не изношена.",
				"repair_item":"Реликвия не найдена в хранилище."}.get(result.get("error"),
				"Ремонт не подтверждён. Проверь снаряжение."))
	elif not result.get("ok",false) and cmd.get("kind") == "battle":
		_notice = ResumeNotice.describe(str(result.get("error","недоступно")),false)
	else:
		_notice = "" if result.get("ok",false) else ("Действие не принято: " + str(result.get("error","недоступно")))
	refresh()
	return result

func _show_campaign_crossing(s:Dictionary)->void:
	var t:Variant=s.get("crossing_ticket")
	if not campaign_crossing_available or not t is Dictionary or t.is_empty():
		_label(_list,"Переправа недоступна.",18,QUIET)
		return
	_label(_list,"Вход сохранён. Если прервать попытку, новый переход начнётся отсюда.",18,QUIET)
	var b:=_action("crossing_enter","К переправе",_request_crossing.bind(t.duplicate(true)),true)
	b.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE

func _request_crossing(expected:Dictionary)->void:
	if not campaign_crossing_available or _stage!="crossing" or not is_visible_in_tree():return
	var current:=_state()
	if current.get("phase")!="crossing" or current.get("crossing_ticket")!=expected:
		refresh()
		return
	crossing_requested.emit(expected.duplicate(true),_camp_practice_pad)

func show_crossing_return(notice:String,preferred:String)->void:
	_notice=notice
	refresh(preferred)
	restore_focus(preferred)

func request_combat() -> void:
	if _snapshot.get("phase") != "battle" or not _requested.is_empty(): return
	if _stamp(_state()) != _stamp(_snapshot):
		refresh()
		return
	var certified: Dictionary = _snapshot.get("ticket",{})
	if certified.is_empty(): return
	_requested = certified.duplicate(true)
	var ticket := _requested.duplicate(true)
	refresh()
	combat_requested.emit(ticket)

## Arena closed without a terminal recording: viewing the desk does not record a loss.
func cancel_combat(ticket: Dictionary) -> void:
	if _requested.is_empty() or ticket != _requested: return
	_requested.clear()
	refresh("fight")

func report_battle_checkpoint(ticket: Dictionary, error: String) -> void:
	if _requested.is_empty() or ticket != _requested: return
	_requested.clear()
	_notice = ResumeNotice.describe(error,false)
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

func restore_focus(preferred: String = "") -> void:
	if not is_inside_tree() or not is_visible_in_tree(): return
	var target: String = preferred if not preferred.is_empty() else _memory.get(_stage,"")
	var chosen: Button = _buttons.get(target)
	if not is_instance_valid(chosen) or chosen.disabled:
		for button in _order:
			if not button.disabled:
				chosen = button
				break
	if is_instance_valid(chosen) and not chosen.disabled: chosen.grab_focus()

# Godot's default ui_accept/ui_cancel include keyboard but not necessarily A/B.
# Consume only while this desk owns focus; never modify project-wide InputMap.
var _pad_latch := {}
var _camp_practice_pad:=-1
func camp_practice_pad()->int:return _camp_practice_pad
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
		if b.get_meta("hub_id","") in ["quiet_excavation_practice","spillway_practice","crossing_enter"]:_camp_practice_pad=ev.device
		b.pressed.emit()
		_camp_practice_pad=-1
	elif ev.button_index == JOY_BUTTON_B:
		_go_back()

func _go_back() -> void:
	if not _confirm.is_empty(): _cancel()
	elif _gear_open: _leave_gear()
