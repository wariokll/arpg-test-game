extends Control
## Standalone Pathfinder training viewport. Never mounts a campaign or store.
signal close_requested
const Lab := preload("res://training/pathfinder_shot/shot_lab.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const Art := preload("res://training/pathfinder_shot/pixel_ranger.gd")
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
const STICK_DEADZONE := 0.3 # Same radial test as Controls._quantize and the opt-in Spillway.

var _lab:Dictionary={}
var _frames:Array=[]
var _events:Array=[]
var _input_state:=Controls.new()
var _aim:=Vector2i.RIGHT
var _arrow_keys:Dictionary={}
var _held:Dictionary={}
var _blocked:Dictionary={}
var _sticks:Dictionary={"move":Vector2.ZERO,"aim":Vector2.ZERO}
var _until_neutral:Dictionary={}
var _seat:=0
var _manual:=false
var _focused:=true
var _window_blurred:=false
var _app_blurred:=false
var _begun:=false
var _closing:=false
var _art_launch:=-1
var _art_launch_aim:=Vector2i.RIGHT
var _art_bow_ready:=0
var _art_stride:=0
var _art_moving:=false

func configure(seat:int,manual:=false)->bool:
	if is_inside_tree() or seat<0:return false
	_seat=seat
	_manual=manual
	return true

func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	_sync_focus()
	_reset()

func _clear_inputs()->void:
	for id:Variant in _held:_blocked[id]=true
	for stick:Variant in _sticks:
		var pos:Vector2=_sticks[stick]
		if not _neutral(pos):_until_neutral[stick]=true
	_input_state=Controls.new()
	_arrow_keys.clear()

func _reset()->void:
	_clear_inputs()
	_lab=Lab.start()
	_frames.clear()
	_events.clear()
	_aim=Vector2i.RIGHT
	_art_launch=-1
	_art_launch_aim=Vector2i.RIGHT
	_art_bow_ready=0
	_art_stride=0
	_art_moving=false
	_begun=false
	queue_redraw()

func _neutral(pos:Vector2)->bool:
	return pos.is_finite() and pos.length_squared()<STICK_DEADZONE*STICK_DEADZONE

func _sync_focus()->void:
	_focused=not _window_blurred and not _app_blurred and is_inside_tree() and (DisplayServer.get_name()=="headless" or get_window().has_focus())
	if not _focused:_clear_inputs()
	if is_inside_tree():queue_redraw()

func _notification(what:int)->void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT:_window_blurred=true
		NOTIFICATION_WM_WINDOW_FOCUS_IN:_window_blurred=false
		NOTIFICATION_APPLICATION_FOCUS_OUT:_app_blurred=true
		NOTIFICATION_APPLICATION_FOCUS_IN:_app_blurred=false
		_:return
	_sync_focus()

func _axis_motion(e:InputEventJoypadMotion)->void:
	if e.device!=_seat or e.axis not in AXES or not is_finite(e.axis_value) or absf(e.axis_value)>1.0:return
	var kind:="move" if e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y] else "aim"
	var pos:Vector2=_sticks[kind]
	if e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_RIGHT_X]:pos.x=e.axis_value
	else:pos.y=e.axis_value
	_sticks[kind]=pos
	var neutral:=_neutral(pos)
	if neutral:_until_neutral.erase(kind)
	elif not _focused or not _begun:_until_neutral[kind]=true
	if _focused and _begun and not _until_neutral.has(kind):
		# Hardware sends one coordinate at a time; the input adapter was
		# cleared together. Forward the complete sampled pair on every update.
		if kind=="move":_input_state.motion=pos
		else:_input_state.stick=pos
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
	var prior:=Vector2i(body.x,body.y)
	_lab=result.state
	_aim=Vector2i(frame.aim_x,frame.aim_y)
	var walk:=Vector2i(_lab.body.x,_lab.body.y)-prior
	_art_moving=walk!=Vector2i.ZERO
	_art_stride=posmod(_art_stride+maxi(absi(walk.x),absi(walk.y)),144)
	for e:Dictionary in result.events:
		if e.kind=="launch" and e.source==C.PLAYER and e.skill_id=="pathfinder_shot":
			_art_launch=e.tick
			_art_launch_aim=_aim
			_art_bow_ready=_lab.body.light_ready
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

# Clip a display segment using the same parameter on both coordinates.
# This is only viewport geometry; the Lab owns the exact integer collision.
static func _clip_segment(a:Vector2,b:Vector2,rect:Rect2)->PackedVector2Array:
	var delta:=b-a
	var lo:=0.0
	var hi:=1.0
	for axis:int in range(2):
		var d:float=delta[axis]
		if is_zero_approx(d):
			if a[axis]<rect.position[axis] or a[axis]>rect.end[axis]:return PackedVector2Array()
			continue
		var first:float=(rect.position[axis]-a[axis])/d
		var last:float=(rect.end[axis]-a[axis])/d
		lo=maxf(lo,minf(first,last))
		hi=minf(hi,maxf(first,last))
		if lo>hi:return PackedVector2Array()
	return PackedVector2Array([a+delta*lo,a+delta*hi])

# Detached model consumed by the actual draw; coordinates come only from the
# accepted frame and current projectile, never a lookahead or hit prediction.
func visible_marks()->Dictionary:
	if _lab.is_empty():return {}
	var p:=Vector2i(_lab.body.x,_lab.body.y)
	var hero:=_world(p)
	var start:=_world(Vector2i(-C.LIMIT,-C.LIMIT))
	var end:=_world(Vector2i(C.LIMIT,C.LIMIT))
	var arena:=Rect2(start,end-start)
	var field:=_field()
	var area:=field.intersection(arena)
	var corners:Array[Vector2]=[start,Vector2(end.x,start.y),end,Vector2(start.x,end.y)]
	var lines:Array=[]
	for i:int in range(4):
		var line:=_clip_segment(corners[i],corners[(i+1)%4],field)
		if line.size()==2 and not line[0].is_equal_approx(line[1]):lines.append(line)
	var desired:=hero+Vector2(_aim).normalized()*34
	var clipped:=_clip_segment(hero,desired,area)
	var aim_to:Vector2=clipped[1] if clipped.size()==2 else hero
	var m:Dictionary={"aim_world":_aim,"hero":hero,"aim_to":aim_to,"aim_clipped":not aim_to.is_equal_approx(desired),
		"enemy":_world(Vector2i(_lab.body.enemy_x,_lab.body.enemy_y)),"arena_bounds":arena,"arena_clip":area,"boundary_lines":lines}
	if not _lab.shot.is_empty():
		m["shot_world"]=_lab.shot.at
		m["shot"]=_world(_lab.shot.at)
		m["shot_dir"]=Vector2(_lab.shot.delta).normalized()
	return m

# Temporal weapon slot for the next accepted frame; it does not predict
# contacts. A held laboratory request still needs a neutral frame.
func _next_weapon_phase()->String:
	var body:Dictionary=_lab.body
	var next:int=body.tick+1
	# Lab returns the Core terminal before it can create a new projectile.
	if next>=C.MAX_TICK:return "last"
	if not _lab.shot.is_empty():return "flight"
	if next<body.dash_until:return "dash"
	if next<body.light_ready:return "recover"
	if _lab.shoot_held:return "rearm"
	return "ready"

func weapon_caption()->String:
	if not _begun:return "Enter / A: начать тренировку"
	if not _focused:return "Пауза  ·  отпусти кнопки и стики"
	if _lab.body.outcome!="running":return "Тренировка окончена  ·  R / Start: заново"
	match _next_weapon_phase():
		"last":return "Последний такт  ·  новый выстрел недоступен"
		"flight":return "Стрела в полёте"
		"dash":return "Рывок  ·  оружие недоступно"
		"recover":return "Восстановление оружия"
		"rearm":return "Выстрел: нужен новый нажим"
	return "Оружие готово"

# Display-only channel. A taut ready stance is not a windup or extra action.
# Static mode drops only the decorative gait, never the accepted pose.
func pixel_marks(m:Dictionary,motion:=true)->Dictionary:
	if m.is_empty():return {}
	var p:Dictionary=_lab.body
	var t:int=p.tick
	var pose:="carry"
	var facing:Vector2i=m.aim_world
	if _begun and p.outcome=="running":
		var age:=t-_art_launch
		if _art_launch>=0 and age>=0 and age<2:
			pose="release"
			facing=_art_launch_aim
		elif _art_launch>=0 and t+1<_art_bow_ready:
			pose="recover"
		elif _next_weapon_phase()=="ready":
			pose="brace"
	var gait:=0
	if motion and _art_moving:
		gait=-1 if _art_stride<72 else 1
	var area:Rect2=m.arena_clip
	var bolt:Array=[]
	if m.has("shot") and area.grow(0.01).has_point(m.shot):
		bolt=Art.arrow(m.shot,m.shot_dir,area)
	return {"pose":pose,"facing":facing,"gait":gait,
		"hero":Art.hero(m.hero,facing,pose,gait,area),"arrow":bolt}

func _draw_inside(a:Vector2,b:Vector2,area:Rect2,color:Color,width:float)->void:
	var line:=_clip_segment(a,b,area)
	if line.size()==2 and not line[0].is_equal_approx(line[1]):draw_line(line[0],line[1],color,width)

func _word(p:Vector2, msg:String, size_px:int, tint:Color=WHITE)->void:
	draw_string(ThemeDB.fallback_font,p,msg,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,tint)

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#101b25"))
	if _lab.is_empty():return
	var field:=_field()
	draw_rect(field,Color("#0b151d"))
	var body:Dictionary=_lab.body
	var m:=visible_marks()
	var area:Rect2=m.arena_clip
	draw_rect(area,FLOOR)
	var pixels:=pixel_marks(m)
	# Paint under the actual warning and board edge, never at the expense of those cues.
	for op:Array in pixels.hero:draw_rect(op[0],op[1])
	var z:=C.hazard(body)
	if not z.is_empty():
		var at:=_world(Vector2i(z.x,z.y))
		var warn:=Color("#f87b69") if body.phase=="active" else Color("#bc9a50")
		if z.shape=="disk":
			var radius:float=float(z.radius)*0.28
			var p0:=at+Vector2.RIGHT*radius
			for i:int in range(1,41):
				var p1:=at+Vector2.from_angle(TAU*float(i)/40.0)*radius
				_draw_inside(p0,p1,area,warn,2)
				p0=p1
		elif z.shape=="strip":
			var half:=Vector2(z.half_x,z.half_y)*0.28
			var overlap:=area.intersection(Rect2(at-half,half*2))
			if overlap.has_area():draw_rect(overlap,warn,false,2)
	for wall:PackedVector2Array in m.boundary_lines:draw_line(wall[0],wall[1],EDGE,2)
	if area.grow(0.01).has_point(m.enemy):draw_circle(m.enemy,10,TARGET)
	if not m.hero.is_equal_approx(m.aim_to):draw_line(m.hero,m.aim_to,PLAYER,2)
	if not m.aim_clipped and area.grow(-3).has_point(m.aim_to):draw_circle(m.aim_to,3,PLAYER)
	for op:Array in pixels.arrow:draw_rect(op[0],op[1])
	_word(Vector2(24,32),"СЛЕДОПЫТ  /  ВЫСТРЕЛ НА ХОДУ",22,WHITE)
	_word(Vector2(24,62),"Здоровье: %d  ·  Элитный противник: %d  ·  Кадр: %d"%[body.hp,body.enemy_hp,body.tick],16,WHITE)
	_word(Vector2(24,size.y-65),weapon_caption(),17,SHOT)
	_word(Vector2(24,size.y-39),"WASD / левый стик: шаг    ·    Стрелки / правый стик: прицел",15,WHITE)
	_word(Vector2(24,size.y-16),"E / Y: выстрел   ·   F / A: удар   ·   Space / B: рывок   ·   R / Start: заново   ·   Esc / Back: выйти",13,WHITE)
