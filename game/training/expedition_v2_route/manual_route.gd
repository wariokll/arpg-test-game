extends Control
## Explicit development-only opt-in. No launcher registration, profile, storage, or loot.
const View:=preload("res://training/expedition_v2_route/manual_stream_view.gd")
const Manual:=preload("res://training/boss_thread/manual.tscn")
const Inputs:=preload("res://training/boss_thread/manual_input.gd")
const QuarrySkin:=preload("res://ui/quarry/skin.gd")
const ROOM:={"landing":"Лагерь","gallery":"Галерея","floodgate":"Затвор","gantry":"Помост",
	"beacon":"Маяк","lift":"Подъёмник","gate":"Ворота","spillway":"Водосброс","breach":"Разлом"}
const RISK:={"approach":"Обычный бой","traversal":"Обычный бой","landmark":"Остановка без награды",
	"elite":"Сильный противник","boss":"Сердце шлюза","evac":"Завершить маршрут"}
var _trial:View
var _manual:Control
var _fit:VBoxContainer
var _buttons:Dictionary={}
var _marker:=0
var _pad_press:Dictionary={}
var _error:=""

func _ready()->void:
	var margin:=MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,24)
	var back:=ColorRect.new()
	back.color=QuarrySkin.BG
	back.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(back,0)
	_fit=VBoxContainer.new()
	_fit.add_theme_constant_override("separation",9)
	margin.add_child(_fit)
	_manual=Manual.instantiate()
	_manual.hide()
	add_child(_manual)
	_manual.route_finished.connect(_refresh)
	_manual.route_aborted.connect(_clear_route)
	_refresh()

func _label(text:String,size:int,color:Color)->void:
	var item:=Label.new()
	item.text=text
	item.add_theme_color_override("font_color",color)
	item.add_theme_font_size_override("font_size",size)
	_fit.add_child(item)
	if text.length()>54: item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _button(id:String,caption:String,callback:Callable)->void:
	var item:=Button.new()
	item.text=caption
	item.alignment=HORIZONTAL_ALIGNMENT_LEFT
	item.custom_minimum_size.y=45
	item.add_theme_font_size_override("font_size",18)
	_fit.add_child(item)
	_buttons[id]=item
	var owner:=_marker
	item.pressed.connect(func():
		if owner==_marker and _fit.is_visible_in_tree(): callback.call())

func _refresh()->void:
	_marker+=1
	_buttons.clear()
	for item in _fit.get_children():
		_fit.remove_child(item)
		item.queue_free()
	_fit.show()
	_label("ПРОБНЫЙ МАРШРУТ  /  НЕ ОСНОВНОЙ ВЫЛЕТ",14,QuarrySkin.ICE)
	if _trial==null:
		_label("Гидроузел: пробный маршрут",31,QuarrySkin.INK)
		_label("Два входа, Маяк и Сердце шлюза. Только в памяти: без сохранений и наград.",18,QuarrySkin.SOFT)
		_button("trapper","Начать налегке  /  Ловчий с Возвратной нитью",_start.bind("trapper"))
		_button("counter","Начать налегке  /  Страж с Каменным долгом",_start.bind("counter"))
	else:
		var state:=_trial.view()
		var place:String=ROOM.get(state.node,state.node)
		var receipt:Dictionary=state.receipt
		var phase:String=state.phase
		match phase:
			"choose":
				_label(place+"  /  Выбор пути",31,QuarrySkin.INK)
				_label("Базовые приёмы работают в обычных залах. Нить или долг доступны только у босса.",17,QuarrySkin.SOFT)
				if receipt.get("outcome")=="victory": _label("Предыдущий бой выигран. Наград нет.",17,QuarrySkin.ICE)
				for info:Dictionary in state.next:
					var target:String=info.id
					var subtitle:String=RISK.get(info.role,"Следующий переход")
					_button(target,"%s  /  %s"%[ROOM.get(target,target),subtitle],_enter.bind(state.route_head,target))
				_button("end","Закончить репетицию",_clear_route)
			"beacon_no_rewards":
				_label("Маяк  /  Передышка",31,QuarrySkin.INK)
				_label("В этой репетиции Маяк не выдаёт и не сохраняет находки.",17,QuarrySkin.SOFT)
				_button("leave","Оставить Маяк и выбрать путь",_leave.bind(state.route_head))
				_button("end","Закончить репетицию",_clear_route)
			"draw_no_rewards":
				_label(place+"  /  Ничья",31,QuarrySkin.INK)
				_label("Ничья не считается победой. Можно попробовать ту же комнату снова.",17,QuarrySkin.SOFT)
				_button("retry","Повторить бой",_retry.bind(state.route_head))
				_button("end","Закончить репетицию",_clear_route)
			"victory_no_rewards","dead_no_rewards","evacuated_no_rewards":
				var title:String={"victory_no_rewards":"Сердце шлюза повержено","dead_no_rewards":"Поход завершён поражением","evacuated_no_rewards":"Репетиция завершена у подъёмника"}[phase]
				_label(title,31,QuarrySkin.INK)
				_label("Профиль не менялся. Наград нет.",17,QuarrySkin.SOFT)
				_button("end","К началу пробного маршрута",_clear_route)
			_:
				_label("Маршрут остановлен",31,QuarrySkin.INK)
				_button("end","Закончить репетицию",_clear_route)
	if not _error.is_empty(): _label(_error,16,QuarrySkin.AMBER)
	_label("↑ ↓  Выбор     ·     Enter / A  Принять",15,QuarrySkin.SOFT)
	if not _buttons.is_empty(): _buttons.values()[0].grab_focus()

func _start(origin:String)->void:
	if _trial!=null: return
	var fresh:=View.new()
	var opened:=fresh.initial_launch(View.FORMAT,"manual_route_"+origin,"quarry-v2-golden",0,
		origin,Inputs.slots_for(origin),"explicit_fixture_no_gear")
	if opened.ok: _trial=fresh
	else: _error="Маршрут недоступен: "+opened.error
	_refresh()

func _after(answer:Dictionary)->void:
	if not answer.ok: _error="Переход отклонён: "+answer.error
	elif answer.phase=="battle":
		_error=""
		_fit.hide()
		var opened:Dictionary=_manual.open_route_attempt(_trial,answer.scope,ROOM.get(answer.node,answer.node))
		if opened.ok: return
		_error="Не удалось открыть бой: "+opened.error
	else: _error=""
	_refresh()

func _enter(head:String,next:String)->void:
	if _trial!=null: _after(_trial.enter(head,next))
func _leave(head:String)->void:
	if _trial!=null: _after(_trial.leave_beacon(head))
func _retry(head:String)->void:
	if _trial!=null: _after(_trial.retry_draw(head))
func _clear_route()->void:
	_trial=null
	_error=""
	_refresh()

func _input(ev:InputEvent)->void:
	if not ev is InputEventJoypadButton or ev.button_index!=JOY_BUTTON_A: return
	if not ev.pressed:
		if not _fit.is_visible_in_tree() and not _pad_press.has(ev.device): return
		var held:Array=_pad_press.get(ev.device,[])
		_pad_press.erase(ev.device)
		_manual.observe_route_menu_button(ev)
		get_viewport().set_input_as_handled()
		var focus:=get_viewport().gui_get_focus_owner()
		if is_instance_valid(focus) and held==[_marker,focus.get_instance_id()] and _fit.is_visible_in_tree():
			focus.pressed.emit()
		return
	if not _fit.is_visible_in_tree(): return
	get_viewport().set_input_as_handled()
	if _pad_press.has(ev.device) or _manual.route_pad_accept_blocked(ev.device): return
	var focus:=get_viewport().gui_get_focus_owner()
	if focus is Button and _fit.is_ancestor_of(focus):
		_pad_press[ev.device]=[_marker,focus.get_instance_id()]
	_manual.observe_route_menu_button(ev)
