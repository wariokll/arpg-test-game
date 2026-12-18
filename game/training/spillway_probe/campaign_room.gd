extends "res://training/spillway_probe/camp.gd"
## Presentation/input only: no Coordinator, journal path, receipt or loot.
signal reached_crossing
var _signalled:=false

func prepare_crossing(origin:String,seat:int)->bool:
	if is_inside_tree() or seat < -1:return false
	_seat=seat
	return setup(origin,maxi(seat,0))

func _ready()->void:
	super._ready()
	_camp_exit.text="К переправе · Esc / Back" if _seat>=0 else "К переправе · Esc"
	_camp_exit.tooltip_text="Новая попытка начнётся от входа."

func _room_caption()->String:
	return "СБРОС  /  ВОДНАЯ ПЕРЕПРАВА"

func _room_footer()->String:
	return "Esc / Back: вернуться к переправе" if _seat>=0 else "Esc: вернуться к переправе"

func _room_start()->String:
	return "Enter / A: начать переход" if _seat>=0 else "Enter: начать переход"

func step()->bool:
	var advanced:=super.step()
	if advanced and not _signalled and state.result=="crossed":
		_signalled=true
		quiesce()
		reached_crossing.emit()
	return advanced
