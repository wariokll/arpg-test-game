extends Control
## A disposable zero-kit practice room. The only exit signal carries no result.
signal closed
const Camp:=preload("camp_return.gd")
const Study:=preload("study.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const A:=preload("res://core/expedition/authority.gd")
const Arena:=preload("res://ui/duel/duel_arena.gd")
const OrdinaryInput:=preload("res://ui/duel/duel_input.gd")
const QSkin:=preload("res://ui/quarry/skin.gd")
const Opening:=preload("room_opening.gd")
const Journal:=preload("room_journal.gd")
const FORMAT:=Opening.FORMAT
const COHORT_RULES:=Opening.COHORT_RULES
const COHORT_INITIAL:=Opening.COHORT_INITIAL
const COHORT:=Opening.COHORT
const DT:=1.0/60.0
const KEY_INPUT:=[KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_LEFT,KEY_DOWN,KEY_RIGHT,KEY_E,KEY_F,KEY_SPACE]
const PAD_INPUT:=[JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_Y,
	JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_RIGHT]
const HINT:="E / Y — мина  ·  C / RB — перетяжка  ·  WASD / левый стик — ход  ·  мышь / правый стик — прицел"
const HELP:="N / LB — один такт  ·  T / Start — ход или пауза  ·  Esc / Back — назад  ·  Space / B — рывок"

class Marker extends Control:
	var arena:Control
	var model:Dictionary={}

	func show_model(data:Dictionary)->void:
		model=data.duplicate(true)
		queue_redraw()

	func _draw()->void:
		if not is_instance_valid(arena) or arena.snapshot.is_empty():return
		if model.has("destination"):
			_arrow(model.destination,QSkin.ICE,false)
		if model.has("movement"):
			_arrow(model.movement,QSkin.AMBER,true)

	func _arrow(data:Dictionary,col:Color,accepted:bool)->void:
		var a:Vector2=arena.screen_point(Vector2(data.from))
		var b:Vector2=arena.screen_point(Vector2(data.to))
		if a==b:return
		var forward:Vector2=a.direction_to(b)
		var side:=forward.orthogonal()
		draw_dashed_line(a,b,col,2.1 if accepted else 1.5,4.0)
		draw_line(b,b-forward*9+side*4,col,2.0)
		draw_line(b,b-forward*9-side*4,col,2.0)
		if not accepted:
			draw_arc(b,7,0,TAU,14,col,1.3,true)

var _binding:Variant
var _source:Dictionary={}
var _closed_journal_pin:Dictionary={}
var _input_adapter:=OrdinaryInput.new()
var _special:Dictionary={}
var _queued:=false
var _running:=false
var _app_focused:=true
var _rearm_hint:=false
const REARM_HINT:="Отпустите C/RB. Если отпускали вне окна, нажмите и отпустите ещё раз."
var _clock:=0.0
var _closing:=false
var _pad_device:=0
var _reduce:=true
var _model:Dictionary={}
var _last_transfer:Dictionary={}
var _last_frame:Dictionary={}
var _last_events:Array=[]
var _last_study:Dictionary={}
var _feedback:=""
var _arena:Control
var _marker:Marker
var _status:Label
var _clock_label:Label
var _mine_label:Label
var _action_label:Label
var _event_label:Label
var _play_button:Button
var _step_button:Button
var _back_button:Button

## Only a trusted independent private Host calls this before mounting. The
## supplied value is a previously seen camp receipt, not a seed, board or slot.
func prepare_private(co:Study.Co,review:Variant,pad_device:int,reduced:bool)->bool:
	if is_inside_tree() or _binding!=null or pad_device<0 or pad_device>15:return false
	var opened:=Opening.issue(co,review)
	if not opened.ok:return false
	_source=opened.source
	_binding=Study.Bound.new(opened.initial,_source)
	_pad_device=pad_device
	_reduce=reduced
	return true

func prepare_persisted(co:Study.Co,review:Variant,pad_device:int,reduced:bool,dir:String,version:Variant,pin:Variant)->bool:
	if is_inside_tree() or _binding!=null or pad_device<0 or pad_device>15:return false
	var opened:=Journal.open(co,review,dir,version,pin)
	if not opened.ok:return false
	_binding=opened.journal
	_source=_binding.context()
	_last_frame=opened.get("last_frame",{})
	_last_events=opened.get("last_events",[])
	_last_study=opened.get("last_study",{})
	_pad_device=pad_device
	_reduce=reduced
	return true

func journal_pin()->Dictionary:
	return _binding.receipt() if _binding is Journal.Session else _closed_journal_pin.duplicate()

func observation()->Dictionary:
	# Detached for rendering, tests, and future accessibility; never applied.
	if _binding==null:return {}
	return {"state":_binding.view(),"source":_source.duplicate(true),"running":_running,"render":_model.duplicate(true),
		"input":_last_frame.duplicate(true),"events":_last_events.duplicate(true),"study":_last_study.duplicate(true),
		"feedback":_feedback}

func _ready()->void:
	if _binding==null:
		set_process_input(false)
		set_physics_process(false)
		add_child(QSkin.label("Требуется подтверждённое частное возвращение Ловчего.",20))
		return
	if DisplayServer.get_name()!="headless": _app_focused=get_window().has_focus()
	var backdrop:=ColorRect.new()
	backdrop.color=QSkin.BG
	backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var inset:=MarginContainer.new()
	add_child(inset)
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side:String in ["left","right","top","bottom"]:inset.add_theme_constant_override("margin_"+side,14)
	var content:=VBoxContainer.new()
	content.add_theme_constant_override("separation",7)
	inset.add_child(content)
	var mast:=HBoxContainer.new()
	mast.add_theme_constant_override("separation",8)
	content.add_child(mast)
	mast.add_child(QSkin.glyph("mine",27))
	var heading:=QSkin.label("Частный полигон  /  Перетяжка мины",23)
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	mast.add_child(heading)
	_back_button=_button(mast,"Назад к лагерю","RetensionRoomBack",_close)
	var tagline:=_copy(content,("ЛОВЧИЙ  ·  КАРЬЕР, УГРОЗА 0  ·  ОТДЕЛЬНЫЙ ЛОКАЛЬНЫЙ ЖУРНАЛ"
		if _binding is Journal.Session else "ЛОВЧИЙ  ·  КАРЬЕР, УГРОЗА 0  ·  БЕЗ СНАРЯЖЕНИЯ И СОХРАНЕНИЯ"),13,QSkin.ICE)
	tagline.name="RetensionRoomScope"
	var spread:=HBoxContainer.new()
	spread.size_flags_vertical=Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation",10)
	content.add_child(spread)
	_arena=Arena.new()
	_arena.name="RetensionReadOnlyArena"
	_arena.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_arena.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_arena.custom_minimum_size=Vector2(240,175)
	_arena.set_reduced_effects(_reduce)
	spread.add_child(_arena)
	_marker=Marker.new()
	_marker.arena=_arena
	_marker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_arena.add_child(_marker)
	_marker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sidebox:=QSkin.box(QSkin.DEEP,QSkin.EDGE,10,9)
	sidebox.custom_minimum_size.x=227
	spread.add_child(sidebox)
	var facts:=VBoxContainer.new()
	facts.add_theme_constant_override("separation",6)
	sidebox.add_child(facts)
	_status=_copy(facts,"",16,QSkin.INK,"RetensionRoomHealth")
	_clock_label=_copy(facts,"",14,QSkin.SOFT,"RetensionRoomClock")
	_mine_label=_copy(facts,"",15,QSkin.ICE,"RetensionRoomMine")
	_action_label=_copy(facts,"",15,QSkin.AMBER,"RetensionRoomDecision")
	_event_label=_copy(facts,"",14,QSkin.INK,"RetensionRoomEvent")
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",7)
	content.add_child(row)
	_play_button=_button(row,"Пустить время  ·  T / Start","RetensionRoomPlay",_toggle_clock)
	_step_button=_button(row,"Один такт  ·  N / LB","RetensionRoomStep",_manual_step)
	_copy(content,HINT,13,QSkin.SOFT)
	_copy(content,HELP,13,QSkin.SOFT)
	_redraw()

func _copy(owner:Container,msg:String,pixels:int,color:Color,id:="")->Label:
	var l:=QSkin.label(msg,pixels,color)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if not id.is_empty():l.name=id
	owner.add_child(l)
	return l

func _button(owner:Container,title:String,id:String,call:Callable)->Button:
	var b:=Button.new()
	b.text=title
	b.name=id
	b.focus_mode=Control.FOCUS_NONE # Explicit game/step keys; never fire twice through GUI A.
	b.custom_minimum_size.y=34
	QSkin.button(b)
	owner.add_child(b)
	b.pressed.connect(call)
	return b

func _special_edge(id:String,pressed:bool)->void:
	var occupied:=not _special.is_empty()
	if pressed:
		if not _special.has(id) and not occupied:_queued=true
		_special[id]=true
	else:
		_special.erase(id)
		if _special.is_empty():_rearm_hint=false
	_redraw()

func _ignore_background(event:InputEvent)->void:
	# Background press can quarantine a physical identity but never queue a move or action.
	var id:=""
	if event is InputEventKey:
		var key:int=event.physical_keycode if event.physical_keycode else event.keycode
		var modified:bool=event.meta_pressed or event.ctrl_pressed or event.alt_pressed
		if key==KEY_C and not event.echo and (not event.pressed or not modified):
			id="keyboard:%d"%event.device
	elif event is InputEventJoypadButton:
		if event.device==_pad_device and event.button_index==JOY_BUTTON_RIGHT_SHOULDER:
			id="pad"
	if not id.is_empty():
		if event.pressed:_special[id]=true
		elif _special.has(id):_special_edge(id,false)
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventMouse:
		get_viewport().set_input_as_handled()

func _input(event:InputEvent)->void:
	if _binding==null or _closing or not is_visible_in_tree():return
	if not _app_focused:
		_ignore_background(event)
		return
	if event is InputEventKey:
		var key:int=event.physical_keycode if event.physical_keycode else event.keycode
		if key==KEY_C or key==KEY_T or key==KEY_N or key==KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			var modified:bool=event.meta_pressed or event.ctrl_pressed or event.alt_pressed
			if event.echo or (event.pressed and modified):return
			if key==KEY_C:_special_edge("keyboard:%d"%event.device,event.pressed)
			elif event.pressed:
				if key==KEY_ESCAPE:_close()
				elif key==KEY_T:_toggle_clock()
				else:_manual_step()
			return
		if key in KEY_INPUT and not event.echo and (not event.pressed or (not event.meta_pressed and not event.ctrl_pressed and not event.alt_pressed)):
			_input_adapter.accept_event(event)
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton:
		if event.device!=_pad_device:return
		var code:int=event.button_index
		if code in [JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_START,JOY_BUTTON_BACK]:
			get_viewport().set_input_as_handled()
			if code==JOY_BUTTON_RIGHT_SHOULDER:_special_edge("pad",event.pressed)
			elif event.pressed:
				if code==JOY_BUTTON_BACK:_close()
				elif code==JOY_BUTTON_START:_toggle_clock()
				else:_manual_step()
		elif code in PAD_INPUT:
			_input_adapter.accept_event(event)
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion and event.device==_pad_device:
		_input_adapter.accept_event(event)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		# GUI clicks over buttons are not attacks. Still release an
		# arena mouse hold if the pointer left the canvas in the meantime.
		var inside:=is_instance_valid(_arena) and _arena.get_global_rect().has_point(event.position)
		if inside or (event is InputEventMouseButton and not event.pressed and _input_adapter.mouse_attack):
			_input_adapter.accept_event(event)
			if inside:get_viewport().set_input_as_handled()

func _notification(what:int)->void:
	if _binding==null or _closing:return
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		_app_focused=false
		_running=false
		_clock=0.0
		_queued=false
		_rearm_hint=false
		# Focus loss is not a physical release.
		_input_adapter=OrdinaryInput.new()
		_redraw()
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN and not _app_focused:
		_app_focused=true
		_rearm_hint=not _special.is_empty()
		_redraw()

func _toggle_clock()->void:
	if not _app_focused or _closing or _binding==null or _binding.view().combat.outcome!="running":return
	_running=not _running
	_clock=0.0
	_redraw()

func _manual_step()->void:
	if _app_focused and not _running:_tick()

func _physics_process(delta:float)->void:
	if not _app_focused or not _running or _closing:return
	_clock=minf(_clock+delta,DT*4.0)
	while _running and _clock+0.000001>=DT:
		_clock-=DT
		_tick()

func _tick()->void:
	if not _app_focused or _closing or _binding==null:return
	var previous:Dictionary=_binding.view()
	var world:Dictionary=previous.combat
	if world.outcome!="running":
		_running=false
		return
	var pointer:Vector2=_arena.pointer_world_at(_input_adapter.mouse_at-_arena.global_position,Vector2(world.x,world.y))
	var f:=_input_adapter.frame(world,pointer)
	if _queued:
		# This is a separate exclusive skill, not another ordinary action or
		# a way to move and pull on the same input frame.
		f.action_bits=Study.RETENSION
		f.move_x=0
		f.move_y=0
		_queued=false
	var step:Dictionary=_binding.step(f)
	if not step.ok:
		_running=false
		_feedback="Учебный кадр не принят." if not _binding is Journal.Session else "Запись не подтверждена. Кадр не показан."
		_redraw()
		return
	_last_frame=f.duplicate()
	_last_events=step.events.duplicate(true)
	_last_study=step.study.duplicate(true)
	_arena.observe_snapshot(step.state.combat,step.events,f)
	_note(step)
	_redraw()

func _note(step:Dictionary)->void:
	var p:Dictionary=step.study
	if not p.is_empty():
		var ink:Dictionary=p.preview
		match p.status:
			"rearmed":
				_last_transfer={"from":ink.from,"to":ink.to,"tick":p.tick}
				_feedback="Перетяжка: взвод %d, исходный срок %d." % [ink.arm,ink.expires]
			"miss":_feedback="Промах: мина не сдвинулась, попытка потрачена."
			_:
				_feedback="Не принято: "+_why(ink)
	for e:Dictionary in step.events:
		if e.skill_id=="mine":
			if e.kind=="damage":_feedback="Мина попала: −%d здоровья цели." % e.amount
			elif e.kind=="expire" and p.is_empty():_feedback="Мина исчезла в исходный срок."
	if step.state.combat.outcome!="running":
		_running=false
		_feedback=("Локальная запись завершена. Наград и изменений лагеря нет." if _binding is Journal.Session else "Учебный бой завершён. Ничего не сохранено.")

func _why(p:Dictionary)->String:
	match p.get("reason",""):
		"no_contact_window":return "Нет окна контакта до исходного срока."
		"mine_expired":return "Исходный срок мины истёк."
		"mine_not_live":return "Нет взведённой мины."
		"dash_motion":return "Перетяжка недоступна во время рывка."
		"spent_or_held":return "Попытка уже использована или кнопка удерживается."
	return "Перетяжка недоступна."

func _redraw()->void:
	if _binding==null or not is_instance_valid(_arena):return
	var s:Dictionary=_binding.view()
	var b:Dictionary=s.combat
	if _arena.snapshot.is_empty():_arena.observe_snapshot(b,[])
	var m:Dictionary=s.mine
	var p:Dictionary=_binding.preview(Vector2i.RIGHT) # Retension targets current midpoint, independent of aim.
	_model={"clock":b.tick,"remaining":s.remaining,"mine":m.duplicate(true),"preview":p.duplicate(true)}
	if p.get("available",false) and p.get("contact",false):
		_model.destination={"from":p.from,"to":p.to}
	if not _last_transfer.is_empty() and not m.is_empty() and b.tick<_last_transfer.tick+7:
		_model.movement=_last_transfer.duplicate()
	_marker.show_model(_model)
	_status.text="Ловчий %d / 12  ·  Цель %d / 30" % [b.hp,b.enemy_hp]
	_clock_label.text="Такт %d  ·  %s" % [b.tick,"ход" if _running else "пауза"]
	_mine_label.text="Мина не выставлена." if m.is_empty() else (
		"Мина: %s\nВзвод %d  ·  Исчезнет %d" % ["готова" if b.tick>=m.armed_tick else "взводится",m.armed_tick,m.expires_tick])
	var next:="Попытка использована." if s.remaining==0 else _why(p)
	if p.get("available",false):
		next=("Назначение: %d, %d. Взвод %d; срок %d." % [p.to.x,p.to.y,p.arm,p.expires]
			if p.get("contact",false) else "Вне дальности: нажатие потратит попытку.")
	if p.get("reason")=="no_contact_window":
		next+=" Взвод %d; срок %d." % [p.arm,p.expires]
	_action_label.text="Перетяжка %d / 1\n%s" % [s.remaining,next]
	if _queued:_event_label.text="Нажатие назначено на следующий такт."
	elif _rearm_hint and s.remaining>0 and b.outcome=="running":_event_label.text=REARM_HINT
	else:_event_label.text=_feedback
	_play_button.text="Пауза  ·  T / Start" if _running else "Пустить время  ·  T / Start"
	_play_button.disabled=not _app_focused or b.outcome!="running"
	_step_button.disabled=not _app_focused or _running or b.outcome!="running"
	_back_button.disabled=not _app_focused

func _close()->void:
	if not _app_focused or _closing:return
	_closing=true
	_running=false
	_queued=false
	_special.clear()
	_input_adapter=OrdinaryInput.new()
	set_process_input(false)
	set_physics_process(false)
	# The trusted owner may keep the last acknowledged pin, not a mutable
	# binding. Ordinary close still drops its state before signaling.
	_closed_journal_pin=journal_pin()
	_binding=null
	_source.clear()
	closed.emit()
