extends Control
## A non-authoritative, closed exercise. Only the player places a real mine;
## Arena and Core still own all geometry, timing, damage and visuals.
signal close_requested
const C:=preload("res://core/combat/fixture_combat.gd")
const Rules:=preload("res://core/combat/signature_rules.gd")
const InputAdapter:=preload("res://ui/duel/duel_input.gd")
const S:=preload("res://ui/quarry/skin.gd")
const DT:=1.0/C.HZ
const PLAYBACK:=0.40 # Teaching playback only. Frame numbers never change.
const PROBE_END:=30
const CASES:={"center":Vector2i(-420,0),"side":Vector2i(-330,560),"early":Vector2i(-15,287)}
const SCENE_LABELS:={"center":"1 / 2   Пустой центр","side":"2 / 2   Боковой проход","early":"Дополнительно   Слишком рано"}
const AIM_TIP:=Vector2(268,0)
var arena := DrillArena.new()
var overlay := Guide.new()
var snapshot := {}
var input := InputAdapter.new()
var lesson := "center"
var stage := "aim"
var observed := {}
var trajectory: Array[Vector2] = []
var last_event := {}
var remainder := 0.0
var center_passed := false
var result := ""
var heading: Label
var copy: Label
var result_label: Label
var controls_hint: Label
var exit_button: Button
var retry_button: Button
var early_button: Button
var next_button: Button

class DrillArena extends "res://ui/duel/duel_arena.gd":
	# Camera magnification applies to this bounded training field only.
	func scale_pixels() -> float:
		return minf(size.x/1250.0,size.y/780.0)

class Guide extends Control:
	const GUIDE_WHITE:=Color("#e9e9d8")
	const GUIDE_LINE:=Color("#9db2b6")
	var scene: Control
	func _draw() -> void:
		if scene == null or scene.snapshot.is_empty(): return
		var field: Control=scene.arena
		# This arrow is an instruction, not a cursor or a hit surface.
		var at: Vector2=field.screen_point(Vector2.ZERO)
		var aim: Vector2=field.screen_point(scene.AIM_TIP)
		var guide:=PackedVector2Array([at.lerp(aim,0.64),aim])
		var direction:=Vector2.RIGHT.rotated((aim-at).angle())
		var wing:=direction.orthogonal()
		var head:=PackedVector2Array([aim-direction*8+wing*5,aim,aim-direction*8-wing*5])
		for piece in [guide,head]:
			draw_polyline(piece,Color("#121a23"),5,false)
			draw_polyline(piece,GUIDE_WHITE,2,false)
		draw_string(ThemeDB.fallback_font,aim+Vector2(13,2),"НАПРАВЛЕНИЕ МИНЫ",HORIZONTAL_ALIGNMENT_LEFT,-1,12,GUIDE_WHITE)
		# Only actual previously observed target positions. No synthetic path.
		for point: Vector2 in scene.trajectory:
			var p: Vector2=field.screen_point(point)
			draw_rect(Rect2(p-Vector2(2,2),Vector2(4,4)),GUIDE_LINE,false,1)
		var mine: Dictionary=C.mine_geometry(scene.snapshot)
		if not mine.is_empty():
			var center: Vector2=field.screen_point(Vector2(mine.x,mine.y))
			draw_line(center+Vector2(-3,0),center+Vector2(3,0),GUIDE_WHITE,1)
			draw_line(center+Vector2(0,-3),center+Vector2(0,3),GUIDE_WHITE,1)

func _ready() -> void:
	var bg:=ColorRect.new();bg.color=S.BG;bg.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(bg);bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var body:=VBoxContainer.new()
	body.add_theme_constant_override("separation",0)
	add_child(body);body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var top:=S.box(S.DEEP,S.EDGE,12,6)
	body.add_child(top)
	var col:=VBoxContainer.new();col.add_theme_constant_override("separation",3);top.add_child(col)
	var row:=HBoxContainer.new();row.add_theme_constant_override("separation",6);col.add_child(row)
	var title:=S.label("ПОЛИГОН   /   МИНА-ВЕЕР",15,S.AMBER)
	title.size_flags_horizontal=SIZE_EXPAND_FILL;row.add_child(title)
	retry_button=_button(row,"Повторить",func(): reset_attempt(lesson))
	early_button=_button(row,"Проверить ранний проход",_swap_early)
	exit_button=_button(row,"Выйти с полигона",_exit)
	heading=S.label("",22)
	col.add_child(heading)
	copy=S.label("",15,S.SOFT)
	copy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;col.add_child(copy)
	arena.size_flags_vertical=SIZE_EXPAND_FILL;arena.mouse_filter=MOUSE_FILTER_IGNORE
	arena.clip_contents=true;body.add_child(arena)
	overlay.scene=self;overlay.mouse_filter=MOUSE_FILTER_IGNORE
	arena.add_child(overlay);overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bottom:=S.box(S.DEEP,S.EDGE,12,6);body.add_child(bottom)
	var tail:=VBoxContainer.new();tail.add_theme_constant_override("separation",3);bottom.add_child(tail)
	var foot:=HBoxContainer.new();foot.add_theme_constant_override("separation",8);tail.add_child(foot)
	result_label=S.label("",17,S.ICE)
	result_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	result_label.size_flags_horizontal=SIZE_EXPAND_FILL
	foot.add_child(result_label)
	next_button=_button(foot,"К боковому проходу",_advance_lesson)
	controls_hint=S.label("Прицел: мышь / правый стик   ·   Поставить: E / Y   ·   Выйти: Esc / Back",14,S.SOFT)
	tail.add_child(controls_hint)
	_link_focus()
	reset_attempt("center")
	retry_button.grab_focus()

func _button(parent: Container,text: String,cb: Callable) -> Button:
	var button:=Button.new()
	button.text=text;button.custom_minimum_size.y=35;S.button(button)
	parent.add_child(button);button.pressed.connect(cb)
	return button

func _link_focus() -> void:
	var options: Array[Button]=[retry_button,early_button,exit_button,next_button]
	for i in options.size():
		var a:=options[i]
		var b:=options[(i+1)%options.size()]
		var p:=options[posmod(i-1,options.size())]
		a.focus_neighbor_left=a.get_path_to(p)
		a.focus_neighbor_right=a.get_path_to(b)
		a.focus_neighbor_top=a.get_path_to(p)
		a.focus_neighbor_bottom=a.get_path_to(b)

func set_reduced_effects(value: bool) -> void:
	arena.set_reduced_effects(value)

func reset_attempt(which: String) -> void:
	lesson=which if CASES.has(which) else "center"
	stage="aim";result="";observed={};trajectory=[];last_event={};remainder=0.0
	input=InputAdapter.new()
	var entry: Vector2i=CASES[lesson]
	snapshot=C.initial_state("trapper","fixture",0,[Rules.TRAP])
	# Seed a controlled recovery pass. Existing recovery movement steps back
	# to the sentinel's home; lesson code never changes actor positions later.
	snapshot.phase="recover"
	snapshot.enemy_x=entry.x
	snapshot.enemy_y=entry.y
	_sync([],{})

func _advance_lesson() -> void:
	if not center_passed: return
	if lesson=="side":
		center_passed=false
		reset_attempt("center")
	else:
		reset_attempt("side")
	retry_button.grab_focus()

func _swap_early() -> void:
	reset_attempt(("side" if center_passed else "center") if lesson=="early" else "early")
	early_button.grab_focus()

func _exit() -> void:
	set_process_input(false)
	set_physics_process(false)
	if close_requested.get_connections().is_empty(): get_tree().quit()
	else: close_requested.emit()

func _input(event: InputEvent) -> void:
	var esc: bool=event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE
	var back: bool=event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_BACK,JOY_BUTTON_B]
	if esc or back:
		get_viewport().set_input_as_handled()
		_exit()
		return
	if stage!="aim":return
	if event is InputEventMouseMotion and arena.get_global_rect().has_point(event.position):
		input.accept_event(event)
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]:
		input.accept_event(event)
	elif (event is InputEventKey and (event.physical_keycode==KEY_E or (event.physical_keycode==0 and event.keycode==KEY_E))) or (event is InputEventJoypadButton and event.button_index==JOY_BUTTON_Y):
		input.accept_event(event)
		get_viewport().set_input_as_handled()
		if event.pressed:
			_try_place()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.button_index==JOY_BUTTON_A:
		var b:=get_viewport().gui_get_focus_owner()
		if b is Button and is_ancestor_of(b) and not b.disabled:
			get_viewport().set_input_as_handled()
			b.pressed.emit()

func _try_place() -> void:
	var at := Vector2(snapshot.x,snapshot.y)
	var mouse: Vector2=arena.pointer_world_at(arena.get_global_transform_with_canvas().affine_inverse()*input.mouse_at,at)
	# Live combat falls back to facing right when it has no aim. In a
	# lesson that is specifically about direction, require actual input.
	var direction:=InputAdapter._quantize(mouse-at,4.0) if input.aim_from_mouse else InputAdapter._quantize(input.stick)
	if direction==Vector2i.ZERO:
		input.pending.clear()
		result_label.text="Сначала задай направление мышью или правым стиком."
		return
	var f: Dictionary=input.frame(snapshot,mouse)
	if f.action_bits!=C.PLACE:
		return
	stage="watch"
	_accept(f)

func _physics_process(delta: float) -> void:
	advance_lesson(delta)

func advance_lesson(delta: float) -> void:
	if stage!="watch" or not is_finite(delta) or delta<0:return
	remainder+=delta*PLAYBACK
	while remainder>=DT and stage=="watch":
		remainder-=DT
		var f: Dictionary={"tick":snapshot.tick+1,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}
		_accept(f)

func _accept(f: Dictionary) -> void:
	var r:=C.step(snapshot,f)
	if not r.ok:
		stage="result";result="ошибка";_sync([],{});return
	snapshot=r.state
	if snapshot.tick%2==0:
		trajectory.append(Vector2(snapshot.enemy_x,snapshot.enemy_y))
	var mine:=C.mine_geometry(snapshot)
	# A triggered mine disappears from the state; its damage event carries
	# the same last geometry and verifies the armed tick before contact.
	for ev: Dictionary in r.events:
		if ev.kind=="place":observed.placed=ev.mine_zone.duplicate(true)
		if ev.kind=="armed":observed.armed=ev.tick
		if ev.kind=="damage" and ev.source==C.MINE and Rules.TRAP in ev.tags:
			last_event=ev.duplicate(true)
	if not mine.is_empty():
		var dx: int=snapshot.enemy_x-mine.x
		var dy: int=snapshot.enemy_y-mine.y
		if not observed.has("center") and snapshot.tick>mine.armed_tick and dx>0 and dy==0 and dx*dx<=mine.radius*mine.radius and not Rules.fan_contains(dx,dy,mine.heading_x,mine.heading_y):
			observed.center=snapshot.tick
		if not observed.has("early") and snapshot.tick<=mine.armed_tick and Rules.fan_contains(dx,dy,mine.heading_x,mine.heading_y):
			observed.early=snapshot.tick
	if snapshot.tick>=PROBE_END or not last_event.is_empty():
		stage="result"
		var zone: Dictionary=observed.get("placed",{})
		if zone.get("heading_x")!=1 or zone.get("heading_y")!=0:
			result="другое направление"
		elif lesson=="center" and observed.has("center") and last_event.is_empty():
			result="пустой центр"
			center_passed=true
		elif lesson=="early" and observed.has("early") and last_event.is_empty():
			result="слишком рано"
		elif lesson=="side" and not last_event.is_empty() and last_event.tick>zone.get("armed_tick",C.MAX_TICK):
			result="боковое попадание"
		else:
			result="неподтверждённый результат"
	_sync(r.events,f)

func _sync(events: Array, f: Dictionary) -> void:
	arena.observe_snapshot(snapshot,events,f)
	overlay.queue_redraw()
	heading.text=SCENE_LABELS[lesson]
	copy.text={"center":"Наведи мину по белой стрелке. Часовой пройдёт по оси: между лепестками нет поражения.",
		"side":"Снова направь мину по стрелке. Теперь Часовой выходит сбоку, когда мина уже взведена.",
		"early":"Та же мина и боковой путь, но Часовой пересечёт лепесток до полного взвода."}[lesson]
	early_button.text="Вернуться к основному уроку" if lesson=="early" else "Проверить ранний проход"
	next_button.visible=stage=="result" and result in ["пустой центр","боковое попадание"]
	next_button.text="К боковому проходу" if lesson=="center" else "Сначала"
	match stage:
		"aim": result_label.text="Направь мину и нажми E / Y. Здесь точка установки фиксирована."
		"watch":
			var zone:=C.mine_geometry(snapshot)
			if not zone.is_empty():
				result_label.text="Взведена  ·  замедленный показ пути" if snapshot.tick>=zone.armed_tick else "Взвод   ·   %.2f с" % (float(zone.armed_tick-snapshot.tick)/C.HZ)
		"result":
			result_label.text={
				"пустой центр":"Промах: мина взвелась, но Часовой прошёл в щели между лепестками.",
				"боковое попадание":"Попадание: Часовой вошёл в лепесток после взвода. В бою выманивай его вбок.",
				"слишком рано":"Промах: Часовой был в лепестке, но покинул его до взвода.",
				"другое направление":"Мина смотрела не по стрелке. Повтори попытку и задай направление сам.",
				"ошибка":"Не удалось начать попытку. Можно повторить упражнение.",
				"неподтверждённый результат":"Результат не подтверждён. Повтори упражнение."}.get(result,"")
