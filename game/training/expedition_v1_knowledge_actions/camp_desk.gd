extends "res://ui/hub/hub.gd"
## Private read-only review by default; practice only when the Host opts in.
signal retension_room_requested(receipt:Dictionary)
var inspect_return:Callable
var playable_room_available:=false
var _review_open:=false
var _study_active:=false

func bind_session(coordinator:Object,raw_catalog:Dictionary={}) -> void:
	_review_open=false
	super.bind_session(coordinator,raw_catalog)

func _show_launch_actions(s:Dictionary)->void:
	if s.get("phase")!="finished":
		_label(_list,"Частный поход. Вернись через Подъёмник после первой закреплённой находки на Маяке, чтобы проверить заметку.",16,QUIET)
		super._show_launch_actions(s)
		return
	_action("retension_review","Частная проверка  ·  заметка о Маяке",_open_review)
	if _review_open:
		_action("retension_back","Назад к подготовке",_close_review)
		var proof:Dictionary=inspect_return.call() if inspect_return.is_valid() else {}
		if not proof.get("ok",false) or proof.get("run")!=s.get("run_id") or proof.get("role")!=s.get("archetype"):
			_label(_list,"Возвращение с первого Маяка не подтверждено. Навык недоступен.",18,QUIET).name="RetensionStatus"
		elif proof.role!="trapper":
			_label(_list,"Маяк и Подъёмник подтверждены. Эта проба предназначена для Ловчего.",18,QUIET).name="RetensionStatus"
		elif playable_room_available:
			_label(_list,"Возвращение подтверждено. Можно попробовать Перетяжку в отдельном полигоне. В обычном бою она недоступна.",18,INK).name="RetensionStatus"
			_label(_list,"Старт с пустым комплектом. Текущий поход и расход попытки в лагере не меняются.",16,QUIET).name="RetensionExample"
			if _selected=="trapper":
				_action("retension_room","Открыть частный полигон  ·  Ловчий",_request_room.bind(proof.duplicate(true)),true)
			else:
				_label(_list,"Для полигона выбери Ловчего.",16,QUIET).name="RetensionControls"
		else:
			_label(_list,"Маяк и Подъёмник подтверждены. Перетяжка мины — черновик, не изучена и недоступна в бою.",18,INK).name="RetensionStatus"
			_label(_list,"Пример из технического стенда, не текущий бой: та же мина сдвинута на 10-м такте, снова взведена на 18-м, исчезает в исходный 131-й. Если до конца не остаётся ни одного такта для контакта, попытка не тратится.",16,QUIET).name="RetensionExample"
			_label(_list,"Предлагаемый ввод для будущего стенда: C / RB. Боевой ввод и сохранение заряда здесь не подключены.",16,QUIET).name="RetensionControls"
	super._show_launch_actions(s)

func _open_review()->void:
	_review_open=true
	refresh("retension_back")

func _close_review()->void:
	_review_open=false
	refresh("retension_review")

func _request_room(receipt:Dictionary)->void:
	if is_visible_in_tree() and _review_open and not _study_active and playable_room_available and _selected=="trapper":
		retension_room_requested.emit(receipt.duplicate(true))

func set_practice_room_active(on:bool)->void:
	_study_active=on
	if on:hide()
	else:show()
	refresh("retension_room")

func _send(cmd:Dictionary)->Dictionary:
	if _study_active:return {"ok":false,"error":"private_practice_active"}
	return super._send(cmd)

func _launch(light:=false)->Dictionary:
	if _study_active:return {"ok":false,"error":"private_practice_active"}
	_review_open=false
	return super._launch(light)

func _go_back()->void:
	if _review_open and _stage=="hub" and _confirm.is_empty() and not _gear_open:
		_close_review()
	else:
		super._go_back()

func _unhandled_input(ev:InputEvent)->void:
	if _review_open and _stage=="hub" and is_visible_in_tree() and ev.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()
	else:
		super._unhandled_input(ev)
