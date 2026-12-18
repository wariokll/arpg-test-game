extends "res://ui/hub/hub.gd"
## Test-only adapter; ordinary Hub text and buttons are not modified.

func _label(parent: Container, value: String, size: int, color: Color) -> Label:
	if value == "Ничья. Рубеж удержан противником: нужен новый бой.":
		if _snapshot.get("draw_exit_full",false):
			value = "Ничья. Журнал заполнен: ни повтор, ни отступление не записать."
		elif _snapshot.has("draw_exit"):
			value = "Ничья. Рубеж не пройден. Можно отступить." if _snapshot.get("battle_open_blocked",false) else (
				"Ничья. Рубеж не пройден. Можно повторить бой или отступить.")
		elif _snapshot.get("battle_open_blocked",false):
			value = "Ничья. Рубеж не пройден."
		elif _snapshot.get("battle_resumable",false):
			value = "Повтор уже начат. Продолжите бой с сохранённого момента."
	elif (value == "Бой проходит на арене; результат определяется записью действий."
			and _snapshot.get("battle_open_blocked",false)):
		value = "Состояние похода сохранено без изменений." if _snapshot.get("draw_exit_full",false) else (
			"В журнале нет места на новый бой.")
	elif value == "Поход завершён." and _snapshot.get("outcome") == "withdrew_after_draw":
		value = "Отступили после ничьей. Новых наград нет. Контракт не закрыт."
	return super._label(parent,value,size,color)

func request_combat() -> void:
	if _state().get("battle_open_blocked",false):
		refresh()
		return
	super.request_combat()

func _action(id: String, title: String, fn: Callable, accent := false) -> Button:
	if id != "fight":
		return super._action(id,title,fn,accent)
	var opt: Dictionary = _snapshot.get("draw_exit",{})
	if _snapshot.get("battle_open_blocked",false):
		# The base layout expects a Button reference, but this must not become
		# a target for navigation, shortcuts or a captured old callback.
		var unavailable := super._action(id,title,func(): pass)
		unavailable.disabled = true
		unavailable.hide()
		_buttons.erase(id)
		_order.erase(unavailable)
		if not opt.is_empty():
			super._action("draw_withdraw","Отступить в лагерь  ·  без награды",_confirm_draw_exit.bind(opt.duplicate(true)))
		return unavailable
	var retry := super._action(id,title if opt.is_empty() else "Повторить бой с начала",fn,accent)
	if not opt.is_empty():
		super._action("draw_withdraw","Отступить в лагерь  ·  без награды",_confirm_draw_exit.bind(opt.duplicate(true)))
	return retry

func _confirm_draw_exit(opt: Dictionary) -> void:
	var s := _state()
	if s.get("draw_exit",{}) != opt:
		refresh()
		return
	var prompt := "Отступить с рубежа? Бой не будет засчитан, контракт не закроется. Новых наград не будет."
	var name_list: Array[String] = []
	for v: Dictionary in s.pending.values():
		name_list.append(_item_name(v)+" · "+v.instance_id.left(6))
	name_list.sort()
	if not name_list.is_empty():
		prompt += "\nПропадут незакреплённые находки: " + ", ".join(name_list) + "."
	else:
		prompt += "\nНезакреплённых находок нет."
	if not opt.beacon.is_empty() and s.owned.has(opt.beacon):
		prompt += "\nНаходка Маяка останется: " + _item_name(s.owned[opt.beacon]) + "."
	var wear: Dictionary = opt.wear
	if not wear.is_empty():
		var w: Dictionary = s.owned[wear.instance_id]
		var axis: String = "Свойство"
		for roll: Dictionary in w.explicit_rolls:
			if roll.affix_id == wear.affix_id:
				axis = Folio.AXES.get(roll.axis,"Свойство")
				break
		prompt += "\nИзнос «%s»: %s %d → %d." % [_item_name(w),axis,wear.from,wear.to]
	else:
		prompt += "\nСнаряжение не пострадает."
	_ask(opt.command,prompt,"Отступить и завершить поход","draw_withdraw")
