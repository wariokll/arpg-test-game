extends Control
signal close_requested
const S:=preload("./spillway.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Adapter:=preload("res://ui/duel/duel_input.gd")
const INK:=Color("#f1ece0")
const EDGE:=Color("#8bcac8")
const WATER:=Color("#304e60")
const WARN:=Color("#efc76f")
const HURT:=Color("#e6a188")
const FLOOR:=Color("#222e3d")
const TRACK:=Color("#344558")
const PX:=0.52
const CENTER:=Vector2(400,295)
var state:Dictionary={}
var input:=Adapter.new()
var begun:=false
var focused:=true
var manual:=false
var closing:=false
var device:=0
var armed:=false
var blocked_dash:Dictionary={}
var last_events:Array=[]
var _accepted_frames:Array=[]
func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	if DisplayServer.get_name()!="headless":focused=get_window().has_focus()
func setup(origin:String,pad_device:=0,is_manual:=false)->bool:
	if not state.is_empty() or pad_device<0:return false
	state=S.initial(origin)
	if state.is_empty():return false
	device=pad_device
	manual=is_manual
	queue_redraw()
	return true
func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		focused=false
		quiesce()
	elif what==NOTIFICATION_WM_WINDOW_FOCUS_IN:focused=true
func quiesce()->void:
	for slot:int in [KEY_SPACE,JOY_BUTTON_B]:
		if input.held.get(slot,false) or input.buttons.get(slot,false):blocked_dash[slot]=true
	input=Adapter.new()
func _input(e:InputEvent)->void:
	var confirm:=false
	var exit:=false
	var valid:=false
	var dash:=-1
	var down:=false
	if e is InputEventKey:
		var sc:int=e.physical_keycode if e.physical_keycode!=0 else e.keycode
		confirm=sc==KEY_ENTER
		exit=sc==KEY_ESCAPE
		valid=sc in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_LEFT,KEY_DOWN,KEY_RIGHT,KEY_SPACE]
		dash=KEY_SPACE if sc==KEY_SPACE else -1
		down=e.pressed
		if e.echo:return
	elif e is InputEventJoypadButton and e.device==device:
		confirm=e.button_index==JOY_BUTTON_A
		exit=e.button_index==JOY_BUTTON_BACK
		valid=e.button_index in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_B]
		dash=JOY_BUTTON_B if e.button_index==JOY_BUTTON_B else -1
		down=e.pressed
	elif e is InputEventJoypadMotion and e.device==device:
		valid=e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]
	if dash!=-1:
		if not down:blocked_dash.erase(dash)
		elif not focused or not begun:blocked_dash[dash]=true
		elif blocked_dash.has(dash):return
	if not focused or closing or state.is_empty():return
	if exit and down:
		closing=true
		quiesce()
		close_requested.emit()
		return
	if confirm and not begun:
		if down:armed=true
		elif armed:
			begun=true
			quiesce()
			queue_redraw()
		return
	if valid and begun and state.result=="running":
		input.accept_event(e)
		get_viewport().set_input_as_handled()
func _physics_process(_dt:float)->void:
	if not manual:step()
func step()->bool:
	if not begun or not focused or closing or state.is_empty() or state.result!="running":return false
	var f:=input.frame(state.body,Vector2(state.body.x,state.body.y)+Vector2.RIGHT)
	var r:=S.advance(state,f)
	if not r.ok:return false
	_accepted_frames.append(f.duplicate(true))
	state=r.state
	last_events=r.events
	queue_redraw()
	return true
func accepted_frames()->Array:
	return _accepted_frames.duplicate(true)
func paint_state()->Dictionary:
	return {} if state.is_empty() else S.projection(state)
func word(at:Vector2,text:String,font_size:int=17,tone:Color=INK)->void:
	draw_string(ThemeDB.fallback_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,tone)
func world(x:int,y:int)->Vector2:
	return (CENTER+Vector2(x,y)*PX).round()
func _draw()->void:
	var fit:=minf(size.x/800.0,size.y/600.0)
	var a:=paint_state()
	if fit<=0 or a.is_empty():return
	draw_set_transform((size-Vector2(800,600)*fit)*0.5,0,Vector2.ONE*fit)
	draw_rect(Rect2(0,0,800,600),Color("#151d27"))
	word(Vector2(24,43),"СБРОС  /  УЧЕБНЫЙ ПЕРЕХОД",25)
	word(Vector2(24,78),"Выйдите через восточную арку. Поток можно переждать или обойти.",18)
	var br:=Rect2(world(-S.HALF_X,-S.HALF_Y),world(S.HALF_X,S.HALF_Y)-world(-S.HALF_X,-S.HALF_Y))
	draw_rect(br,FLOOR)
	draw_rect(br,EDGE,false,2)
	var z:Dictionary=a.water.zone
	var r:=Rect2(world(-z.half_x,-z.half_y),world(z.half_x,z.half_y)-world(-z.half_x,-z.half_y))
	draw_rect(r,WATER)
	for y:int in [126,-126]:
		var y_px:=world(0,y).y
		draw_line(Vector2(br.position.x+20,y_px),Vector2(br.end.x-20,y_px),TRACK,4,false)
	match a.water.phase:
		"warning":
			draw_rect(r,WARN,false,3)
			for x:int in range(int(r.position.x)+4,int(r.end.x)-8,14):
				draw_rect(Rect2(x,r.position.y+7,7,3),INK)
				draw_rect(Rect2(x,r.end.y-10,7,3),INK)
		"active":
			draw_rect(r,HURT,false,4)
			for y:int in range(int(r.position.y)+8,int(r.end.y)-8,14):
				draw_line(Vector2(r.position.x+6,y),Vector2(r.end.x-6,y),INK,2,false)
		_:
			draw_rect(r,TRACK,false,2)
	var exit:=Rect2(world(a.exit_min_x,-a.exit_half_y),world(S.HALF_X,a.exit_half_y)-world(a.exit_min_x,-a.exit_half_y))
	draw_rect(exit,EDGE,false,3)
	draw_circle(world(a.x,a.y),8,INK)
	var phase:String={"warning":"Уровень воды растёт","active":"Поток!","calm":"Пауза между волнами"}.get(a.water.phase,"")
	word(Vector2(24,420),"Здоровье: %s    Рывок: %s    %s"%[a.hp,"готов" if a.tick+1>=a.dash_ready else "восстанавливается",phase])
	var status: String={"crossed":"Арка достигнута","death":"Поток сбил вас с ног","timeout":"Переход не завершён"}.get(a.result,"")
	if not begun:status="Enter / A: начать переход"
	if not status.is_empty():word(Vector2(24,467),status,21,EDGE)
	word(Vector2(24,548),"WASD / стрелки или стик / крестовина: движение · Пробел / B: рывок",16)
	word(Vector2(24,576),"Esc / Back: выйти из тренировки",15,EDGE)
