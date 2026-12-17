extends Control
## Explicitly launched staged boss, using the existing encounter and view. No
## session, progress, settlement, save import, reward or exported result hook.
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const T:=preload("res://training/boss_thread/thread_replay.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Arena:=preload("res://training/boss_thread/manual_arena.gd")
const Buttons:=preload("res://training/boss_thread/manual_input.gd")
const DT:=1.0/C.HZ
const SCOPE := "ВРЕМЕННЫЙ СТЕНД  /  НЕ ОСНОВНОЙ ВЫЛЕТ"
const BINDINGS := "WASD / левый стик: ходьба   ·   Q / RB: нить   ·   E / Y: мина\nF / A: удар   ·   Пробел / B: рывок   ·   Esc / Start: пауза"
var _input_state := Buttons.new()
var _packet: Array = []
var _lock: V.Lock
var _state: Dictionary = {}
var _tape := PackedByteArray()
var _effects: Array = []
var _accum := 0.0
var _paused := false
var _menu_held := {}
var _error := ""
var _start: Button
var _exit: Button
var _status: Label
var _charge: Label
var _thread: Label
var _pause: Label
var _controls: Label
var _arena: Arena
var _player: ProgressBar
var _boss: ProgressBar

func _ready()->void:
	var back:=ColorRect.new()
	back.color=Color("#122024")
	back.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin:=MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,16)
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",6)
	margin.add_child(col)
	_label(col,SCOPE,14,Color("#ffc878"))
	_label(col,"Сердце шлюза  /  Возвратная нить",28,Color("#eef2e9"))
	_status=_label(col,"",17)
	var life:=HBoxContainer.new()
	col.add_child(life)
	for i in 2:
		var side:=VBoxContainer.new()
		side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		life.add_child(side)
		_label(side,"Ловчий" if i==0 else "Сердце шлюза",14)
		var bar:=ProgressBar.new()
		bar.show_percentage=false
		bar.custom_minimum_size.y=8
		side.add_child(bar)
		if i==0: _player=bar
		else: _boss=bar
	_arena=Arena.new()
	_arena.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_arena.custom_minimum_size.y=225
	_arena.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_arena.focus_mode=Control.FOCUS_ALL
	col.add_child(_arena)
	_charge=_label(col,"",17,Color("#84d8cf"))
	_thread=_label(col,"",17)
	_pause=_label(col,"",15,Color("#ffc878"))
	_controls=_label(col,BINDINGS,15,Color("#b6c8c6"))
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	col.add_child(row)
	_start=_button(row,"Войти в бой",_start_or_resume)
	_exit=_button(row,"Выйти из боя",_discard)
	var reduced:=CheckButton.new()
	reduced.text="Снизить эффекты"
	reduced.toggled.connect(_arena.set_reduced_effects)
	row.add_child(reduced)
	_sync([])
	_start.grab_focus()

func _label(parent: Control, text: String, font_size: int, color := Color("#eef2e9"))->Label:
	var node:=Label.new()
	node.text=text
	node.add_theme_font_size_override("font_size",font_size)
	node.add_theme_color_override("font_color",color)
	parent.add_child(node)
	return node

func _button(parent: Control, label: String, action: Callable)->Button:
	var b:=Button.new()
	b.text=label
	b.custom_minimum_size.y=42
	b.add_theme_font_size_override("font_size",17)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

## Fixed local scope, not read from an expedition, ticket, or real profile.
static func _preview_packet()->Array:
	var rule_sha:=T.manifest()
	if rule_sha.is_empty(): return []
	const MODE:="manual_boss_thread"
	var genesis:=B.new_profile(MODE,B.CREATE_MODE)
	if not genesis.ok: return []
	var profile: Dictionary=genesis.marker
	var entitlements:={"profile_id":MODE,"origin":"trapper","manifest_sha":rule_sha,
		"graph_sha":"manual stage graph".sha256_text(),"eligible_ids":["mine","return_thread"]}
	var frozen:=B.freeze_launch(profile,entitlements,{"run_id":MODE,"slots":["","mine","","return_thread"]})
	if not frozen.ok: return []
	var attempt:={"run_id":MODE,"node":"heart","attempt":1,"route_head_sha":"manual stage head".sha256_text(),"encounter":"quarry_boss","threat":0}
	var issued:=B.issue(profile,frozen.launch,frozen.launch_sha,rule_sha,attempt)
	if not issued.ok: return []
	return [profile,frozen.launch,frozen.launch_sha,attempt,issued.ticket]

func _start_or_resume()->void:
	if _paused and _error.is_empty():
		_set_pause(false)
		return
	if not _state.is_empty(): return
	_packet=_preview_packet()
	if _packet.is_empty():
		_error="Нить недоступна в этой версии прототипа"
		_sync([])
		return
	var opened:=T.start(_packet[0],_packet[1],_packet[2],_packet[3],_packet[4])
	if not opened.ok:
		_error="Вход отклонён: "+opened.error
		_sync([])
		return
	_lock=opened.lock
	_state=opened.state
	_error=""
	_effects=[]
	_tape.clear()
	_input_state=Buttons.new()
	_sync([])
	_arena.grab_focus()

func _discard()->void:
	_packet=[]
	_lock=null
	_state={}
	_paused=false
	_error=""
	_tape.clear()
	_effects=[]
	_accum=0.0
	_input_state=Buttons.new()
	_sync([])
	_start.grab_focus()

func _set_pause(value:bool)->void:
	_paused=value
	_accum=0.0
	if value: _input_state.suspend()
	_sync([])
	if value: _start.grab_focus()
	else: _arena.grab_focus()

func _live()->bool:
	return not _state.is_empty() and _state.boss.outcome=="running" and not _paused and _error.is_empty()

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and _live():
		_set_pause(true)

func _input(ev:InputEvent)->void:
	var pause_key:bool=ev is InputEventKey and (ev.keycode==KEY_ESCAPE or ev.physical_keycode==KEY_ESCAPE)
	var start_pad:bool=ev is InputEventJoypadButton and ev.button_index==JOY_BUTTON_START
	if pause_key or start_pad:
		get_viewport().set_input_as_handled()
		var binding: String = "k" if pause_key else "j"+str(ev.device)
		if not ev.pressed:
			_menu_held.erase(binding)
			return
		if _menu_held.has(binding) or (pause_key and ev.echo): return
		_menu_held[binding]=true
		if _state.is_empty():
			if start_pad: _start_or_resume()
		elif _state.boss.outcome!="running" or not _error.is_empty(): _discard()
		else: _set_pause(not _paused)
		return
	if not _live():
		if _paused: _input_state.accept_event(ev,false)
		return
	# Button releases must reach the physical adapter even if focus moved
	# into the UI after a gameplay press. They cannot enqueue another action.
	if _is_button_release(ev):
		_input_state.accept_event(ev)
	elif ev is InputEventMouseButton and ev.button_index==MOUSE_BUTTON_LEFT and ev.pressed and _arena.get_global_rect().has_point(ev.position):
		_arena.grab_focus()

static func _is_button_release(ev:InputEvent)->bool:
	return (ev is InputEventKey or ev is InputEventJoypadButton or ev is InputEventMouseButton) and not ev.is_pressed()

func _unhandled_input(ev:InputEvent)->void:
	# Give the focused GUI first refusal on presses, including configurable
	# ui_accept mappings. In particular Space must not also queue V2 Dash.
	if not _live() or _is_button_release(ev): return
	if ev is InputEventMouseButton and not _arena.get_global_rect().has_point(ev.position): return
	var focus:=get_viewport().gui_get_focus_owner()
	# Some Godot controls recognize a press without consuming propagation
	# (e.g. CheckButton activates on release). Do not infer ownership solely
	# from reaching _unhandled_input; consult the same configured UI action.
	if focus is BaseButton and is_ancestor_of(focus) and ev.is_action_pressed(&"ui_accept",true):
		_input_state.accept_event(ev,false)
		return
	_input_state.accept_event(ev)

func _physics_process(delta:float)->void:
	advance_seconds(delta)

func advance_seconds(delta:float)->int:
	if not _live() or not is_finite(delta) or delta<0.0: return 0
	_accum+=minf(delta,0.25)
	var count:=0
	while count<8 and _accum+1.0e-10>=DT and _live():
		_accum=maxf(0.0,_accum-DT)
		var d:Dictionary=_state.boss
		var pointer:Vector2=_arena.get_global_transform_with_canvas().affine_inverse()*_input_state.motion.mouse_at
		var f:=_input_state.frame(_state,_arena.pointer_world_at(pointer,Vector2(d.x,d.y)))
		var raw:=V.encode(f,_lock,f.tick,_state.pressed)
		var next:=T.advance(_state,_lock,raw)
		if not next.ok:
			_error="Бой остановлен: "+next.error
			_sync([])
			break
		_arena.observe_thread_effect(_state,next.state,next.effects)
		_state=next.state
		_tape.append_array(raw)
		_effects=next.effects
		_sync(next.events)
		count+=1
	return count

func _sync(events:Array)->void:
	var open:=not _state.is_empty()
	var terminal:bool=open and _state.boss.outcome!="running"
	_start.visible=not open or (_paused and _error.is_empty())
	_start.text="Продолжить бой" if _paused else "Войти в бой"
	_exit.visible=open
	_exit.text="Вернуться к входу" if terminal else "Выйти из боя"
	_pause.visible=_paused or not _error.is_empty()
	_pause.text=_error if not _error.is_empty() else "Пауза  ·  Esc / Start или «Продолжить бой»"
	if not open:
		_arena.set_thread_projection({}, {})
		_arena.observe_snapshot({},[])
		_status.text="Изолированная встреча. Прогресс, трофеи и профиль не изменятся."
		_charge.text="Комплект Ловчего: мина, Возвратная нить, удар и рывок."
		_thread.text="Поставь якорь в безопасной точке и вернись до истечения нити."
		return
	var d:Dictionary=_state.boss
	_arena.observe_snapshot(d,events)
	_player.max_value=d.hp if d.tick==0 else _player.max_value
	_boss.max_value=d.enemy_hp if d.tick==0 else _boss.max_value
	_player.value=d.hp
	_boss.value=d.enemy_hp
	var phase:="II" if d.boss_phase==1 else "I"
	var move:String={"approach":"сближение","warning":"предупреждение","active":"удар","recover":"восстановление","relocate":"смена фазы"}.get(d.phase,d.phase)
	var z:=C.hazard(d)
	if z.get("behavior")=="lunge": move+=" / выпад"
	elif z.get("shape")=="strip": move+=" / полоса"
	if d.phase=="warning":
		move+=" через %.1f с" % (ceilf(float(z.from_tick-d.tick)*10.0/C.HZ)/10.0)
	_status.text="ФАЗА %s  ·  %s  ·  Ловчий %d  /  Сердце %d" % [phase,move,d.hp,d.enemy_hp]
	var plan:=T.preview(_state)
	_arena.set_thread_projection(_state,plan)
	_charge.text="Заряд нити: %d / %d   ·   Якорь стоит %d" % [_state.energy,T.Charge,T.Cost]
	var reason:String={"ready":"Готово","terminal":"Бой окончен","active_dash":"Недоступно во время рывка",
		"recast_wait":"Якорь закрепляется","cooldown":"Перезарядка","no_charge":"Не хватает заряда"}.get(plan.reason,"Недоступно")
	if plan.reason=="cooldown": reason+=" %.1f с" % (_seconds_left(plan.cooldown_until-plan.tick))
	if plan.mode=="recall" and not _state.anchor.is_empty():
		reason+="   ·   Якорь действует ещё %.1f с" % _seconds_left(_state.anchor.expires-plan.tick)
	_thread.text=("Вернуть" if plan.mode=="recall" else "Поставить")+"  /  "+reason
	if terminal:
		_status.text={"victory":"Сердце шлюза повержено","death":"Ловчий пал","draw":"Бой завершён вничью"}.get(d.outcome,"Бой окончен")+"  ·  Наград нет"
		if not _exit.has_focus(): _exit.grab_focus()

static func _seconds_left(ticks:int)->float:
	return ceilf(maxi(ticks,0)*10.0/C.HZ)/10.0
