extends "res://ui/duel/duel.gd"
## Standalone training scene. No ticket, no inventory, no disk writes.
const Pair := preload("res://training/skill_pair/pair.gd")
const Overlay := preload("res://training/skill_pair/overlay.gd")
var lab := {}
var guide := Label.new()
var layer := Overlay.new()
var requested := false
var down := false
var last_lab := ""

func _ready() -> void:
	super()
	arena.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.projection=arena
	arena.add_child(guide)
	guide.position=Vector2(12,4)
	guide.mouse_filter=Control.MOUSE_FILTER_IGNORE
	guide.add_theme_color_override("font_shadow_color",Color.BLACK)
	guide.add_theme_constant_override("shadow_offset_x",1)
	guide.add_theme_constant_override("shadow_offset_y",2)
	_sync_lab(Vector2i.RIGHT)

func start(origin: String, encounter: String = "fixture") -> bool:
	lab=Pair.init(origin,encounter)
	if lab.is_empty(): return false
	requested=false
	down=false
	last_lab=""
	var succeeded := super(origin,encounter)
	if succeeded and layer.projection: _sync_lab(Vector2i.RIGHT)
	return succeeded

func begin_challenge(_ticket: Variant, _confirmed_frames: Array = [], _record: Callable = Callable()) -> bool:
	return false

func route_event(event: InputEvent) -> void:
	var special:bool=(event is InputEventKey and not event.echo and (event.physical_keycode==KEY_C or (event.physical_keycode==0 and event.keycode==KEY_C))) or (event is InputEventJoypadButton and event.button_index==JOY_BUTTON_RIGHT_SHOULDER)
	if special:
		hud.observe_input(event)
		if event.pressed and not down: requested=true
		down=event.pressed
		return
	super(event)

func clear_live_input() -> void:
	super()
	requested=false
	down=false

func advance_seconds(delta: float) -> int:
	if not is_finite(delta) or delta<0 or snapshot.is_empty() or snapshot.outcome!="running": return 0
	remainder+=delta
	var count:=0
	while count<8 and remainder+ACCUM_EPS>=DT and snapshot.outcome=="running":
		var player:=Vector2(snapshot.x,snapshot.y)
		var mouse:Vector2=arena.pointer_world_at(arena.get_global_transform_with_canvas().affine_inverse()*input.mouse_at,player)
		var f:=input.frame(snapshot,mouse)
		var result:=Pair.step(lab,f,requested)
		requested=false
		if not result.ok: break
		remainder=maxf(0,remainder-DT)
		lab=result.state
		snapshot=lab.duel
		last_events=result.events
		last_frame=f
		if result.lab!="": last_lab=result.lab
		count+=1
		_sync_view()
		_sync_lab(Vector2i(f.aim_x,f.aim_y))
	return count

func _sync_lab(aim:Vector2i) -> void:
	layer.descriptor=Pair.shape(lab,aim)
	layer.queue_redraw()
	var name_ru:String=Pair.Def.data.shove.label if snapshot.archetype=="counter" else Pair.Def.data.return_thread.label
	var detail:String=("Заряд %d/3" % lab.charge) if snapshot.archetype=="counter" else ("Метка стоит" if lab.anchor_tick>=0 else "Нет метки")
	var remaining:=maxi(0,lab.ready-snapshot.tick-1)
	var outcome:Dictionary={"pushed":"Оттеснение","whiff":"Промах","planted":"Нить закреплена","recalled":"Возврат","expired":"Нить исчезла","unavailable":"Недоступно"}
	guide.text="ПОЛИГОН   C / RB: %s   ·   %s   ·   %s\n%s"%[name_ru,detail,"Готово" if layer.descriptor.usable else ("%.1f с"%(ceilf(10.0*remaining/C.HZ)*0.1) if remaining else "Нет заряда"),outcome.get(last_lab,"")]
