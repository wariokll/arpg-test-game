extends RefCounted
## Presentation of opted-in earned skills. Same-height sibling of the normal input hint.
const S:=preload("res://ui/quarry/skin.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Ward:=preload("res://training/boss_ward/ward_replay.gd")

const Trail:=preload("res://training/boss_false_trail/trail_replay.gd")
const BLOCK_NOTE_TICKS:=30
const REDIRECT_NOTE_TICKS:=30
var _row:HBoxContainer
var _hint:Label
var status:Label
var _hint_alignment:=HORIZONTAL_ALIGNMENT_CENTER
var _hint_flags:=Control.SIZE_FILL
var _last_tick:=-1
var _block_tick:=-100
var _redirect_tick:=-100

func reset_feedback()->void:
	_last_tick=-1
	_block_tick=-100
	_redirect_tick=-100

func _mount(input_hint:Label)->void:
	var dock:=input_hint.get_parent()
	var at:=input_hint.get_index()
	_hint=input_hint
	_hint_alignment=_hint.horizontal_alignment
	_hint_flags=_hint.size_flags_horizontal
	_row=HBoxContainer.new()
	_row.name="EarnedWardFooter"
	_row.add_theme_constant_override("separation",12)
	_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	dock.add_child(_row)
	dock.move_child(_row,at)
	_hint.reparent(_row,false)
	_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	_hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	status=S.label("",_hint.get_theme_font_size("font_size"),S.INK)
	status.name="EarnedWardStatus"
	status.focus_mode=Control.FOCUS_NONE
	status.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_row.add_child(status)

func detach()->void:
	if not is_instance_valid(_row):return
	var dock:=_row.get_parent()
	var at:=_row.get_index()
	_hint.reparent(dock,false)
	dock.move_child(_hint,at)
	_hint.horizontal_alignment=_hint_alignment
	_hint.size_flags_horizontal=_hint_flags
	_row.hide()
	_row.queue_free()
	_row=null
	status=null
	reset_feedback()

func sync(input_hint:Label,snapshot:Dictionary,events:Array,pad:bool,effects:Array=[])->void:
	if not is_instance_valid(_row):_mount(input_hint)
	var t:int=snapshot.tick
	if t<_last_tick:reset_feedback()
	if snapshot.has("trail_study"):
		status.name="EarnedTrailStatus"
		_sync_trail(snapshot,events,effects,pad)
		_last_tick=t
		return
	status.name="EarnedWardStatus"
	for event:Dictionary in events:
		if event.get("tick")==t and event.get("kind")=="ward_block" and event.get("skill_id")=="ward_post" and (
				event.get("source")==C.PLAYER and event.get("target")==C.PLAYER and event.get("effect_id")=="covered"):
			_block_tick=t
			break
	_last_tick=t
	var state:Dictionary=snapshot.ward_study
	var copy:=""
	if t-_block_tick in range(BLOCK_NOTE_TICKS):
		copy="Удар остановлен"
	elif not state.ward.is_empty():
		copy="На поле" if state.ward.arms<=t else "Взводится"
		var hazard:=C.hazard(snapshot)
		if not hazard.is_empty() and hazard.get("behavior")!="lunge" and snapshot.warn_tick<state.ward.arms:
			copy+="; поздно для удара"
	elif state.energy<Ward.Cost:
		copy="Нет заряда"
	elif t+1<state.ready_at:
		copy="Перезарядка"
	elif t+1<snapshot.dash_until:
		copy="После рывка"
	elif state.held:
		copy="Отпустите кнопку"
	else:
		copy="Готов"
	status.text="Заслон [%s]   ·   %d/%d   ·   %s"%["RB" if pad else "G",state.energy,Ward.Charge,copy]

func _sync_trail(s:Dictionary,events:Array,effects:Array,pad:bool)->void:
	var t:int=s.tick
	if effects.has("trail_redirected"):
		for event:Dictionary in events:
			if event.get("tick")==t and event.get("kind")=="warning" and event.get("source")==C.ENEMY and event.get("skill_id") in Trail.ALLOWED_WARNINGS:
				_redirect_tick=t
				break
	var state:Dictionary=s.trail_study
	var copy:=""
	if t-_redirect_tick in range(REDIRECT_NOTE_TICKS):
		copy="Цель переведена"
	elif not state.marker.is_empty():
		var locked:bool=s.phase in ["warning","active"]
		if state.marker.arms>t:copy="Взводится"
		elif locked:copy="На поле"
		else:copy="Ждёт наведения"
		if locked:copy+="; цель закреплена"
	elif state.energy<Trail.Cost:
		copy="Нет заряда"
	elif t+1<state.ready_at:
		copy="Перезарядка"
	elif t+1<s.dash_until:
		copy="После рывка"
	elif state.held:
		copy="Отпустите кнопку"
	else:
		copy="Готов"
	status.text="Ложный след [%s]   ·   %d/%d   ·   %s"%["RB" if pad else "G",state.energy,Trail.Charge,copy]
