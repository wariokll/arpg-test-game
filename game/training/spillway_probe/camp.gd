extends "./room.gd"
const CampSkin:=preload("res://ui/quarry/skin.gd")
var _seat:=-1
var _live:=false
var _start_owner:=""
var _pressed_start:={}
var _camp_exit:Button

func prepare_camp(from_pad:int)->bool:
	if is_inside_tree() or from_pad < -1:return false
	_seat=from_pad
	return setup("trapper",maxi(_seat,0))

func _ready()->void:
	super._ready()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_camp_exit=Button.new()
	var back:=_camp_exit
	back.text="В лагерь · Esc / Back" if _seat>=0 else "В лагерь · Esc"
	back.tooltip_text="Тренировка без наград"
	back.focus_mode=Control.FOCUS_NONE
	back.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
	CampSkin.button(back)
	add_child(back)
	back.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	back.offset_left=-245
	back.offset_right=-14
	back.offset_top=10
	back.offset_bottom=56
	back.pressed.connect(_leave_from_pointer)
	if Input.is_physical_key_pressed(KEY_ENTER):_pressed_start["enter"]=true
	if Input.is_physical_key_pressed(KEY_SPACE):blocked_dash[KEY_SPACE]=true
	if _seat>=0 and Input.is_joy_button_pressed(_seat,JOY_BUTTON_B):blocked_dash[JOY_BUTTON_B]=true
	call_deferred("_arm_camp")

func _arm_camp()->void:
	_live=is_visible_in_tree() and not closing and not state.is_empty()

func _notification(what:int)->void:
	super._notification(what)
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused=false
		quiesce()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN and DisplayServer.get_name()!="headless" and is_inside_tree():
		focused=get_window().has_focus()
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_start_owner=""
		armed=false

func _input(e:InputEvent)->void:
	if not is_visible_in_tree() or closing:return
	if (e is InputEventJoypadButton or e is InputEventJoypadMotion) and (_seat<0 or e.device!=_seat):return
	var accept:=""
	if e is InputEventKey:
		var k:int=e.physical_keycode if e.physical_keycode!=0 else e.keycode
		if k==KEY_ENTER:accept="enter"
	elif e is InputEventJoypadButton and e.button_index==JOY_BUTTON_A:
		accept="pad:%d"%e.device
	if not begun and not accept.is_empty():
		get_viewport().set_input_as_handled()
		if e.is_echo():return
		if e.is_pressed():
			if _pressed_start.has(accept):return
			_pressed_start[accept]=true
			if _live and focused and _start_owner.is_empty():
				_start_owner=accept
				super._input(e)
		else:
			_pressed_start.erase(accept)
			if _start_owner==accept:
				_start_owner=""
				if _live and focused:super._input(e)
				else:armed=false
		return
	if _live:super._input(e)

func _leave_from_pointer()->void:
	if not _live or closing:return
	closing=true
	quiesce()
	close_requested.emit()

func set_reduced_effects(_value:bool)->void:
	pass
