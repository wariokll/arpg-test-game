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
func _water_rect(a:Dictionary)->Rect2:
	var z:Dictionary=a.water.zone
	var p:=world(z.x-z.half_x,z.y-z.half_y)
	return Rect2(p,world(z.x+z.half_x,z.y+z.half_y)-p)

static func _phase_rim(r:Rect2,kind:String)->Array[Rect2]:
	var parts:Array[Rect2]=[]
	var p:=r.position
	var w:=int(r.size.x)
	var h:=int(r.size.y)
	if kind=="warning":
		for x:int in range(0,w,14):
			var n:=mini(8,w-x)
			parts.append(Rect2(p.x+x,p.y,n,2))
			parts.append(Rect2(p.x+x,r.end.y-2,n,2))
		for y:int in range(2,h-2,14):
			var n:=mini(8,h-2-y)
			parts.append(Rect2(p.x,p.y+y,2,n))
			parts.append(Rect2(r.end.x-2,p.y+y,2,n))
	elif kind=="active":
		parts.append(Rect2(p.x,p.y,w,3))
		parts.append(Rect2(p.x,r.end.y-3,w,3))
		parts.append(Rect2(p.x,p.y+3,3,h-6))
		parts.append(Rect2(r.end.x-3,p.y+3,3,h-6))
	return parts

func _masonry(br:Rect2,mouth:Rect2)->void:
	var stone:=Color("#445668")
	draw_rect(mouth,Color("#2d4050"))
	for y:float in [br.position.y-7,br.end.y+2]:
		draw_rect(Rect2(br.position.x,y,br.size.x,5),Color("#182532"))
		for x:int in range(int(br.position.x)+4,int(br.end.x)-16,24):
			draw_rect(Rect2(x,y,15,3),stone)
			draw_rect(Rect2(x+2,y+3,11,2),stone)
	draw_rect(Rect2(br.position.x,br.position.y,2,br.size.y),stone)
	draw_rect(Rect2(br.end.x-2,br.position.y,2,mouth.position.y-br.position.y),stone)
	draw_rect(Rect2(br.end.x-2,mouth.end.y,2,br.end.y-mouth.end.y),stone)
	for y:float in [mouth.position.y-5,mouth.end.y]:
		draw_rect(Rect2(br.end.x-4,y,13,5),stone)
		draw_rect(Rect2(br.end.x-3,y+1,8,2),EDGE)

func _spill_bed(r:Rect2,kind:String)->void:
	draw_rect(r,WATER)
	for x:int in range(int(r.position.x)+6,int(r.end.x)-14,20):
		draw_rect(Rect2(x,r.position.y+4,11,3),Color("#203947"))
		draw_rect(Rect2(x+3,r.end.y-7,11,3),Color("#203947"))
	if kind=="active":
		for y:int in range(int(r.position.y)+13,int(r.end.y)-10,17):
			for x:int in range(int(r.position.x)+9,int(r.end.x)-14,27):
				draw_rect(Rect2(x,y,7,2),Color("#aac1be"))
				draw_rect(Rect2(x+4,y+2,8,2),Color("#748f9a"))

func _room_caption()->String:
	return "СБРОС  /  УЧЕБНЫЙ ПЕРЕХОД"

func _room_footer()->String:
	return "Esc / Back: выйти из тренировки"

func _room_start()->String:
	return "Enter / A: начать переход"

func _draw()->void:
	var fit:=minf(size.x/800.0,size.y/600.0)
	var a:=paint_state()
	if fit<=0 or a.is_empty():return
	draw_set_transform((size-Vector2(800,600)*fit)*0.5,0,Vector2.ONE*fit)
	draw_rect(Rect2(0,0,800,600),Color("#151d27"))
	word(Vector2(24,43),_room_caption(),25)
	word(Vector2(24,78),"Выйдите через восточную арку. Поток можно переждать или обойти.",18)
	var br:=Rect2(world(-S.HALF_X,-S.HALF_Y),world(S.HALF_X,S.HALF_Y)-world(-S.HALF_X,-S.HALF_Y))
	draw_rect(br,FLOOR)
	var r:=_water_rect(a)
	var mouth:=Rect2(world(a.exit_min_x,-a.exit_half_y),world(S.HALF_X,a.exit_half_y)-world(a.exit_min_x,-a.exit_half_y))
	_masonry(br,mouth)
	var kind:String=a.water.phase
	_spill_bed(r,kind)
	for y:int in [126,-126]:
		var y_px:=world(0,y).y
		for px:int in range(int(br.position.x)+20,int(br.end.x)-26,24):
			draw_rect(Rect2(px,y_px,13,3),TRACK)
	draw_circle(world(a.x,a.y),8,INK)
	for part:Rect2 in _phase_rim(r,kind):draw_rect(part,WARN if kind=="warning" else HURT)
	var phase:String={"warning":"Уровень воды растёт","active":"Поток!","calm":"Пауза между волнами"}.get(a.water.phase,"")
	word(Vector2(24,420),"Здоровье: %s    Рывок: %s    %s"%[a.hp,"готов" if a.tick+1>=a.dash_ready else "восстанавливается",phase])
	var status: String={"crossed":"Арка достигнута","death":"Поток сбил вас с ног","timeout":"Переход не завершён"}.get(a.result,"")
	if not begun:status=_room_start()
	if not status.is_empty():word(Vector2(24,467),status,21,EDGE)
	word(Vector2(24,548),"WASD / стрелки или стик / крестовина: движение · Пробел / B: рывок",16)
	word(Vector2(24,576),_room_footer(),15,EDGE)
