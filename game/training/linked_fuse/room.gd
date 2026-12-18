extends Control
## Standalone source training. The accepted replay owns every simulation state.
signal close_requested
const Fuse:=preload("res://training/linked_fuse/linked_fuse.gd")
const C:=Fuse.C
const Board:=preload("res://training/linked_fuse/board.gd")
const Controls:=preload("res://ui/duel/duel_input.gd")
const LESSON_HZ:=20.0
const LIMIT:=96 # Bounded replay-from-start and a drill, never a full sortie.
const ARROWS:=[KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]
const KEYS:=[KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_E,KEY_F,KEY_SPACE,KEY_ENTER,KEY_R,KEY_ESCAPE,KEY_1,KEY_2,KEY_3,KEY_4]
const PAD:=[JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_START,JOY_BUTTON_BACK,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]
const AXES:=[JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]
const INK:=Color("#eaf3f2")
const QUIET:=Color("#a8c1c5")
const AMBER:=Color("#f0ba70")

var _seat:=0
var _manual:=false
var _begun:=false
var _closing:=false
var _pilot_pad:=false
var _window_out:=false
var _app_out:=false
var _focused:=true
var _held:Dictionary={}
var _blocked:Dictionary={}
var _arrow_keys:Dictionary={}
var _axis_values:Dictionary={"aim":Vector2.ZERO,"move":Vector2.ZERO}
var _need_neutral:Dictionary={}
var _controls:=Controls.new()
var _aim:=Vector2i.RIGHT
var _base:=Fuse.NEUTRAL
var _route:=-1
var _elapsed:=0.0
var _state:Dictionary={}
var _nodes:Array=[]
var _frames:Array=[]
var _events:Array=[]
var _board:Board
var _status:Label
var _placement_line:Label
var _guide:Label
var _menu:HFlowContainer
var _mode_buttons:Dictionary={}
var _route_buttons:Dictionary={}

func configure(seat:int,manual:=false)->bool:
	if is_inside_tree() or seat<0:return false
	_seat=seat
	_manual=manual
	return true

func _words(parent:Container,value:String,points:int,tint:Color)->Label:
	var l:=Label.new()
	l.text=value
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size",points)
	l.add_theme_color_override("font_color",tint)
	parent.add_child(l)
	return l

func _button(title:String,fn:Callable)->Button:
	var b:=Button.new()
	b.text=title
	b.custom_minimum_size.y=39
	b.focus_mode=Control.FOCUS_NONE # Keyboard and pad have explicit release-qualified shortcuts.
	b.pressed.connect(fn)
	_menu.add_child(b)
	return b

func _ready()->void:
	var bg:=ColorRect.new()
	bg.color=Color("#101b25")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var outer:=MarginContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side:String in ["left","right","top","bottom"]:outer.add_theme_constant_override("margin_"+side,14)
	add_child(outer)
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",7)
	outer.add_child(stack)
	_words(stack,"ПОЛИГОН ЛОВЧЕГО   /   СВЯЗУЮЩИЙ ФИТИЛЬ",21,INK)
	_words(stack,"Круг готовится быстрее. Связка перекрывает два пути без забега вперёд, но требует двух установок и не бьёт у концов.",15,QUIET)
	_menu=HFlowContainer.new()
	stack.add_child(_menu)
	_mode_buttons[Fuse.NEUTRAL]=_button("1  Обычная мина",_choose.bind(Fuse.NEUTRAL))
	_mode_buttons[Fuse.UNIQUE]=_button("2  Связка",_choose.bind(Fuse.UNIQUE))
	_route_buttons[-1]=_button("3  Верхний путь",_route_to.bind(-1))
	_route_buttons[1]=_button("4  Нижний путь",_route_to.bind(1))
	_button("Начать  ·  Enter / A",_start.bind(false))
	_board=Board.new()
	_board.clip_contents=true
	_board.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_board.custom_minimum_size.y=230
	_board.size_flags_vertical=Control.SIZE_EXPAND_FILL
	stack.add_child(_board)
	_status=_words(stack,"",17,AMBER)
	_placement_line=_words(stack,"",15,INK)
	_guide=_words(stack,"",15,QUIET)
	_words(stack,"WASD / левый стик или крестовина: движение · стрелки / правый стик: прицел · E / Y: мина · R / Start: заново · Esc / Back: выйти.",14,QUIET)
	_sync_focus()
	_reset()

func _choose(base:String)->void:
	if not _begun and base in [Fuse.NEUTRAL,Fuse.UNIQUE]:
		_base=base
		_refresh()

func _route_to(lane:int)->void:
	if not _begun and lane in [-1,1]:
		_route=lane
		_refresh()

func _clear_inputs()->void:
	for id:Variant in _held:_blocked[id]=true
	for stick:Variant in _axis_values:
		if Controls._quantize(_axis_values[stick])!=Vector2i.ZERO:_need_neutral[stick]=true
	_controls=Controls.new()
	_arrow_keys.clear()
	_elapsed=0.0

func _sync_focus()->void:
	if not is_inside_tree():return
	_focused=not _window_out and not _app_out and (DisplayServer.get_name()=="headless" or get_window().has_focus())
	if not _focused:_clear_inputs()
	_refresh()

func _notification(what:int)->void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT:_window_out=true
		NOTIFICATION_WM_WINDOW_FOCUS_IN:_window_out=false
		NOTIFICATION_APPLICATION_FOCUS_OUT:_app_out=true
		NOTIFICATION_APPLICATION_FOCUS_IN:_app_out=false
		_:return
	_sync_focus()

func _reset()->void:
	_clear_inputs()
	_state=C.initial_state("trapper","quarry_boss",0)
	_frames.clear()
	_events.clear()
	_nodes.clear()
	_aim=Vector2i.RIGHT
	_begun=false
	_refresh()

func _start(pad:bool)->void:
	if _begun or not _focused or _closing:return
	_clear_inputs()
	_pilot_pad=pad
	_begun=true
	_refresh()

func _leave()->void:
	if _closing:return
	_closing=true
	_clear_inputs()
	_refresh()
	close_requested.emit()
	if get_tree().current_scene==self:get_tree().quit()

func _axis_motion(e:InputEventJoypadMotion)->void:
	if e.device!=_seat or e.axis not in AXES or not is_finite(e.axis_value) or absf(e.axis_value)>1.0:return
	var role:="move" if e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y] else "aim"
	var pos:Vector2=_axis_values[role]
	if e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_RIGHT_X]:pos.x=e.axis_value
	else:pos.y=e.axis_value
	_axis_values[role]=pos
	if Controls._quantize(pos)==Vector2i.ZERO:_need_neutral.erase(role)
	elif not _focused or not _begun or not _pilot_pad:_need_neutral[role]=true
	if _focused and _begun and _pilot_pad and not _need_neutral.has(role):
		if role=="move":_controls.motion=pos
		else:_controls.stick=pos
	_refresh()
	get_viewport().set_input_as_handled()

func _input(e:InputEvent)->void:
	if _state.is_empty() or _closing:return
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
		if _held.has(id):return
		_held[id]=true
		if not _focused:
			_blocked[id]=true
			return
	else:
		var had:=_held.erase(id)
		var excluded:=_blocked.erase(id)
		if not had or excluded:return
	if not _focused or _blocked.has(id):return
	var reset:bool=code==(KEY_R if is_key else JOY_BUTTON_START)
	var leave:bool=code==(KEY_ESCAPE if is_key else JOY_BUTTON_BACK)
	if reset or leave:
		if not down:
			if leave:_leave()
			else:_reset()
		return
	if not _begun:
		if down:return
		if is_key:
			match code:
				KEY_1:_choose(Fuse.NEUTRAL)
				KEY_2:_choose(Fuse.UNIQUE)
				KEY_3:_route_to(-1)
				KEY_4:_route_to(1)
				KEY_ENTER:_start(false)
		else:
			match code:
				JOY_BUTTON_X:_choose(Fuse.NEUTRAL if _base==Fuse.UNIQUE else Fuse.UNIQUE)
				JOY_BUTTON_Y:_route_to(-_route)
				JOY_BUTTON_A:_start(true)
		return
	if is_key==_pilot_pad:return
	if is_key and code in ARROWS:
		_arrow_keys[code]=down
		_refresh()
		return
	_controls.accept_event(e)
	_refresh()

func _physics_process(dt:float)->void:
	if _manual or not _begun or not _focused or _closing:return
	_elapsed+=dt
	if _elapsed>=1.0/LESSON_HZ:
		_elapsed=fmod(_elapsed,1.0/LESSON_HZ)
		advance_tick()

func _frame_for(inputs:Controls)->Dictionary:
	var f:=inputs.frame(_state,Vector2(_state.x+1,_state.y))
	var a:=Controls._quantize(inputs.stick) if _pilot_pad else Vector2i(
		int(_arrow_keys.get(KEY_RIGHT,false))-int(_arrow_keys.get(KEY_LEFT,false)),
		int(_arrow_keys.get(KEY_DOWN,false))-int(_arrow_keys.get(KEY_UP,false)))
	if a==Vector2i.ZERO:a=Vector2i.RIGHT
	f.aim_x=a.x
	f.aim_y=a.y
	return f

# A detached view of the next legal placement command, not a forced frame:
# Controls.frame consumes pending presses, so a private copy supplies the HUD.
func placement_readiness()->Dictionary:
	if not _begun or _state.is_empty():return {"why":"menu"}
	var t:int=_state.tick+1
	if not _focused:return {"why":"pause","tick":t}
	if _closing or _state.outcome!="running" or _frames.size()>=LIMIT:return {"why":"finished","tick":t}
	if t<_state.dash_until:return {"why":"dash","tick":t,"until":_state.dash_until}
	if t<_state.mine_ready:return {"why":"cooldown","tick":t,"until":_state.mine_ready}
	if _state.prev_action==C.PLACE:return {"why":"rearm","tick":t}
	var live_nodes:Array=_nodes
	if not live_nodes.is_empty() and t>=live_nodes[0].placed+Fuse.LIFETIME:live_nodes=[]
	if (live_nodes.size()==2 and _base==Fuse.UNIQUE) or (_base==Fuse.NEUTRAL and _state.mine_placed>=0):
		return {"why":"occupied","tick":t}
	var shadow:=Controls.new()
	shadow.held=_controls.held.duplicate()
	shadow.buttons=_controls.buttons.duplicate()
	shadow.pending=_controls.pending.duplicate()
	shadow.motion=_controls.motion
	shadow.stick=_controls.stick
	var f:=_frame_for(shadow)
	var move:=C._vector(f.move_x,f.move_y,24,17)
	var at:=Vector2i(clampi(_state.x+move.x,-C.LIMIT,C.LIMIT),clampi(_state.y+move.y,-C.LIMIT,C.LIMIT))
	var offset:=C._vector(f.aim_x,f.aim_y,128,91)
	var point:=Vector2i(clampi(at.x+offset.x,-C.LIMIT,C.LIMIT),clampi(at.y+offset.y,-C.LIMIT,C.LIMIT))
	if _base==Fuse.UNIQUE and live_nodes.size()==1:
		var span:int=(point-live_nodes[0].position).length_squared()
		if span<Fuse.MIN_SPAN*Fuse.MIN_SPAN or span>Fuse.MAX_SPAN*Fuse.MAX_SPAN:
			return {"why":"span","tick":t,"point":point}
	return {"why":"position","tick":t,"point":point}

func _placement_words(p:Dictionary)->String:
	match p.why:
		"pause":return "Постановка недоступна на паузе."
		"finished":return "Постановка недоступна: сравнение завершено."
		"dash":return "Во время рывка поставить нельзя: рывок до t%d."%p.until
		"cooldown":return "Перезарядка постановки: не раньше t%d."%p.until
		"rearm":return "Отпустите E / Y на один такт, затем нажмите снова."
		"occupied":return "Ловушка уже стоит. Пока она не исчезла, новой не будет."
		"span":return "При текущем движении и прицеле длина недопустима: нужны %d–%d ед. между узлами."%[Fuse.MIN_SPAN,Fuse.MAX_SPAN]
		"position":return "При текущем движении и прицеле допустимая точка на t%d: (%d, %d)."%[p.tick,p.point.x,p.point.y]
	return ""

func advance_tick()->bool:
	if not _begun or not _focused or _closing or _state.outcome!="running" or _frames.size()>=LIMIT:return false
	var f:=_frame_for(_controls)
	var tape:=_frames.duplicate()
	tape.append(f)
	var proof:=Fuse.replay(selected_offer(),tape)
	if not proof.ok:
		push_error("Linked Fuse training input refused: "+proof.error)
		return false
	var last:Dictionary=proof.trace.back()
	_frames=tape
	_state=proof.state
	_nodes=last.get("nodes",[]).duplicate(true)
	_events.append_array(last.events.duplicate(true))
	_aim=Vector2i(f.aim_x,f.aim_y)
	_refresh()
	return true

func selected_offer()->Dictionary:return Fuse.training_offer(_base)
func selected_route()->int:return _route
func accepted_frames()->Array:return _frames.duplicate(true)
func accepted_events()->Array:return _events.duplicate(true)
func accepted_state()->Dictionary:return _state.duplicate(true)
func visible_marks()->Dictionary:return _board.marks()

func _paint_model()->Dictionary:
	var model:={"kind":"none","route":_route,"hero":Vector2i(_state.x,_state.y),"enemy":Vector2i(_state.enemy_x,_state.enemy_y),
		"aim":_aim,"nodes":[],"hazard":C.hazard(_state),"radius":0,"armed":false,"armed_at":-1}
	if _base==Fuse.UNIQUE:
		if not _nodes.is_empty():model.kind="fuse"
		for n:Dictionary in _nodes:model.nodes.append(n.position)
		if _nodes.size()==2:model.armed_at=_nodes[1].placed+C.MINE_ARM
	else:
		var g:=C.mine_geometry(_state)
		if not g.is_empty():
			model.kind="disk"
			model.nodes.append(Vector2i(g.x,g.y))
			model.radius=g.radius
			model.armed_at=g.armed_tick
	model.armed=model.armed_at>0 and _state.tick>=model.armed_at
	return model

func _refresh()->void:
	if not is_instance_valid(_status) or _state.is_empty():return
	_menu.visible=not _begun
	for k:Variant in _mode_buttons:
		_mode_buttons[k].modulate=Color.WHITE if _base==k else Color("#a1b5b8")
	for k:Variant in _route_buttons:
		_route_buttons[k].modulate=Color.WHITE if _route==k else Color("#a1b5b8")
	var marks:=_paint_model()
	_board.present(marks)
	var route:="верхний" if _route<0 else "нижний"
	var chosen:="Связка" if _base==Fuse.UNIQUE else "Обычная мина"
	if not _begun:
		_status.text="%s  /  %s путь  ·  учебный темп 20 тактов/с"%[chosen,route]
		_placement_line.hide()
		_guide.text="1/2 или X: вид мины · 3/4 или Y: подсказка пути. Путь не управляет героем или боссом."
		return
	var hit:=0
	for e:Dictionary in _events:
		if e.kind=="damage" and e.target==C.ENEMY and e.skill_id in ["mine",Fuse.RULE]:hit+=e.amount
	var clock:="Ловушки на поле нет"
	if marks.nodes.size()==1 and _base==Fuse.UNIQUE:
		clock="Первый узел стоит один"
	elif marks.armed_at>0:
		clock="Взведено: контакт со следующего такта" if _state.tick==marks.armed_at \
			else "Взведено: цель должна пересечь линию" if marks.armed and _base==Fuse.UNIQUE \
			else "Взведено: нужен вход в круг" if marks.armed else "Взвод до t%d"%marks.armed_at
	_status.text="%s  ·  t%d / %d  ·  %s  ·  урон ловушкой: %d  ·  HP %d"%[chosen,_state.tick,LIMIT,clock,hit,_state.hp]
	_placement_line.text=_placement_words(placement_readiness())
	_placement_line.show()
	if not _focused:_guide.text="Пауза: окно не в фокусе."
	elif _state.tick>=LIMIT or _state.outcome!="running":_guide.text="Сравнение закончено. R / Start возвращает к выбору."
	elif _base==Fuse.UNIQUE and _state.tick<25:_guide.text="Для сравнения: прицельтесь вверх и поставьте узел; второй — вниз с t25. При установке не нужно двигаться."
	else:
		var keys:="A + W / влево-вверх" if _route<0 else "A + S / влево-вниз"
		_guide.text="Подсказка: с t26 %s семь тактов, затем влево. Обычная мина может перехватить раньше после забега."%keys
