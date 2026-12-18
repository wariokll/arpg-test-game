extends Control
## A single disposable ordinary-style fight. No usual Host/Co ownership.
signal accepted(receipt:Dictionary)
const Authority:=preload("authority.gd")
const TrialDuel:=preload("duel.gd")
const DuelScene:=preload("res://ui/duel/duel.tscn")
const QSkin:=preload("res://ui/quarry/skin.gd")
var _source:Authority.Fight
var _panel:PanelContainer
var _begin:Button
var active_duel:Control
var _end:Label
var last_payload:Dictionary={}
var last_receipt:Dictionary={}

func configure_private(dir:String,scratch:String,pin:Variant,version:Variant)->bool:
	if is_inside_tree() or _source!=null:return false
	var issued:=Authority.issue(dir,scratch,pin,version)
	if not issued.ok:return false
	_source=issued.fight
	return true

func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg:=ColorRect.new()
	bg.color=QSkin.BG
	bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel=QSkin.box(QSkin.DEEP,QSkin.EDGE,18,14)
	center.add_child(_panel)
	var lines:=VBoxContainer.new()
	lines.custom_minimum_size.x=420
	lines.add_theme_constant_override("separation",7)
	_panel.add_child(lines)
	lines.add_child(QSkin.label("ВОССТАНОВЛЕННАЯ ПЕЧАТЬ  /  ЧАСТНАЯ ПРОБА",16,QSkin.ICE))
	var message:=QSkin.label("Требуется подтверждённое открытие боя с точным комплектом.",16)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(message)
	if _source==null:return
	var record:Dictionary=_source.context().record
	message.text="Страж, Мостки. %s исходная Печать эха.\nОдин бой без награды и изменения сохранения." % [
		"Отремонтирована" if not record.repair_receipt.is_empty() else "Изношена"]
	_begin=Button.new()
	_begin.text="Открыть проверочный бой"
	_begin.custom_minimum_size.y=42
	QSkin.button(_begin,true)
	lines.add_child(_begin)
	_begin.pressed.connect(_open)
	_begin.grab_focus()

func _open()->void:
	if _source==null or is_instance_valid(active_duel) or not last_receipt.is_empty() or not _panel.visible:return
	var duel:=DuelScene.instantiate()
	duel.set_script(TrialDuel)
	if not duel.begin_private(_source):
		duel.free()
		return
	active_duel=duel
	duel.challenge_finished.connect(_accept.bind(duel))
	duel.checkpoint_failed.connect(_blocked.bind(duel))
	_panel.hide()
	add_child(duel)
	duel.arena.set_reduced_effects(true)
	_end=QSkin.label("",13,QSkin.AMBER)
	_end.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_end.hide()
	add_child(_end)
	_end.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_end.offset_left=-290
	_end.offset_right=-12
	_end.offset_top=8

func _blocked(error:String,duel:Control)->void:
	if duel!=active_duel:return
	_end.text="Кадр отклонён: "+error
	_end.show()

func _accept(command:Dictionary,duel:Control)->void:
	if duel!=active_duel or not last_receipt.is_empty():return
	var result:=_source.finish(command)
	if not result.ok:
		_blocked(result.error,duel)
		return
	duel.set_physics_process(false)
	duel.set_process_input(false)
	last_payload=command.duplicate(true)
	last_receipt=result.duplicate(true)
	_end.text="Результат принят  ·  награды нет"
	_end.show()
	accepted.emit(result.duplicate(true))

func transcript()->Dictionary:
	return {} if _source==null else _source.transcript()
