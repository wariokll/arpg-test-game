extends Control
## Standalone Pathfinder training viewport. Never mounts a campaign or store.
signal close_requested
const Lab := preload("res://training/pathfinder_shot/shot_lab.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const Controls := preload("res://ui/duel/duel_input.gd")
const FLOOR := Color("#172733")
const EDGE := Color("#729394")
const PLAYER := Color("#bfe9d6")
const TARGET := Color("#e6a783")
const SHOT := Color("#ffd179")
const WHITE := Color("#e8f1ea")
const KEYS := [KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_LEFT,KEY_DOWN,KEY_RIGHT,KEY_E,KEY_F,KEY_SPACE,KEY_ENTER,KEY_R,KEY_ESCAPE]
const PAD := [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_Y,JOY_BUTTON_BACK,JOY_BUTTON_START,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_RIGHT]
const AXES := [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]
const ARROWS := [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]
const NEUTRAL_AXIS := 0.05

var _lab:Dictionary={}
var _frames:Array=[]
var _events:Array=[]
var _input_state:=Controls.new()
var _aim:=Vector2i.RIGHT
var _arrow_keys:Dictionary={}
var _held:Dictionary={}
var _blocked:Dictionary={}
var _axis_values:Dictionary={}
var _axis_blocked:Dictionary={}
var _seat:=0
var _manual:=false
var _focused:=true
var _begun:=false
var _closing:=false

func configure(seat:int,manual:=false)->bool:
	if is_inside_tree() or seat<0:return false
	_seat=seat
	_manual=manual
	return true

func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_reset()

func _clear_inputs()->void:
	for id:Variant in _held:_blocked[id]=true
	for axis:Variant in _axis_values:
		if absf(_axis_values[axis])>=NEUTRAL_AXIS:_axis_blocked[axis]=true
	_input_state=Controls.new()
	_arrow_keys.clear()

func _reset()->void:
	_clear_inputs()
	_lab=Lab.start()
	_frames.clear()
	_events.clear()
	_aim=Vector2i.RIGHT
	_begun=false
	queue_redraw()

func _notification(what:int)->void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_focused=false
			_clear_inputs()
			queue_redraw()
		NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_focused=true
			queue_redraw()

func _axis_motion(e:InputEventJoypadMotion)->void:
	if e.device!=_seat or e.axis not in AXES or not is_finite(e.axis_value) or absf(e.axis_value)>1.0:return
	_axis_values[e.axis]=e.axis_value
	if absf(e.axis_value)<NEUTRAL_AXIS:_axis_blocked.erase(e.axis)
	elif not _focused or not _begun:_axis_blocked[e.axis]=true
	if _focused and _begun and not _axis_blocked.has(e.axis):
		_input_state.accept_event(e)
	get_viewport().set_input_as_handled()

func _input(e:InputEvent)->void:
	if _closing or _lab.is_empty():return
	if e is InputEventJoypadMotion:
		_axis_motion(e)
		return
	var code:=0
	var down:=false
	var is_key:=false
	var id:=""
	if e is InputEventKey:
		if e.echo:return
		code=e.physical_keycode if e.physical_keycode!=0 else e.keycode
		if code not in KEYS:return
		is_key=true
		id="k:%d"%code
		down=e.pressed
	elif e is InputEventJoypadButton:
		if e.device!=_seat or e.button_index not in PAD:return
		code=e.button_index
		id="p:%d:%d"%[_seat,code]
		down=e.pressed
	else:return
	get_viewport().set_input_as_handled()
	if down:
		if _held.has(id):return # Duplicate down can never manufacture an edge.
		_held[id]=true
		if not _focused:
			_blocked[id]=true
			return
	else:
		var pressed_here:=_held.erase(id)
		var excluded:=_blocked.erase(id)
		if not pressed_here or excluded:return
	if not _focused or _blocked.has(id):return
	var begin:bool=(is_key and code==KEY_ENTER) or (not is_key and code==JOY_BUTTON_A and not _begun)
	var reset:bool=(is_key and code==KEY_R) or (not is_key and code==JOY_BUTTON_START)
	var leave:bool=(is_key and code==KEY_ESCAPE) or (not is_key and code==JOY_BUTTON_BACK)
	if begin or reset or leave:
		if down:return # Match the physical release before Start/Reset/Back.
		if reset:_reset()
		elif leave:
			_closing=true
			_clear_inputs()
			var tree:=get_tree()
			var direct:bool=tree.current_scene==self
			close_requested.emit()
			if direct:tree.quit()
		elif not _begun:
			_clear_inputs()
			_begun=true
			queue_redraw()
		return
	if not _begun:return
	if is_key and code in ARROWS:
		_arrow_keys[code]=down
		return
	_input_state.accept_event(e)

func _physics_process(_dt:float)->void:
	if not _manual:advance_tick()

func advance_tick()->bool:
	if not _begun or not _focused or _closing or _lab.body.outcome!="running":return false
	var body:Dictionary=_lab.body
	var frame:Dictionary=_input_state.frame(body,Vector2(body.x,body.y)+Vector2.RIGHT)
	var arrows:=Vector2i(int(_arrow_keys.get(KEY_RIGHT,false))-int(_arrow_keys.get(KEY_LEFT,false)),int(_arrow_keys.get(KEY_DOWN,false))-int(_arrow_keys.get(KEY_UP,false)))
	if arrows!=Vector2i.ZERO:
		frame.aim_x=arrows.x
		frame.aim_y=arrows.y
	frame["lab_version"]=Lab.VERSION
	# E/Y are the stock input adapter's specialty edge, but the only specialty
	# this room forwards is Lab.shoot, never the carrier's Mine.
	frame["shoot"]=frame.action_bits==C.PLACE
	if frame.shoot:frame.action_bits=0
	var result:=Lab.step(_lab,frame)
	if not result.ok:
		push_error("Pathfinder frame refused: "+result.error)
		return false
	_lab=result.state
	_aim=Vector2i(frame.aim_x,frame.aim_y)
	_frames.append(frame.duplicate(true))
	_events.append_array(result.events.duplicate(true))
	queue_redraw()
	return true

func accepted_frames()->Array:return _frames.duplicate(true)
func accepted_events()->Array:return _events.duplicate(true)
func lab_state()->Dictionary:return _lab.duplicate(true)

func _field()->Rect2:
	return Rect2(18,92,maxf(48,size.x-36),maxf(48,size.y-181))

func _world(v:Vector2i)->Vector2:
	return _field().get_center()+Vector2(v-Vector2i(_lab.body.x,_lab.body.y))*0.28

# Detached model consumed by the actual draw; coordinates come only from the
# accepted frame and current projectile, never a lookahead or hit prediction.
func visible_marks()->Dictionary:
	if _lab.is_empty():return {}
	var p:=Vector2i(_lab.body.x,_lab.body.y)
	var hero:=_world(p)
	var m:Dictionary={"aim_world":_aim,"hero":hero,"aim_to":hero+Vector2(_aim).normalized()*34,
		"enemy":_world(Vector2i(_lab.body.enemy_x,_lab.body.enemy_y))}
	if not _lab.shot.is_empty():
		m["shot_world"]=_lab.shot.at
		m["shot"]=_world(_lab.shot.at)
		m["shot_dir"]=Vector2(_lab.shot.delta).normalized()
	return m

func _word(p:Vector2, msg:String, size_px:int, tint:Color=WHITE)->void:
	draw_string(ThemeDB.fallback_font,p,msg,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,tint)

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#101b25"))
	if _lab.is_empty():return
	var field:=_field()
	draw_rect(field,FLOOR)
	draw_rect(field,EDGE,false,1)
	var body:Dictionary=_lab.body
	var m:=visible_marks()
	var z:=C.hazard(body)
	if not z.is_empty():
		var at:=_world(Vector2i(z.x,z.y))
		var warn:=Color("#f87b69") if body.phase=="active" else Color("#bc9a50")
		if z.shape=="disk" and field.grow(-32).has_point(at):
			draw_arc(at,float(z.radius)*0.28,0,TAU,40,warn,2)
		elif z.shape=="strip":
			var half:=Vector2(z.half_x,z.half_y)*0.28
			var overlap:=field.intersection(Rect2(at-half,half*2))
			if overlap.has_area():draw_rect(overlap,warn,false,2)
	if field.has_point(m.enemy):draw_circle(m.enemy,10,TARGET)
	draw_line(m.hero,m.aim_to,PLAYER,2)
	draw_circle(m.aim_to,3,PLAYER)
	draw_circle(m.hero,8,PLAYER)
	if m.has("shot") and field.grow(-7).has_point(m.shot):
		draw_line(m.shot-m.shot_dir*9,m.shot+m.shot_dir*5,SHOT,3)
		draw_circle(m.shot,4,SHOT)
	_word(Vector2(24,32),"СЛЕДОПЫТ  /  ВЫСТРЕЛ НА ХОДУ",22,WHITE)
	_word(Vector2(24,62),"Здоровье: %d  ·  Элитный противник: %d  ·  Кадр: %d"%[body.hp,body.enemy_hp,body.tick],16,WHITE)
	var status:="Стрела в полёте" if m.has("shot") else ("Оружие готово" if body.tick+1>=body.light_ready else "Восстановление оружия")
	if not _begun:status="Enter / A: начать тренировку"
	elif not _focused:status="Пауза  ·  отпусти кнопки перед возвращением"
	elif body.outcome!="running":status="Тренировка окончена  ·  R / Start: заново"
	_word(Vector2(24,size.y-65),status,17,SHOT)
	_word(Vector2(24,size.y-39),"WASD / левый стик: шаг    ·    Стрелки / правый стик: прицел",15,WHITE)
	_word(Vector2(24,size.y-16),"E / Y: выстрел   ·   F / A: удар   ·   Space / B: рывок   ·   R / Start: заново   ·   Esc / Back: выйти",13,WHITE)
