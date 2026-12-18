extends "desk.gd"
signal trial_restarted
const WRITING:= {
	"КАРЬЕР РАЗЛОМОВ    /    ЭКСПЕДИЦИЯ":"ПОЛИГОН    /    ПЕРВЫЙ РУБЕЖ",
	"Лагерь экспедиции":"Два пути к Маяку",
	"Выбери происхождение. В поход можно отправиться налегке или взять трофеи из хранилища.":"Выбери Стража или Ловчего. Этот бой не связан с кампанией.",
	"Выбери один трофей: он сохранится даже при гибели. Второй останется в карьере.":"Выбери одну учебную находку. Она останется здесь только до конца упражнения.",
	"Бой проходит на арене; результат определяется записью действий.":"Победи одного противника, чтобы добраться до Маяка. Профиль не меняется."
}

func _label(parent:Container,value:String,size:int,color:Color)->Label:
	return super._label(parent,str(WRITING.get(value,value)),size,color)

func _show_threat()->void:
	_selected_threat=0
	_label(_list,"Два разных боя. Наград и сохранений в кампании нет.",16,QUIET).name="TrainingScope"

func _show_launch_actions(_s:Dictionary)->void:
	_action("launch","К выбору входа",_launch.bind(true),true)

func _secure(item:Dictionary)->void:
	_ask({"kind":"secure","run_id":_snapshot.run_id,"node":_snapshot.node,"choice":item.instance_id},
		"Выбрать «%s» только для этого упражнения?" % ITEM.get(item.base_id,item.base_id),
		"Подтвердить учебный выбор","item_"+str(item.instance_id))

func refresh(prefer:="")->void:
	super.refresh(prefer)
	if not is_instance_valid(_layout) or _stage!="choose":return
	if _snapshot.get("private_ingress_complete",false):
		var restart:=_action("ingress_again","Пройти другой вход",func():trial_restarted.emit(),true)
		if is_visible_in_tree() and not restart.disabled:restart.grab_focus()
		return
	if _snapshot.get("node")!="landing":return
	var counter:bool=_snapshot.archetype=="counter"
	var gallery:Button=_buttons.get("room_gallery")
	var floodgate:Button=_buttons.get("room_floodgate")
	if is_instance_valid(gallery):
		gallery.text="Галерея  ·  столб-укрытие\n" + ("Укройся и зайди сбоку после удара." if counter else "Поставь мину сбоку: столб перекрывает её контакт.")
	if is_instance_valid(floodgate):
		floodgate.text="Затвор  ·  узкий коридор\n" + ("Оставайся на оси: парируй и ответь." if counter else "Поставь мину на оси, между рельсами.")
