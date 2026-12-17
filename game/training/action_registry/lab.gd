extends VBoxContainer
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")
const Arena:=preload("res://ui/duel/duel_arena.gd")
const InputAdapter:=preload("res://ui/duel/duel_input.gd")
const KEYS:={KEY_F:1,KEY_SPACE:2,KEY_Q:3,KEY_E:4,KEY_C:5,KEY_V:6}
const PAD:={JOY_BUTTON_A:1,JOY_BUTTON_B:2,JOY_BUTTON_X:3,JOY_BUTTON_Y:4,JOY_BUTTON_LEFT_SHOULDER:5,JOY_BUTTON_RIGHT_SHOULDER:6}
const LOADOUT:={"counter":["guard","shove","stone_debt","break_stride"],"trapper":["mine","return_thread","false_trail","draw_snare"]}
const LABELS:={"guard":"Парирование","shove":"Сдвиг","stone_debt":"Долг","break_stride":"Перехват",
	"mine":"Мина","return_thread":"Нить","false_trail":"След","draw_snare":"Растяжка",
	"shoulder_vault":"Плечевой прыжок","retract_mine":"Перетяжка мины",
	"ward_post":"Заслон","slip_knot":"Скользящий узел",
	"bind_plate":"Стяжка брони","exposed_fuse":"Открытый запал"}
var arena:=Arena.new()
var header:=HBoxContainer.new()
var bar:=Label.new()
var feedback:=Label.new()
var guide:=Label.new()
var adapter:=InputAdapter.new()
var lock:V.Lock
var s:Dictionary={}
var held:Dictionary={}
var pending:int=0
var origin:="counter"
var remainder:=0.0
var latest:=""
var kits:Dictionary=LOADOUT.duplicate(true)
var battle_serial:=0
var planning:=false
var draft:Array=[]
var menu_origin:=""
var menu_index:=0
var loadout_menu:=VBoxContainer.new()
var choices:Array[Button]=[]
var begin_button:=Button.new()
var cancel_button:=Button.new()


class Markers extends Control:
	var scene:Control
	func at(p:Vector2i)->Vector2: return scene.arena.screen_point(Vector2(p))
	func _draw()->void:
		if scene.s.is_empty(): return
		var state:Dictionary=scene.s
		var amber:=Color("edc174")
		var cyan:=Color("6eefdf")
		if not state.anchor.is_empty():
			var a:Vector2=at(state.anchor.at)
			var b:Vector2=at(R._actor(state.duel))
			draw_dashed_line(b,a,cyan,2.0,6.0)
			draw_arc(a,7,0,TAU,10,cyan,2)
		if not state.decoy.is_empty():
			var p:=at(state.decoy.at)
			draw_rect(Rect2(p-Vector2(5,5),Vector2(10,10)),amber,false,2)
		if not state.snare.is_empty():
			var p:Vector2i=state.snare.center
			var axis:Vector2=Vector2(state.snare.aim).normalized()
			var half:Vector2=axis.orthogonal()*float(R.RULES.data.skills.draw_snare.half_width)
			# Keep sub-unit perpendicular precision when projecting diagonal boundaries.
			var m:Vector2=scene.arena.screen_point(Vector2(p)-half)
			var n:Vector2=scene.arena.screen_point(Vector2(p)+half)
			draw_line(m,n,cyan,2)
			draw_line(at(p),at(p+Vector2i(axis*45.0)),cyan,2)
		for marker in ["ward","slip"]:
			if state[marker].is_empty(): continue
			var data:Dictionary=state[marker]
			var center:=Vector2(data.center)
			var facing:=Vector2(data.aim).normalized()
			var id:="ward_post" if marker=="ward" else "slip_knot"
			var half:=facing.orthogonal()*float(R.RULES.data.skills[id].half_width)
			var tint:=amber if marker=="ward" else cyan
			var head:=facing if marker=="ward" else Vector2(data.step_dir).normalized()
			var mid:Vector2=scene.arena.screen_point(center)
			draw_line(scene.arena.screen_point(center-half),scene.arena.screen_point(center+half),tint,4 if marker=="ward" else 2)
			draw_line(mid,scene.arena.screen_point(center+head*75),tint,2)
		if not state.plate.is_empty():
			var foe:=R._enemy(state.duel)
			var p:=at(foe)
			draw_arc(p,10,0,TAU,10,amber,2)
			draw_line(p,at(foe+state.plate.facing*80),amber,2)
		if not state.fuse.is_empty() or not state.fallback.is_empty():
			var rule:Dictionary=R.RULES.data.skills.exposed_fuse
			var screen:=Vector2i(int(rule.cover_x),int(rule.cover_y))
			var contour:=PackedVector2Array()
			for i in range(24):
				var u:=Vector2.from_angle(TAU*float(i)/24.0)
				contour.append(scene.arena.screen_point(Vector2(screen)+u*float(rule.cover_radius)))
			draw_colored_polygon(contour,Color("263a44"))
		if not state.fuse.is_empty():
			var f:Dictionary=state.fuse
			var p:=at(f.center)
			draw_arc(p,8,0,TAU,12,amber,2)
			draw_arc(p,11,0,TAU*minf(1.0,float(f.warm)/float(R.RULES.data.skills.exposed_fuse.warm)),12,cyan,2)
			draw_dashed_line(p,at(f.detour),cyan,1,6)
		if not state.fallback.is_empty():
			var q:=at(state.fallback.at)
			draw_rect(Rect2(q-Vector2(4,4),Vector2(8,8)),cyan,false,2)
		if not state.intercept.is_empty():
			var p:Dictionary=state.intercept
			var axis:Vector2=Vector2(p.aim).normalized()
			var distance:=float(R.RULES.data.skills.break_stride.reach)
			var corner:Vector2=Vector2(p.origin)
			var left:Vector2=scene.arena.screen_point(corner+axis.rotated(-PI/4)*distance)
			var right:Vector2=scene.arena.screen_point(corner+axis.rotated(PI/4)*distance)
			draw_line(at(p.origin),left,amber,2)
			draw_line(at(p.origin),right,amber,2)
			draw_line(at(p.origin),scene.arena.screen_point(corner+axis*distance),amber,1)

var overlay:=Markers.new()

func _ready()->void:
	add_child(header)
	for pair in [["counter","1 Страж"],["trapper","2 Ловчий"],["","R Повтор"]]:
		var button:=Button.new()
		button.text=pair[1]
		var id:String=pair[0]
		button.pressed.connect(func(): launch(origin if id=="" else id))
		header.add_child(button)
	var planner:=Button.new()
	planner.text="Снаряжение / Start"
	planner.pressed.connect(func(): open_loadout(origin))
	header.add_child(planner)
	header.add_child(bar)
	add_child(loadout_menu)
	var title:=Label.new()
	title.text="УЧЕБНЫЙ КОМПЛЕКТ  ·  4 слота фиксируются до конца попытки"
	loadout_menu.add_child(title)
	var hint:=Label.new()
	hint.text="↑ ↓ / крестовина: слот  ·  ← → / A: выбор  ·  Enter / Start: новый бой  ·  Esc / B: назад"
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	loadout_menu.add_child(hint)
	for i in range(V.SLOT_COUNT):
		var choice:=Button.new()
		choice.custom_minimum_size.y=36
		choice.pressed.connect(func(): cycle_slot(i,1))
		loadout_menu.add_child(choice)
		choices.append(choice)
	begin_button.text="Зафиксировать комплект и начать"
	begin_button.custom_minimum_size.y=36
	begin_button.pressed.connect(accept_loadout)
	loadout_menu.add_child(begin_button)
	cancel_button.text="Вернуться к текущей попытке"
	cancel_button.pressed.connect(cancel_loadout)
	loadout_menu.add_child(cancel_button)
	loadout_menu.hide()
	add_child(arena)
	arena.size_flags_vertical=Control.SIZE_EXPAND_FILL
	arena.add_child(overlay)
	overlay.scene=self
	overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(feedback)
	add_child(guide)
	guide.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	launch("counter")

func launch(id:String, candidate:Array=[])->bool:
	if id not in kits: return false
	var serial:=battle_serial+1
	var chosen:Array=kits[id] if candidate.is_empty() else candidate
	var ctx:Dictionary={"profile_id":"training_local","origin":id,"ticket_scope":("training/"+id+"/"+str(serial)).sha256_text(),
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":R.rules_sha()}
	# The menu promises all four filled; codec supports empty slots for other
	# clients, but this training entry does not admit an incomplete menu kit.
	if chosen.size()!=V.SLOT_COUNT or "" in chosen: return false
	var stamp:=V.make_stamp(ctx,chosen)
	if stamp.is_empty(): return false
	var issued:=R.bind(stamp,ctx,stamp.sha)
	var initial:Dictionary=R.initial(id,issued)
	if initial.is_empty(): return false
	battle_serial=serial
	kits[id]=chosen.duplicate()
	lock=issued
	s=initial
	origin=id
	held.clear()
	pending=0
	adapter=InputAdapter.new()
	remainder=0.0
	latest=""
	_redraw([])
	return true

func open_loadout(id:String)->void:
	if id not in kits or planning: return
	planning=true
	menu_origin=id
	draft=kits[id].duplicate()
	menu_index=0
	loadout_menu.show()
	arena.hide()
	feedback.hide()
	guide.hide()
	held.clear()
	pending=0
	_refresh_choices()

func _refresh_choices()->void:
	for i in range(V.SLOT_COUNT):
		var key:String=["Q / X","E / Y","C / LB","V / RB"][i]
		choices[i].text=key+"   "+str(LABELS[draft[i]])
	choices[menu_index].grab_focus()

func cycle_slot(slot:int,direction:int)->void:
	if not planning or slot<0 or slot>=V.SLOT_COUNT: return
	var allowed:Array=V.REGISTRY_WHITELIST[menu_origin]
	var from:=allowed.find(draft[slot])
	for i in range(1,allowed.size()+1):
		var value:String=allowed[posmod(from+i*direction,allowed.size())]
		if value not in draft:
			draft[slot]=value
			break
	menu_index=slot
	_refresh_choices()

func _close_loadout()->void:
	planning=false
	loadout_menu.hide()
	arena.show()
	feedback.show()
	guide.show()
	held.clear()
	pending=0
	adapter=InputAdapter.new()
	remainder=0.0

func accept_loadout()->void:
	if not planning or draft.size()!=V.SLOT_COUNT: return
	if launch(menu_origin,draft): _close_loadout()

func cancel_loadout()->void:
	if not planning: return
	_close_loadout()

func _plan_input(event:InputEvent)->bool:
	var cmd:=""
	if event is InputEventKey and event.pressed and not event.echo:
		var key:int=event.physical_keycode if event.physical_keycode else event.keycode
		cmd={KEY_UP:"up",KEY_DOWN:"down",KEY_LEFT:"prev",KEY_RIGHT:"next",KEY_ENTER:"apply",KEY_ESCAPE:"cancel"}.get(key,"")
	elif event is InputEventJoypadButton and event.pressed:
		cmd={JOY_BUTTON_DPAD_UP:"up",JOY_BUTTON_DPAD_DOWN:"down",JOY_BUTTON_DPAD_LEFT:"prev",JOY_BUTTON_DPAD_RIGHT:"next",
			JOY_BUTTON_A:"next",JOY_BUTTON_B:"cancel",JOY_BUTTON_START:"apply"}.get(event.button_index,"")
	match cmd:
		"up","down":
			menu_index=posmod(menu_index+(1 if cmd=="down" else -1),V.SLOT_COUNT)
			_refresh_choices()
		"prev","next":
			cycle_slot(menu_index,1 if cmd=="next" else -1)
		"apply": accept_loadout()
		"cancel": cancel_loadout()
	return cmd!=""

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		held.clear()
		pending=0
		adapter=InputAdapter.new()

func route(event:InputEvent)->void:
	if planning:
		if _plan_input(event): get_viewport().set_input_as_handled()
		return
	var slot:=0
	var pressed:=false
	if event is InputEventKey and not event.echo:
		var key:int=event.physical_keycode if event.physical_keycode else event.keycode
		slot=int(KEYS.get(key,0))
		pressed=event.pressed
		if event.pressed and key==KEY_TAB:
			open_loadout(origin)
			get_viewport().set_input_as_handled()
			return
		if event.pressed and key in [KEY_1,KEY_2,KEY_R]:
			launch("counter" if key==KEY_1 else ("trapper" if key==KEY_2 else origin))
			return
	elif event is InputEventJoypadButton:
		slot=int(PAD.get(event.button_index,0))
		pressed=event.pressed
		if event.pressed and event.button_index in [JOY_BUTTON_START,JOY_BUTTON_BACK]:
			if event.button_index==JOY_BUTTON_START: open_loadout(origin)
			else: launch("trapper" if origin=="counter" else "counter")
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and not arena.get_global_rect().has_point(event.position): return
		slot=V.SHARED_LIGHT
		pressed=event.pressed
	adapter.accept_event(event)
	if slot!=0:
		held[slot]=pressed
		if pending==0 and pressed and slot!=s.get("pressed",0): pending=slot

func _input(event:InputEvent)->void:
	if not s.is_empty(): route(event)

func _physics_process(delta:float)->void:
	remainder+=delta
	for i in 8:
		if remainder+0.0000000001<1.0/60 or not advance(): break
		remainder=maxf(0,remainder-1.0/60)

func advance()->bool:
	if planning or s.is_empty() or s.duel.outcome!="running": return false
	var position:=Vector2(s.duel.x,s.duel.y)
	var mouse:Vector2=arena.pointer_world_at(arena.get_global_transform_with_canvas().affine_inverse()*adapter.mouse_at,position)
	var normal:Dictionary=adapter.frame(s.duel,mouse)
	var current:int=s.pressed
	var action:=current
	var edge:=V.NONE
	if current!=0:
		edge=V.HOLD if held.get(current,false) else V.RELEASE
	else:
		action=pending
		pending=0
		if action==0:
			for i in range(1,7):
				if held.get(i,false):
					action=i
					break
		edge=V.PRESS if action!=0 else V.NONE
	var wire:Dictionary={"version":2,"tick":normal.tick,"actor_id":1,"move_x":normal.move_x,"move_y":normal.move_y,
		"aim_x":normal.aim_x,"aim_y":normal.aim_y,"action_slot":action,"edge":edge}
	var raw:=V.encode(wire,lock,normal.tick,s.pressed)
	var next:=R.advance(s,lock,raw)
	if not next.ok:
		feedback.text="Тренировка остановлена: "+str(next.error)
		return false
	s=next.state
	if not next.effects.is_empty(): latest=next.effects.back()
	_redraw(next.events)
	return true

func _redraw(events:Array)->void:
	arena.observe_snapshot(s.duel,events)
	overlay.queue_redraw()
	bar.text="   ПОЛИГОН V2   Жизнь %d/12  ·  Часовой %d/12  ·  Заряд %d/6"%[s.duel.hp,s.duel.enemy_hp,s.energy]
	var kit:PackedStringArray=[]
	for i in range(4):
		var id:String=lock.skill_at(i)
		var key:String=["Q/X","E/Y","C/LB","V/RB"][i]
		var time:=maxi(0,int(s.ready.get(id,0))-s.duel.tick)
		kit.append(key+": "+str(LABELS[id])+(" (%d т.)"%time if time else ""))
	guide.text="F/A: удар  ·  Пробел/B: рывок  ·  "+"  ·  ".join(kit)
	var effect:Dictionary={"pushed":"Оттеснение","anchor":"Нить закреплена","recall":"Возврат к метке","debt_bank":"Контрудар отложен","debt_spend":"Подход задержан","decoy":"След оставлен","decoy_lure":"Часовой ударил по следу",
		"stride_windup":"Подготовка перехвата","stride_intercept":"Подход перехвачен","stride_miss":"Перехват не достал","snare_line":"Растяжка поставлена","snare_trip":"Растяжка сработала","vault":"Прыжок за спину","vault_miss":"Нельзя перепрыгнуть сейчас",
		"mine_rearmed":"Мина смещена и взводится заново","retract_miss":"Мина вне досягаемости перетяжки",
		"ward_placed":"Заслон установлен","ward_block":"Заслон принял удар","slip_tied":"Узел завязан","slip_side":"Узел перенёс вбок",
		"plate_bound":"Стяжка зацепилась за боковую пластину","plate_miss":"Нужен открытый фланг","plate_turn":"Стяжка задержала разворот",
		"fuse_laid":"Запал оставлен на пути","fuse_detour":"Часовой ушёл к запасной точке","fuse_broken":"Часовой погасил невзведённый запал","fallback_reached":"Запасная точка пройдена"}
	feedback.text=effect.get(latest,"Приём недоступен" if latest.ends_with("_unavailable") else "")
