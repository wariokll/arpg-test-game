extends Control
## A paused, read-only lesson around the unmodified production combat reducer.
## Accepts no persistent profile, gear, challenge, or expedition authority.
signal close_requested
const C:=preload("res://core/combat/fixture_combat.gd")
const R:=preload("res://core/combat/signature_rules.gd")
const InputAdapter:=preload("res://ui/duel/duel_input.gd")
const Arena:=preload("res://ui/duel/duel_arena.gd")
const S:=preload("res://ui/quarry/skin.gd")
const REFERENCE:=Vector2(244,0)
const WAIT_TICKS:=2
var arena:=StudyArena.new()
var guide:=AxisGuide.new()
var input:=InputAdapter.new()
var snapshot: Dictionary={}
var stage:="menu"
var result:=""
var neutral:=false
var _return_to_camp:=false
var parry_event: Dictionary={}
var response_event: Dictionary={}
var window_until:=0
var waited:=0
var frames: Array[Dictionary]=[]
const OLD_AXIS:=Vector2i.RIGHT
var observed_target: Vector2i=Vector2i.ZERO
var title: Label
var copy: Label
var status: Label
var help: Label
var start_button: Button
var exit_button: Button
var retry_button: Button
var compare_button: Button
var wait_button: Button

class StudyArena extends Arena:
	func scale_pixels() -> float:
		return minf(size.x/1000.0,size.y/740.0)

class AxisGuide extends Control:
	var scene: Control
	func _draw() -> void:
		if scene==null or scene.snapshot.is_empty() or scene.stage=="menu":return
		var field: Control=scene.arena
		var start: Vector2=field.screen_point(Vector2.ZERO)
		var end: Vector2=field.screen_point(scene.REFERENCE)
		var way:=start.direction_to(end)
		var cross:=way.orthogonal()
		var marker:=PackedVector2Array([end-way*8+cross*5,end,end-way*8-cross*5])
		var line:=PackedVector2Array([start.lerp(end,0.22),end])
		for p in [line,marker]:
			draw_polyline(p,Color("#172331"),4,false)
			draw_polyline(p,Color("#cfd6ca"),1.8,false)
		draw_string(ThemeDB.fallback_font,end+Vector2(10,4),"ИСХОДНАЯ ОСЬ",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#f1e4c8"))

func _ready() -> void:
	var bg:=ColorRect.new();bg.color=S.BG;bg.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(bg);bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var body:=VBoxContainer.new();body.add_theme_constant_override("separation",0)
	add_child(body);body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var top:=S.box(S.DEEP,S.EDGE,12,6);body.add_child(top)
	var col:=VBoxContainer.new();col.add_theme_constant_override("separation",4);top.add_child(col)
	var row:=HBoxContainer.new();row.add_theme_constant_override("separation",6);col.add_child(row)
	var tag:=S.label("ПОЛИГОН   /   РАННИЙ ОТВЕТ",15,S.AMBER)
	tag.size_flags_horizontal=SIZE_EXPAND_FILL;row.add_child(tag)
	start_button=_button(row,"Начать упражнение",func(): start_attempt(false))
	retry_button=_button(row,"Повторить",func(): start_attempt(neutral))
	compare_button=_button(row,"Обычный ответ",func(): start_attempt(not neutral))
	exit_button=_button(row,"Закрыть полигон",_leave)
	title=S.label("",22);col.add_child(title)
	copy=S.label("",15,S.SOFT);copy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;col.add_child(copy)
	arena.size_flags_vertical=SIZE_EXPAND_FILL;arena.mouse_filter=MOUSE_FILTER_IGNORE
	arena.focus_mode=FOCUS_ALL
	arena.clip_contents=true;body.add_child(arena)
	guide.scene=self;guide.mouse_filter=MOUSE_FILTER_IGNORE;arena.add_child(guide)
	guide.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel:=S.box(S.DEEP,S.EDGE,12,6);body.add_child(panel)
	var foot:=VBoxContainer.new();foot.add_theme_constant_override("separation",4);panel.add_child(foot)
	var state:=HBoxContainer.new();state.add_theme_constant_override("separation",8);foot.add_child(state)
	status=S.label("",16,S.ICE);status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.size_flags_horizontal=SIZE_EXPAND_FILL;state.add_child(status)
	wait_button=_button(state,"Выждать 2 тика · T / RB",_wait_two)
	help=S.label("Паузы между шагами есть только в упражнении, не в настоящем бою.",14,S.SOFT);foot.add_child(help)
	_show_menu()

func _button(parent: Container,text: String,cb: Callable)->Button:
	var b:=Button.new();b.text=text;b.custom_minimum_size.y=34;S.button(b)
	parent.add_child(b);b.pressed.connect(cb)
	return b

func set_camp_return() -> void:
	_return_to_camp=true

func set_reduced_effects(value: bool) -> void:
	arena.set_reduced_effects(value)

func _show_menu() -> void:
	snapshot={};frames.clear();stage="menu";result=""
	arena.observe_snapshot(snapshot,[])
	_refresh()
	start_button.grab_focus()

func _leave() -> void:
	if stage!="menu" and not _return_to_camp:
		_show_menu()
		return
	set_process_input(false)
	if close_requested.get_connections().is_empty():get_tree().quit()
	else:close_requested.emit()

func start_attempt(use_neutral: bool) -> void:
	neutral=use_neutral
	snapshot=C.initial_state("counter","quarry_boss",0,[] if neutral else [R.COUNTER])
	# Deterministic phase-II approach. Core itself chooses and commits the
	# vertical lunge on the first tick of movement (no fabricated hazard).
	snapshot.boss_phase=1
	snapshot.enemy_x=116
	snapshot.enemy_y=-130
	frames=[];parry_event={};response_event={};window_until=0;waited=0
	observed_target=Vector2i.ZERO
	input=InputAdapter.new();result="";stage="guard"
	arena.observe_snapshot(snapshot,[])
	_step(_frame(0,Vector2i.RIGHT))
	var zone:=C.hazard(snapshot)
	var open: int=zone.get("from_tick",-1)
	if zone.get("behavior")!="lunge" or open<snapshot.tick:
		result="не удалось подготовить";stage="result";_refresh();return
	while snapshot.tick+1<open:
		if not _step(_frame(0,Vector2i.RIGHT)):return
	_refresh()
	retry_button.grab_focus()

func _frame(action: int, aim: Vector2i) -> Dictionary:
	return {"tick":snapshot.tick+1,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":aim.x,"aim_y":aim.y,"action_bits":action}

func _step(f: Dictionary) -> bool:
	var r:=C.step(snapshot,f)
	if not r.ok:
		result="ошибка ядра";stage="result";_refresh();return false
	frames.append(f.duplicate())
	snapshot=r.state
	arena.observe_snapshot(snapshot,r.events,f)
	for ev: Dictionary in r.events:
		if ev.kind=="parry" and ev.source==C.PLAYER:
			parry_event=ev.duplicate(true)
			window_until=snapshot.riposte_until
		if ev.source==C.PLAYER and ev.skill_id in ["riposte","light"] and ev.kind in ["damage","miss"]:
			response_event=ev.duplicate(true)
	guide.queue_redraw()
	return true

func _try_guard() -> void:
	if stage!="guard":return
	if not _step(_frame(C.GUARD,Vector2i.RIGHT)):return
	if parry_event.is_empty():
		result="парирование не подтверждено";stage="result"
	else:stage="answer"
	_refresh()
	if stage=="answer":arena.grab_focus()

func _wait_two() -> void:
	if stage!="answer":return
	for i in WAIT_TICKS:
		if not _step(_frame(0,Vector2i.RIGHT)):return
		waited+=1
		if snapshot.tick+1>=window_until:
			stage="result";result="истекло"
			break
	_refresh()
	if stage=="result":retry_button.grab_focus()

func _try_answer() -> void:
	if stage!="answer":return
	var at:=Vector2(snapshot.x,snapshot.y)
	var point: Vector2=arena.pointer_world_at(arena.get_global_transform_with_canvas().affine_inverse()*input.mouse_at,at)
	# Default facing is intentionally not accepted as a teaching attempt.
	var aim:=InputAdapter._quantize(point-at,4.0) if input.aim_from_mouse else InputAdapter._quantize(input.stick)
	if aim==Vector2i.ZERO:
		input.pending.clear()
		status.text="Сначала укажи направление мышью или правым стиком."
		return
	var f: Dictionary=input.frame(snapshot,point)
	if f.action_bits!=C.LIGHT:return
	var expected_tick: int=f.tick
	if not _step(f):return
	observed_target=Vector2i(snapshot.enemy_x-snapshot.x,snapshot.enemy_y-snapshot.y)
	stage="result"
	if response_event.get("tick",-1)!=expected_tick:
		result="ответ не подтверждён"
	elif response_event.kind=="damage":
		result="обычное попадание" if neutral else "импульс попал"
	elif R.COUNTER in response_event.tags and expected_tick<window_until and waited>0 and aim==OLD_AXIS \
			and observed_target.x>0 and observed_target.length_squared()<=R.PULSE_RANGE*R.PULSE_RANGE \
			and not R.pulse_contains(observed_target.x,observed_target.y,aim.x,aim.y):
		result="потеря оси"
	else:
		result="промах"
	_refresh()
	retry_button.grab_focus()

func _input(e: InputEvent) -> void:
	var k: int=e.physical_keycode if e is InputEventKey and e.physical_keycode!=0 else (e.keycode if e is InputEventKey else 0)
	var j: int=e.button_index if e is InputEventJoypadButton else -1
	if (k==KEY_ESCAPE or j in [JOY_BUTTON_BACK,JOY_BUTTON_B]) and e.is_pressed() and not e.is_echo():
		get_viewport().set_input_as_handled();_leave();return
	if stage in ["guard","answer"]:
		if e is InputEventMouseMotion and arena.get_global_rect().has_point(e.position):
			input.accept_event(e);return
		if e is InputEventJoypadMotion and e.axis in [JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]:
			input.accept_event(e);return
	if stage=="guard" and (k==KEY_Q or j==JOY_BUTTON_X) and e.is_pressed() and not e.is_echo():
		get_viewport().set_input_as_handled();_try_guard();return
	if stage!="answer":return
	if (k==KEY_T or j==JOY_BUTTON_RIGHT_SHOULDER) and e.is_pressed() and not e.is_echo():
		get_viewport().set_input_as_handled();_wait_two();return
	var click: bool=e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and arena.get_global_rect().has_point(e.position)
	if k==KEY_F or click or (j==JOY_BUTTON_A and arena.has_focus()):
		get_viewport().set_input_as_handled()
		input.accept_event(e)
		if e.is_pressed() and not e.is_echo():_try_answer()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_A:
		var b:=get_viewport().gui_get_focus_owner()
		if b is Button and is_ancestor_of(b) and not b.disabled:
			get_viewport().set_input_as_handled();b.pressed.emit()

func _refresh() -> void:
	start_button.visible=stage=="menu"
	retry_button.visible=stage!="menu"
	compare_button.visible=stage in ["guard","result"]
	wait_button.visible=stage=="answer"
	exit_button.text="В лагерь" if _return_to_camp else ("Закрыть полигон" if stage=="menu" else "К началу")
	compare_button.text="Узкий импульс" if neutral else "Обычный ответ"
	var buttons: Array[Button]=[]
	for b: Button in [start_button,retry_button,compare_button,wait_button,exit_button]:
		if b.visible:buttons.append(b)
	for i in buttons.size():
		var a:=buttons[i]
		var n:=buttons[(i+1)%buttons.size()]
		var p:=buttons[posmod(i-1,buttons.size())]
		a.focus_neighbor_bottom=a.get_path_to(n);a.focus_neighbor_right=a.get_path_to(n)
		a.focus_neighbor_top=a.get_path_to(p);a.focus_neighbor_left=a.get_path_to(p)
	if stage=="answer":
		arena.focus_neighbor_top=arena.get_path_to(retry_button)
		arena.focus_neighbor_bottom=arena.get_path_to(wait_button)
		wait_button.focus_neighbor_top=wait_button.get_path_to(arena)
		wait_button.focus_neighbor_bottom=wait_button.get_path_to(arena)
		retry_button.focus_neighbor_bottom=retry_button.get_path_to(arena)

	title.text="Узкий ответ на смещающуюся цель" if stage=="menu" else ("Обычный широкий ответ" if neutral else "Ответный импульс  ·  узкий сектор")
	match stage:
		"menu":
			copy.text="Сравни две ручные попытки: ответь сразу, а затем выжди два тика и снова ударь по исходной оси."
			status.text="Упражнение не меняет снаряжение и прогресс."
		"guard":
			copy.text="Разметка выпада уже появилась. Сделай настоящее парирование Q / X прямо перед активной фазой."
			status.text="Выпад на тике %d. Ожидается ручное парирование." % C.hazard(snapshot).get("from_tick",0)
		"answer":
			var remaining: int=window_until-snapshot.tick-1
			copy.text="Открытое окно — возможность, не универсальный тайминг. Направление выбираешь сам: мышь / правый стик; ответ — F / A или ЛКМ."
			status.text="Парирование подтверждено. До конца окна %d тиков для ввода; %d уже выждано." % [remaining,waited]
		"result":
			copy.text="Повтори и сравни. Если цель ушла с оси, сам доведи прицел. В другом бою смещение и момент ответа могут отличаться."
			status.text={
				"импульс попал":"Попадание: цель ещё в узком секторе выбранного направления.",
				"обычное попадание":"Обычный ответ попал в широком секторе. Импульс дальше, но уже.",
				"потеря оси":"Промах: окно ещё открыто, но цель успела уйти с исходной оси.",
				"истекло":"Окно истекло: следующий удар уже не будет контрударом.",
				"промах":"Промах: цель оказалась вне выбранного сектора.",
			}.get(result,"Упражнение не подтвердило результат. Повтори попытку.")
	guide.queue_redraw()
