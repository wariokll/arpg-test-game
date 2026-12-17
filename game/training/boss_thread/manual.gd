extends Control
## Explicitly launched staged boss, using the existing encounter and view. No
## session, progress, settlement, save import, reward or exported result hook.
signal route_finished
signal route_aborted
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const T:=preload("res://training/boss_thread/thread_replay.gd")
const D:=preload("res://training/boss_debt/debt_replay.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Arena:=preload("res://training/boss_thread/manual_arena.gd")
const Buttons:=preload("res://training/boss_thread/manual_input.gd")
const RouteView:=preload("res://training/expedition_v2_route/manual_stream_view.gd")
const DT:=1.0/C.HZ
const SCOPE := "ВРЕМЕННЫЙ СТЕНД  /  НЕ ОСНОВНОЙ ВЫЛЕТ"
const SHARED_BINDINGS := "F / A: удар   ·   Пробел / B: рывок   ·   Esc / Start: пауза"
const ORIGINS := {
	"trapper":{"name":"Ловчий","skill":"Возвратная нить","primary":"мина","short":"нить"},
	"counter":{"name":"Страж","skill":"Каменный долг","primary":"защита","short":"долг"},
}
# Device latches belong to the screen, never the per-fight lock/tape.
var _physical_blocked:Dictionary={}
var _input_state:=Buttons.new(null,_physical_blocked)
var _packet: Array = []
var _lock: V.Lock
var _state: Dictionary = {}
var _tape := PackedByteArray()
var _effects: Array = []
var _accum := 0.0
var _paused := false
var _origin:="trapper"
var _adapter:GDScript
var _route:RouteView
var _ticket:Dictionary={}
var _frontier:=""
var _route_mode:=""
var _room_name:=""
var _origin_row:HBoxContainer
var _origins:Dictionary={}
var _title:Label
var _hero:Label
var _boss_label:Label
var _menu_held := {}
var _terminal_accept:Dictionary={}
var _error := ""
var _start: Button
var _exit: Button
var _status: Label
var _charge: Label
var _thread: Label
var _pause: Label
var _controls: Label
var _arena: Arena
var _reduced: CheckButton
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
	_title=_label(col,"",28,Color("#eef2e9"))
	_origin_row=HBoxContainer.new()
	_origin_row.add_theme_constant_override("separation",10)
	col.add_child(_origin_row)
	for origin:String in ORIGINS:
		var b:=_button(_origin_row,ORIGINS[origin].name,_select_origin.bind(origin))
		b.toggle_mode=true
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_origins[origin]=b
	_status=_label(col,"",17)
	var life:=HBoxContainer.new()
	col.add_child(life)
	for i in 2:
		var side:=VBoxContainer.new()
		side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		life.add_child(side)
		var name_label:=_label(side,"" if i==0 else "Сердце шлюза",14)
		if i==0: _hero=name_label
		else: _boss_label=name_label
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
	_controls=_label(col,"",15,Color("#b6c8c6"))
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	col.add_child(row)
	_start=_button(row,"Войти в бой",_start_or_resume)
	_exit=_button(row,"Выйти из боя",_discard)
	_reduced=CheckButton.new()
	_reduced.text="Снизить эффекты"
	_reduced.toggled.connect(_arena.set_reduced_effects)
	row.add_child(_reduced)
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
static func _adapter_for(origin:String)->GDScript:
	if origin=="trapper": return T
	if origin=="counter": return D
	return null

static func _preview_packet(origin:="trapper")->Array:
	var adapter:=_adapter_for(origin)
	if adapter==null: return []
	var rule_sha:String=adapter.manifest()
	if rule_sha.is_empty(): return []
	var mode:="manual_boss_thread" if origin=="trapper" else "manual_boss_debt"
	var genesis:=B.new_profile(mode,B.CREATE_MODE)
	if not genesis.ok: return []
	var profile:Dictionary=genesis.marker
	var slots:=Buttons.slots_for(origin)
	var entitlements:={"profile_id":mode,"origin":origin,"manifest_sha":rule_sha,
		"graph_sha":"manual stage graph".sha256_text(),"eligible_ids":slots.filter(func(id): return id!="")}
	var frozen:=B.freeze_launch(profile,entitlements,{"run_id":mode,"slots":slots})
	if not frozen.ok: return []
	var attempt:={"run_id":mode,"node":"heart","attempt":1,"route_head_sha":"manual stage head".sha256_text(),"encounter":"quarry_boss","threat":0}
	var issued:=B.issue(profile,frozen.launch,frozen.launch_sha,rule_sha,attempt)
	if not issued.ok: return []
	return [profile,frozen.launch,frozen.launch_sha,attempt,issued.ticket]

func _select_origin(origin:String)->void:
	if not _state.is_empty() or not ORIGINS.has(origin): return
	_origin=origin
	_error=""
	_sync([])
	_start.grab_focus()

## Same UI and input for the route; it owns the tape, Lock and outcome.
func open_route_attempt(authority:RouteView,ticket:Dictionary,room_name:String)->Dictionary:
	if not _state.is_empty() or authority==null: return {"ok":false,"error":"desk_busy"}
	var admitted:=authority.begin_stream(ticket)
	if not admitted.ok: return admitted
	var shown:=authority.present_battle(ticket)
	if not shown.ok: return shown
	if shown.stage.boss.outcome!="running": return {"ok":false,"error":"desk_attempt_terminal"}
	_route=authority
	_ticket=ticket.duplicate(true)
	_frontier=shown.head
	_route_mode=shown.mode
	_room_name=room_name
	_state=shown.stage
	_adapter=_adapter_for(_ticket.origin) if _route_mode!="base" else null
	_input_state=Buttons.new(null,_physical_blocked)
	_input_state.configure_projection(_ticket.origin,_ticket.slots)
	_effects=[]
	_error=""
	_accum=0.0
	show()
	_sync(shown.events)
	_arena.grab_focus()
	return {"ok":true}

func _start_or_resume()->void:
	if _paused and _error.is_empty():
		_set_pause(false)
		return
	if not _state.is_empty() or _route!=null: return
	_adapter=_adapter_for(_origin)
	_packet=_preview_packet(_origin)
	if _packet.is_empty() or _adapter==null:
		_error="Навык недоступен в этой версии прототипа"
		_sync([])
		return
	var opened:Dictionary=_adapter.start(_packet[0],_packet[1],_packet[2],_packet[3],_packet[4])
	if not opened.ok:
		_error="Вход отклонён: "+opened.error
		_sync([])
		return
	_lock=opened.lock
	_state=opened.state
	_error=""
	_effects=[]
	_tape.clear()
	_input_state=Buttons.new(_lock,_physical_blocked)
	_sync([])
	_arena.grab_focus()

func _discard()->void:
	var used_route:=_route!=null
	var finished:=false
	if used_route and _state.boss.outcome!="running":
		var resolved:=_route.close_stream(_ticket,_frontier)
		if not resolved.ok:
			_error="Итог боя не подтверждён: "+resolved.error
			_sync([])
			return
		finished=true
	_input_state.suspend()
	_terminal_accept.clear()
	_route=null
	_ticket={}
	_frontier=""
	_route_mode=""
	_room_name=""
	_packet=[]
	_lock=null
	_adapter=null
	_state={}
	_paused=false
	_error=""
	_tape.clear()
	_effects=[]
	_accum=0.0
	_input_state=Buttons.new(null,_physical_blocked)
	_sync([])
	if used_route:
		hide()
		if finished: route_finished.emit()
		else: route_aborted.emit()
	else: _start.grab_focus()

func _set_pause(value:bool)->void:
	_paused=value
	_accum=0.0
	if value: _input_state.suspend()
	_sync([])
	if value: _start.grab_focus()
	else: _arena.grab_focus()

func _live()->bool:
	return is_visible_in_tree() and not _state.is_empty() and _state.boss.outcome=="running" and not _paused and _error.is_empty()

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and _live():
		_set_pause(true)

func route_pad_accept_blocked(device:int)->bool:
	return _physical_blocked.has(Buttons.pad_binding(device,JOY_BUTTON_A))

func observe_route_menu_button(ev:InputEventJoypadButton)->void:
	# The parent owns A while the route screen is visible. Use the same
	# physical latch so an interrupted UI press cannot become a combat press.
	if not is_visible_in_tree() or not ev.pressed:
		_input_state.accept_event(ev,false)

func _route_terminal_pad(ev:InputEventJoypadButton)->bool:
	if _route==null or _state.boss.outcome=="running": return false
	if _exit!=get_viewport().gui_get_focus_owner() and not _terminal_accept.has(ev.device): return false
	get_viewport().set_input_as_handled()
	if ev.pressed:
		if not route_pad_accept_blocked(ev.device):
			_terminal_accept[ev.device]=true
			_input_state.accept_event(ev,false)
	else:
		_input_state.accept_event(ev,false)
		if _terminal_accept.erase(ev.device) and _exit.has_focus(): _discard()
	return true

func _input(ev:InputEvent)->void:
	if not is_visible_in_tree():
		# The parent, not the hidden arena, owns A presses in the route menu.
		if ev is InputEventJoypadButton and ev.button_index==JOY_BUTTON_A and ev.pressed:
			return
		# A close on Start/Esc hides the arena before the matching release.
		if ev is InputEventJoypadButton and not ev.pressed:
			if ev.button_index==JOY_BUTTON_START: _menu_held.erase("j"+str(ev.device))
			if ev.button_index==JOY_BUTTON_X: _menu_held.erase("origin"+str(ev.device))
		if ev is InputEventKey and not ev.pressed and (ev.keycode==KEY_ESCAPE or ev.physical_keycode==KEY_ESCAPE):
			_menu_held.erase("k")
		_input_state.accept_event(ev,false)
		return
	if ev is InputEventJoypadButton and ev.button_index==JOY_BUTTON_A and _route_terminal_pad(ev):
		return
	if _state.is_empty() and ev is InputEventKey and ev.pressed and not ev.echo:
		var key:int=ev.physical_keycode if ev.physical_keycode else ev.keycode
		if key in [KEY_1,KEY_2]:
			get_viewport().set_input_as_handled()
			_select_origin("trapper" if key==KEY_1 else "counter")
			return
	if ev is InputEventJoypadButton and ev.button_index==JOY_BUTTON_X:
		if not ev.pressed:
			_menu_held.erase("origin"+str(ev.device))
		elif _state.is_empty() and not _menu_held.has("origin"+str(ev.device)):
			_menu_held["origin"+str(ev.device)]=true
			get_viewport().set_input_as_handled()
			_select_origin("counter" if _origin=="trapper" else "trapper")
			return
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
		# Also observe releases at the gate or after the terminal screen:
		# they belong to the hardware, not the previous or future fight.
		_input_state.accept_event(ev,false)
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
		var raw:=PackedByteArray()
		var next:Dictionary
		if _route!=null:
			var accepted:=_route.accept_controls(_ticket,_frontier,f)
			if accepted.ok:
				_frontier=accepted.head
				next={"ok":true,"state":accepted.stage,"events":accepted.events,"effects":accepted.effects}
			else: next=accepted
		else:
			raw=V.encode(f,_lock,f.tick,_state.pressed)
			next=_adapter.advance(_state,_lock,raw)
		if not next.ok:
			_error="Бой остановлен: "+next.error
			_sync([])
			break
		if _adapter==T:
			_arena.observe_thread_effect(_state,next.state,next.effects)
		_state=next.state
		if _route==null: _tape.append_array(raw)
		_effects=next.effects
		_sync(next.events)
		count+=1
	return count

func _sync(events:Array)->void:
	var open:=not _state.is_empty()
	var terminal:bool=open and _state.boss.outcome!="running"
	var origin:String=(_ticket.origin if _route!=null else _lock.origin_id()) if open else _origin
	var kit:Dictionary=ORIGINS[origin]
	var boss_title:String=("Часовой" if _ticket.encounter=="fixture" else "Страж разлома") if _route_mode=="base" else "Сердце шлюза"
	_title.text=(_room_name+"  /  " if _route_mode=="base" else "Сердце шлюза  /  ")+(kit.name if _route_mode=="base" else kit.skill)
	_hero.text=kit.name
	_boss_label.text=boss_title
	_origin_row.visible=not open
	if not open:
		for choice:String in _origins:
			_origins[choice].set_pressed_no_signal(origin==choice)
			_origins[choice].text=("●  " if origin==choice else "○  ")+ORIGINS[choice].name
	_controls.text=("WASD / левый стик: ходьба   ·   E / Y: %s\n%s" % [kit.primary,SHARED_BINDINGS] if _route_mode=="base"
		else "WASD / левый стик: ходьба   ·   Q / RB: %s   ·   E / Y: %s\n%s" % [kit.short,kit.primary,SHARED_BINDINGS])
	if not open: _controls.text="1 / 2 или X на геймпаде: выбор роли   ·   Enter / Start: вход"
	_start.visible=not open or (_paused and _error.is_empty())
	_start.text="Продолжить бой" if _paused else "Войти в бой"
	_exit.visible=open
	_exit.text=("К маршруту" if terminal else "Прервать пробный маршрут") if _route!=null else ("Вернуться к входу" if terminal else "Выйти из боя")
	_pause.visible=_paused or not _error.is_empty()
	_pause.text=_error if not _error.is_empty() else "Пауза  ·  Esc / Start или «Продолжить бой»"
	if not open:
		_arena.set_thread_projection({}, {})
		_arena.observe_snapshot({},[])
		_status.text="Изолированная встреча. Прогресс, трофеи и профиль не изменятся."
		_charge.text="Комплект: %s, %s, удар и рывок."%[kit.primary,kit.skill]
		_thread.text=("После точного парирования: ударь или сохрани долг." if origin=="counter"
			else "Поставь якорь в безопасной точке и вернись до истечения нити.")
		return
	var d:Dictionary=_state.boss
	_arena.observe_snapshot(d,events)
	_player.max_value=d.hp if d.tick==0 else _player.max_value
	_boss.max_value=d.enemy_hp if d.tick==0 else _boss.max_value
	_player.value=d.hp
	_boss.value=d.enemy_hp
	var phase:String="ФАЗА II  ·  " if d.get("boss_phase",0)==1 else "ФАЗА I  ·  "
	var move:String={"approach":"сближение","warning":"предупреждение","active":"удар","recover":"восстановление","relocate":"смена фазы"}.get(d.phase,d.phase)
	var z:=C.hazard(d)
	if z.get("behavior")=="lunge": move+=" / выпад"
	elif z.get("shape")=="strip": move+=" / полоса"
	if d.phase=="warning":
		move+=" через %.1f с" % (ceilf(float(z.from_tick-d.tick)*10.0/C.HZ)/10.0)
	_status.text=("" if _route_mode=="base" else phase)+"%s  ·  %s %d  /  %s %d" % [move,kit.name,d.hp,boss_title,d.enemy_hp]
	if _route_mode=="base":
		_arena.set_thread_projection({}, {})
		_charge.text="Навык маршрута откроется у Сердца шлюза."
		_thread.text="Контратака открыта" if d.tick<d.riposte_until else "Удары и движение не меняют профиль."
	elif origin=="counter":
		_arena.set_thread_projection({}, {})
		_sync_debt(_adapter.preview(_state),d)
	else:
		_sync_thread(_adapter.preview(_state))
	if terminal:
		if _route!=null: _input_state.suspend()
		_status.text={"victory":"Бой выигран" if _route_mode=="base" else "Сердце шлюза повержено","death":"%s пал"%kit.name,"draw":"Бой завершён вничью"}.get(d.outcome,"Бой окончен")+"  ·  Наград нет"
		if not _exit.has_focus(): _exit.grab_focus()

func _sync_thread(plan:Dictionary)->void:
	_arena.set_thread_projection(_state,plan)
	_charge.text="Заряд нити: %d / %d   ·   Якорь стоит %d" % [_state.energy,T.Charge,T.Cost]
	var reason:String={"ready":"Готово","terminal":"Бой окончен","active_dash":"Недоступно во время рывка",
		"recast_wait":"Якорь закрепляется","cooldown":"Перезарядка","no_charge":"Не хватает заряда"}.get(plan.reason,"Недоступно")
	if plan.reason=="cooldown": reason+=" %.1f с" % (_seconds_left(plan.cooldown_until-plan.tick))
	if plan.mode=="recall" and not _state.anchor.is_empty():
		reason+="   ·   Якорь действует ещё %.1f с" % _seconds_left(_state.anchor.expires-plan.tick)
	_thread.text=("Вернуть" if plan.mode=="recall" else "Поставить")+"  /  "+reason

func _sync_debt(plan:Dictionary,d:Dictionary)->void:
	var stored:bool=_state.bank_until>d.tick
	_charge.text="Заряд долга: %d / %d   ·   Запас: %d / 1" % [_state.energy,D.Charge,int(stored)]
	if d.outcome=="running" and mini(_state.earned_until,d.riposte_until)>d.tick:
		_charge.text+="   ·   Контратака открыта"
	var message:String={
		"ready":"Можно потратить: босс сближается" if plan.mode=="spend" else "Можно сохранить вместо удара (−%d заряда)"%D.Cost,
		"terminal":"Бой окончен","active_dash":"Недоступно во время рывка",
		"cooldown":"Перезарядка %.1f с" % _seconds_left(plan.ready_at-plan.tick),
		"requires_live_riposte":"Нужно парирование с открытой контратакой",
		"no_charge":"Не хватает заряда","already_committed":"Только на сближении, до телеграфа",
		"out_of_reach":"Босс пока вне досягаемости",
	}.get(plan.reason,"Недоступно")
	if stored:
		if plan.expired:
			message="Следующий кадр: срок запаса истечёт"
		message+="   ·   Запас %.1f с"%_seconds_left(_state.bank_until-d.tick)
	if d.outcome=="running" and d.phase=="approach" and _state.hold_until>d.tick:
		message="Долг потрачен: сближение задержано"
	_thread.text=message

static func _seconds_left(ticks:int)->float:
	return ceilf(maxi(ticks,0)*10.0/C.HZ)/10.0
