extends "res://training/spillway_probe/camp.gd"
## Presentation/input only: no Coordinator, journal path, receipt or loot.
signal reached_crossing
var _signalled:=false
const STOCK_MOVE_HINT := "WASD / стрелки или стик / крестовина: движение · Пробел / B: рывок"
const BLUR_KEYS := [KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE,KEY_SPACE,KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_LEFT,KEY_DOWN,KEY_RIGHT]
const BLUR_BUTTONS := [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_BACK,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_RIGHT]
const STICK_DEADZONE := 0.3 # Same radial threshold as the inherited input adapter.
var _window_blurred := false
var _app_blurred := false
var _physical := {}
var _until_release := {}
var _sticks := {"move":Vector2.ZERO,"aim":Vector2.ZERO}
var _until_neutral := {}
var _rebase_sticks := {}
var _failure_panel:CenterContainer
var _failure_retry:Button
var _failure_route:Button
var _failure_owners:Dictionary={}
var _failure_back_held:Dictionary={}


# The west/east shapes are repeated as an illustration, not flow direction.
const BANK_CELS:={
	"calm":[
		["..............","..............","..ssssssss....",".smmhhmms.....","...smm....ss..",".......smmms..",".............."]
	],
	"warning":[
		["..............","....hh........","...hmmhs......","..smssmms.....",".smss..smms...","..s.......s...",".............."],
		[".....hh.......","....hmhh......","...hmmmmmhs...","..smsssmmms...",".smss...smms..","..s........s..",".............."]
	],
	"active":[
		[".....ff.......","...ffhff......","..fhmmhffs....",".fhmmssmhffs..",".shmmssmmmhs..",".ssmm..smmms..","...ss...ss...."],
		["....ff........","..ffhfff......",".fhmhffffs....",".fhmmssmhffs..",".shmmssmmmhs..",".ssmm..smmms..","....s...ss...."]
	]
}
const BANK_PALETTES:={
	"calm":{"s":Color("#223d4c"),"m":Color("#416d79"),"h":Color("#608995")},
	"warning":{"s":Color("#203947"),"m":Color("#52838d"),"h":Color("#96c2c6")},
	"active":{"s":Color("#203947"),"m":Color("#568a98"),"h":Color("#a8d1d1"),"f":Color("#e9f4e3")}
}
var _bank_reduced:=false

func set_reduced_effects(value:bool)->void:
	if value==_bank_reduced:return
	_bank_reduced=value
	queue_redraw()

static func _bank_cel(p:Dictionary,reduced:bool)->int:
	if reduced:return 0
	var water:Dictionary=p.water
	var z:Dictionary=water.zone
	var start:int=water.announced
	var finish:int=z.from_tick
	if water.phase=="active":
		start=z.from_tick
		finish=z.until_tick
	elif water.phase!="warning":
		return 0
	return int(2*(int(p.tick)-start)>=finish-start)

static func _bank_ops(r:Rect2,p:Dictionary,reduced:bool)->Array:
	var phase:String=p.water.phase
	if not BANK_CELS.has(phase):return []
	# Replaces only six complete stock crest marks on the south inner lip.
	var band:=Rect2(r.position.x+62,r.end.y-23,150,16)
	var rows:Array=BANK_CELS[phase][_bank_cel(p,reduced)]
	var colors:Dictionary=BANK_PALETTES[phase]
	var ops:Array=[[band,WATER]]
	for i:int in range(3):
		var at:=band.position+Vector2(5+54*i,2 if i==1 else 0)
		for y:int in range(rows.size()):
			var row:String=rows[y]
			var x:=0
			while x<row.length():
				var mark:=row.substr(x,1)
				var stop:=x+1
				while stop<row.length() and row.substr(stop,1)==mark:stop+=1
				if mark!=".":
					var offset:=x if i!=1 else row.length()-stop
					ops.append([Rect2(at+Vector2(offset*2,y*2),Vector2((stop-x)*2,2)),colors[mark]])
				x=stop
	return ops

func _spill_bed(r:Rect2,kind:String)->void:
	super._spill_bed(r,kind)
	for op:Array in _bank_ops(r,paint_state(),_bank_reduced):
		draw_rect(op[0],op[1])

func prepare_crossing(origin:String,seat:int)->bool:
	if is_inside_tree() or seat < -1:return false
	_seat=seat
	return setup(origin,maxi(seat,0))

func _ready()->void:
	super._ready()
	_camp_exit.text="К переправе · Back" if _seat>=0 else "К переправе · Esc"
	_camp_exit.tooltip_text="Новая попытка начнётся от входа."

func _room_caption()->String:
	return "СБРОС  /  ВОДНАЯ ПЕРЕПРАВА"

func _room_footer()->String:
	return "Back: вернуться к переправе" if _seat>=0 else "Esc: вернуться к переправе"

func _room_start()->String:
	return "A: начать переход" if _seat>=0 else "Enter: начать переход"

func _move_hint()->String:
	return "Стик / крестовина: движение · B: рывок" if _seat>=0 else "WASD / стрелки: движение · Пробел: рывок"

func word(at:Vector2,text:String,font_size:int=17,tone:Color=INK)->void:
	# Override the one inherited help line; the stock renderer stays untouched.
	super.word(at,_move_hint() if text==STOCK_MOVE_HINT else text,font_size,tone)

func _notification(what:int)->void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT: _window_blurred=true
		NOTIFICATION_WM_WINDOW_FOCUS_IN: _window_blurred=false
		NOTIFICATION_APPLICATION_FOCUS_OUT: _app_blurred=true
		NOTIFICATION_APPLICATION_FOCUS_IN: _app_blurred=false
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		for id in _physical:_until_release[id]=true
		_cancel_failure_confirms()
		_failure_back_held.clear()
		for id in _sticks:
			var sampled:Vector2=_sticks[id]
			_rebase_sticks[id]=true
			if not sampled.is_finite() or sampled.length_squared()>=STICK_DEADZONE*STICK_DEADZONE:
				_until_neutral[id]=true
	super._notification(what) # Existing Adapter reset; never edits state or tape.
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_IN,NOTIFICATION_APPLICATION_FOCUS_IN]:
		focused=not _window_blurred and not _app_blurred and is_inside_tree() \
			and (DisplayServer.get_name()=="headless" or get_window().has_focus())

func _clear_blurred_release(e:InputEvent,code:int)->void:
	# Do not replay a pending A/Enter owner; only drain the inherited latches.
	if e is InputEventKey:
		if code==KEY_ENTER:_pressed_start.erase("enter")
		if code==KEY_SPACE:blocked_dash.erase(KEY_SPACE)
	elif e is InputEventJoypadButton:
		if code==JOY_BUTTON_A:_pressed_start.erase("pad:%d"%e.device)
		if code==JOY_BUTTON_B:blocked_dash.erase(JOY_BUTTON_B)

func _input(e:InputEvent)->void:
	if not is_visible_in_tree() or closing:return
	var id:=""
	var code:=-1
	var terminal:=is_instance_valid(_failure_panel)
	if e is InputEventKey:
		code=e.physical_keycode if e.physical_keycode!=0 else e.keycode
		if code in BLUR_KEYS:id="key:%d:%d"%[e.device,code]
	elif e is InputEventJoypadButton and _seat>=0 and e.device==_seat:
		code=e.button_index
		if code in BLUR_BUTTONS:id="pad:%d:%d"%[e.device,code]
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		id="mouse:%d"%e.device
	var was_down:bool=_physical.has(id)
	if not id.is_empty():
		if e.is_echo():
			if terminal:get_viewport().set_input_as_handled()
			return
		if e.is_pressed():
			_physical[id]=true
			if not focused:_until_release[id]=true
			if _until_release.has(id):
				get_viewport().set_input_as_handled()
				return
		else:
			_physical.erase(id)
			if _until_release.erase(id):
				_clear_blurred_release(e,code)
				get_viewport().set_input_as_handled()
				return
	if e is InputEventJoypadMotion and _seat>=0 and e.device==_seat \
			and e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]:
		var axis_name:="move" if e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y] else "aim"
		var pos:Vector2=_sticks[axis_name]
		if e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_RIGHT_X]:pos.x=e.axis_value
		else:pos.y=e.axis_value
		_sticks[axis_name]=pos
		var finite:=pos.is_finite()
		var neutral:=finite and pos.length_squared()<STICK_DEADZONE*STICK_DEADZONE
		if terminal:
			_rebase_sticks[axis_name]=true
			if neutral:_until_neutral.erase(axis_name)
			else:_until_neutral[axis_name]=true
			get_viewport().set_input_as_handled()
			return
		if _until_neutral.has(axis_name) or not focused:
			if neutral:_until_neutral.erase(axis_name)
			else:_until_neutral[axis_name]=true
			if not focused or not neutral:
				get_viewport().set_input_as_handled()
				return
		if _rebase_sticks.has(axis_name) and begun and state.get("result")=="running":
			# The adapter was zeroed on blur, but hardware reports one axis
			# at a time. Rebase both sampled coordinates after a real neutral.
			# A neutral reached while unfocused is rebased on the first
			# focused sample. Never forward an incomplete or non-finite pair.
			if finite:
				if axis_name=="move":input.motion=pos
				else:
					input.stick=pos
					if Adapter._quantize(pos)!=Vector2i.ZERO:input.aim_from_mouse=false
				_rebase_sticks.erase(axis_name)
			else:_until_neutral[axis_name]=true
			get_viewport().set_input_as_handled()
			return
	if terminal:
		_failure_input(e,id,code,was_down)
		return
	super._input(e)

func step()->bool:
	var advanced:=super.step()
	if advanced and not _signalled and state.result=="crossed":
		_signalled=true
		quiesce()
		reached_crossing.emit()
	elif advanced and state.result in ["death","timeout"]:
		_show_failed_attempt()
	return advanced


func _quarantine_attempt_input()->void:
	for id in _physical:_until_release[id]=true
	for id in _sticks:
		var pair:Vector2=_sticks[id]
		_rebase_sticks[id]=true
		if not pair.is_finite() or pair.length_squared()>=STICK_DEADZONE*STICK_DEADZONE:_until_neutral[id]=true
	_cancel_failure_confirms()
	_failure_back_held.clear()
	_start_owner=""
	armed=false
	quiesce()

func _show_failed_attempt()->void:
	if is_instance_valid(_failure_panel):return
	_quarantine_attempt_input()
	_camp_exit.hide()
	var center:=CenterContainer.new()
	_failure_panel=center
	center.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card:=CampSkin.box(CampSkin.DEEP,CampSkin.AMBER,20,16)
	card.custom_minimum_size.x=344
	center.add_child(card)
	var rows:=VBoxContainer.new()
	rows.add_theme_constant_override("separation",10)
	card.add_child(rows)
	rows.add_child(CampSkin.label("Поток сбил вас с ног" if state.result=="death" else "Не удалось закончить переход",22))
	var detail:=CampSkin.label("Вход сохранён. Можно повторить переход.",16,CampSkin.SOFT)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(detail)
	_failure_retry=_failure_button(rows,"Снова с начала",_retry_failed_attempt,true)
	_failure_route=_failure_button(rows,"К маршруту",_leave_from_pointer,false)
	for b:Button in [_failure_retry,_failure_route]:
		var other:=_failure_route if b==_failure_retry else _failure_retry
		b.focus_previous=b.get_path_to(other)
		b.focus_next=b.focus_previous
	_failure_retry.grab_focus()

func _failure_button(rows:VBoxContainer,text:String,act:Callable,accent:bool)->Button:
	var b:=Button.new()
	b.text=text
	b.focus_mode=Control.FOCUS_ALL
	b.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
	b.custom_minimum_size.y=44
	CampSkin.button(b,accent)
	rows.add_child(b)
	b.pressed.connect(act)
	b.focus_exited.connect(_cancel_failure_confirms)
	return b

func _cancel_failure_confirms()->void:
	# Ownership is continuous, not just the same button ID at release.
	# Leave matched physical holds intact; only an actual release drains them.
	_failure_owners.clear()

func _failure_input(e:InputEvent,id:String,code:int,was_down:bool)->void:
	var confirm:=false
	var back:=false
	var nav:=false
	var pointer:=e is InputEventMouseButton and not id.is_empty()
	var target:=get_viewport().gui_get_focus_owner() as Button
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		# No default GUI pad activation, even for an unpaired device/axis.
		get_viewport().set_input_as_handled()
		if _seat<0 or e.device!=_seat or not e is InputEventJoypadButton:return
		confirm=code==JOY_BUTTON_A
		back=code==JOY_BUTTON_BACK
		nav=code in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]
	elif e is InputEventKey:
		confirm=code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]
		back=code==KEY_ESCAPE
		nav=code in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]
	elif e is InputEventMouseButton and pointer:
		target=null
		for b:Button in [_failure_retry,_failure_route]:
			if b.get_global_rect().has_point(e.position):target=b
		confirm=true
	if not confirm and not back and not nav:return
	get_viewport().set_input_as_handled()
	if not focused or id.is_empty():return
	if nav:
		if e.is_pressed() and not was_down:
			var next_button:=_failure_route if target==_failure_retry else _failure_retry
			next_button.grab_focus()
		return
	if back:
		# Back is a separate navigation shortcut, independent of button focus.
		if e.is_pressed():
			if not was_down:_failure_back_held[id]=true
		elif _failure_back_held.erase(id):
			_failure_route.pressed.emit()
		return
	var valid:=target==_failure_retry or target==_failure_route
	if e.is_pressed():
		if valid and not was_down:
			if pointer:target.grab_focus()
			_failure_owners[id]=target.get_instance_id()
		return
	var owner:int=_failure_owners.get(id,0)
	_failure_owners.erase(id)
	if valid and owner==target.get_instance_id():target.pressed.emit()

func _retry_failed_attempt()->void:
	if not focused or not is_instance_valid(_failure_panel) or state.get("result") not in ["death","timeout"]:return
	var next:=S.initial(state.body.archetype)
	if next.is_empty():return
	_quarantine_attempt_input()
	_failure_panel.hide()
	_failure_panel.queue_free()
	_failure_panel=null
	_failure_retry=null
	_failure_route=null
	state=next
	_accepted_frames.clear()
	last_events=[]
	begun=false
	_camp_exit.show()
	queue_redraw()
