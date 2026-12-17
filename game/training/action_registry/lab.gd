extends VBoxContainer
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")
const Arena:=preload("res://ui/duel/duel_arena.gd")
const InputAdapter:=preload("res://ui/duel/duel_input.gd")
const KEYS:={KEY_F:1,KEY_SPACE:2,KEY_Q:3,KEY_E:4,KEY_C:5,KEY_V:6}
const PAD:={JOY_BUTTON_A:1,JOY_BUTTON_B:2,JOY_BUTTON_X:3,JOY_BUTTON_Y:4,JOY_BUTTON_LEFT_SHOULDER:5,JOY_BUTTON_RIGHT_SHOULDER:6}
const LOADOUT:={"counter":["guard","shove","stone_debt","break_stride"],"trapper":["mine","return_thread","false_trail","draw_snare"]}
const LABELS:={"guard":"Парирование","shove":"Сдвиг","stone_debt":"Долг","break_stride":"Перехват",
	"mine":"Мина","return_thread":"Нить","false_trail":"След","draw_snare":"Растяжка"}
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
	header.add_child(bar)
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

func launch(id:String)->void:
	var ctx:Dictionary={"profile_id":"training_local","origin":id,"ticket_scope":("training/"+id).sha256_text(),
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":R.rules_sha()}
	var stamp:=V.make_stamp(ctx,LOADOUT[id])
	lock=R.bind(stamp,ctx,stamp.sha)
	s=R.initial(id,lock)
	origin=id
	held.clear()
	pending=0
	adapter=InputAdapter.new()
	remainder=0.0
	latest=""
	_redraw([])

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		held.clear()
		pending=0
		adapter=InputAdapter.new()

func route(event:InputEvent)->void:
	var slot:=0
	var pressed:=false
	if event is InputEventKey and not event.echo:
		var key:int=event.physical_keycode if event.physical_keycode else event.keycode
		slot=int(KEYS.get(key,0))
		pressed=event.pressed
		if event.pressed and key in [KEY_1,KEY_2,KEY_R]:
			launch("counter" if key==KEY_1 else ("trapper" if key==KEY_2 else origin))
			return
	elif event is InputEventJoypadButton:
		slot=int(PAD.get(event.button_index,0))
		pressed=event.pressed
		if event.pressed and event.button_index in [JOY_BUTTON_START,JOY_BUTTON_BACK]:
			launch(("trapper" if origin=="counter" else "counter") if event.button_index==JOY_BUTTON_BACK else origin)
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
	if s.is_empty() or s.duel.outcome!="running": return false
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
		var id:String=LOADOUT[origin][i]
		var key:String=["Q/X","E/Y","C/LB","V/RB"][i]
		var time:=maxi(0,int(s.ready.get(id,0))-s.duel.tick)
		kit.append(key+": "+str(LABELS[id])+(" (%d т.)"%time if time else ""))
	guide.text="F/A: удар  ·  Пробел/B: рывок  ·  "+"  ·  ".join(kit)
	var effect:Dictionary={"pushed":"Оттеснение","anchor":"Нить закреплена","recall":"Возврат к метке","debt_bank":"Контрудар отложен","debt_spend":"Подход задержан","decoy":"След оставлен","decoy_lure":"Часовой ударил по следу",
		"stride_windup":"Подготовка перехвата","stride_intercept":"Подход перехвачен","stride_miss":"Перехват не достал","snare_line":"Растяжка поставлена","snare_trip":"Растяжка сработала"}
	feedback.text=effect.get(latest,"Приём недоступен" if latest.ends_with("_unavailable") else "")
