extends "./room.gd"
const CampSkin:=preload("res://ui/quarry/skin.gd")
var _seat:=-1
var _camp_exit:Button

func prepare_camp(attempt:int,from_pad:int)->bool:
	if is_inside_tree() or from_pad < -1:return false
	_seat=from_pad
	set_blocked(true)
	return start(attempt,maxi(from_pad,0))

func _ready()->void:
	super._ready()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_camp_exit=Button.new()
	_camp_exit.text="В лагерь · Esc / B" if _seat>=0 else "В лагерь · Esc"
	_camp_exit.tooltip_text="Тренировка без наград"
	_camp_exit.focus_mode=Control.FOCUS_NONE
	_camp_exit.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
	CampSkin.button(_camp_exit)
	add_child(_camp_exit)
	_camp_exit.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_camp_exit.offset_left=-258
	_camp_exit.offset_right=-14
	_camp_exit.offset_top=12
	_camp_exit.offset_bottom=58
	_camp_exit.pressed.connect(_leave_from_pointer)
	if Input.is_physical_key_pressed(KEY_ENTER):presses["k:%d"%KEY_ENTER]=true
	call_deferred("_arm_camp")

func _arm_camp()->void:
	if is_visible_in_tree() and not s.is_empty():set_blocked(false)

func route(e:InputEvent)->bool:
	if e is InputEventJoypadButton and (_seat<0 or e.device!=_seat):return false
	return super.route(e)

func _leave_from_pointer()->void:
	if blocked or not is_visible_in_tree():return
	set_blocked(true)
	close_requested.emit()

func set_reduced_effects(_value:bool)->void:
	pass # This static practice has no flashes, motion or particles to toggle.
