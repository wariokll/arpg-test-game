extends "res://ui/duel/duel.gd"
const Rule:=preload("rules.gd")
const TrialArena:=preload("arena.gd")
const QSkin:=preload("res://ui/quarry/skin.gd")
var room:=""
var _mine_hint:Label

func _layout()->void:
	super._layout()
	if _pending_start.get("archetype")!="trapper":return
	# Keep the existing single-line vertical budget, but separate device
	# controls from the short room-specific mine hint.
	var dock:=instruction.get_parent()
	var slot:=instruction.get_index()
	var line:=HBoxContainer.new()
	line.alignment=BoxContainer.ALIGNMENT_CENTER
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation",12)
	dock.add_child(line)
	dock.move_child(line,slot)
	instruction.reparent(line,false)
	_mine_hint=QSkin.label("",13,QSkin.AMBER)
	_mine_hint.name="PrivateMinePlacementHint"
	_mine_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_mine_hint.hide()
	line.add_child(_mine_hint)

func _make_arena()->Control:
	var view:=TrialArena.new()
	view.room=room
	return view
func _sync_view()->void:
	super._sync_view()
	title_label.text="КАРЬЕР   /   ГАЛЕРЕЯ" if room=="gallery" else "КАРЬЕР   /   ЗАТВОР"
	var trapper:bool=snapshot.archetype=="trapper"
	if is_instance_valid(_mine_hint):
		_mine_hint.visible=trapper
	if trapper and is_instance_valid(_mine_hint):
		_mine_hint.text="Столб блокирует мину." if room=="gallery" else "Мина только между рельсами."
	else:
		instruction.text+="   ·   "+("Столб блокирует удар с обеих сторон." if room=="gallery" else "Рельсы: рывок без смещения не защищает.")
func _step_challenge(before:Dictionary,frame:Variant)->Dictionary:
	return Rule.advance(room,before,frame)
