extends "res://ui/expedition_host/launcher.gd"
## Candidate-only scene. Stock main.tscn still instantiates the original Launcher.
const Water:=preload("res://training/spillway_probe/campaign_coordinator.gd")
const CrossingRoom:=preload("res://training/spillway_probe/campaign_room.gd")
const CrossingDesk:=preload("res://training/spillway_probe/campaign_desk.gd")
const WATER_ROW:="water_campaign"
const CROSSING_ROW:="crossing_enter"
var _water_confirm:=false
var _water_row:Button
var _crossing:Control
var _crossing_ticket:Dictionary={}
var _crossing_reply:Dictionary={}

func _water_slot()->String:
	var path:=Water.profile_slot()
	if Water._dedicated_slot(path,true):return "absent"
	if not Water._dedicated_slot(path,false) or Water._read_scope_bytes(path).is_empty():return "blocked"
	var route:=path.path_join("route")
	if not Water._safe_chain(route):return "blocked"
	var d:=DirAccess.open(route)
	if d==null or d.is_link("ledger") or not d.dir_exists("ledger"):return "blocked"
	for name:String in ["genesis","000000.tip","000001.event","000001.tip"]:
		if d.is_link(name) or not d.file_exists(name):return "blocked"
	return "present"

func _append_optional_profiles()->void:
	_water_row=null
	match _water_slot():
		"absent":
			_water_row=_choice("Новая кампания · Водная переправа",_confirm_water)
		"present":
			_water_row=_choice("Продолжить · Водная переправа",_open_water.bind(false))
		"blocked":
			_line("Сохранение Водной переправы недоступно. Оно оставлено без изменений.",18,QTheme.AMBER)
	if is_instance_valid(_water_row):_water_row.set_meta("profile_id",WATER_ROW)

func _confirm_water()->void:
	_water_confirm=true
	_show_profiles(true)

func _draw_new_profile_confirmation()->void:
	if not _water_confirm:
		super._draw_new_profile_confirmation()
		return
	_line("Водная переправа",32,QTheme.INK)
	_line("Отдельная кампания с нуля. Обычный профиль и прежняя экспедиция останутся на месте.",18,QTheme.SOFT)
	_choice("Назад",_cancel_new)
	var accept:=_choice("Начать Водную переправу",_open_water.bind(true),true)
	accept.set_meta("profile_id","water_confirm")

func _cancel_new()->void:
	if not _water_confirm:
		super._cancel_new()
		return
	_water_confirm=false
	_show_profiles()
	if is_instance_valid(_water_row):_water_row.grab_focus()

func _open_water(create:bool)->void:
	_water_confirm=false
	if _water_slot()!=("absent" if create else "present"):
		_show_profiles(false,"Слот переправы недоступен. Другой профиль не открыт.")
		return
	data_dir_override=Water.profile_slot()
	server_ward_study=false
	visual_effects.load_user_preferences()
	_mount_selected("water_create" if create else "water_continue")

func _open_profile(dir:String)->Dictionary:
	if not _mount_mode in ["water_create","water_continue"]:return super._open_profile(dir)
	if dir!=Water.profile_slot():return {"ok":false,"error":"water_scope_path"}
	var candidate:=Water.new()
	var result:=candidate.create_water(dir,Items.copy_v1()) if _mount_mode=="water_create" else candidate.open_water(dir,Items.copy_v1())
	if result.ok:session=candidate
	return result

func _make_desk()->Control:
	var view:=super._make_desk()
	if session is Water:view.set_script(CrossingDesk)
	_prepare_crossing_desk(view)
	if session is Water:
		view.campaign_crossing_available=true
		view.crossing_requested.connect(_open_crossing)
	return view

func _prepare_crossing_desk(_view:Control)->void:
	pass

func _on_visual_effects_changed(reduced:bool)->void:
	super._on_visual_effects_changed(reduced)
	if is_instance_valid(_crossing):_crossing.set_reduced_effects(reduced)

func _open_crossing(ticket:Dictionary,seat:int)->void:
	if not session is Water or is_instance_valid(_crossing) or is_instance_valid(active_duel) or is_instance_valid(_practice) \
			or _retired_duel_id!=0 or not _ticket.is_empty() or not is_instance_valid(desk) \
			or not desk.is_visible_in_tree() or desk._stage!="crossing" or ticket.is_empty() \
			or not session._typed_equal(ticket,session.crossing_ticket()):
		return
	var room:=CrossingRoom.new()
	if not room.prepare_crossing(ticket.origin,seat):
		room.free()
		return
	room.set_reduced_effects(visual_effects.reduced)
	_crossing=room
	_crossing_ticket=ticket.duplicate(true)
	_crossing_reply={}
	room.close_requested.connect(_leave_crossing.bind(room))
	room.reached_crossing.connect(_settle_crossing.bind(room))
	desk.hide()
	add_child(room)

func _leave_crossing(source:Control)->void:
	_return_crossing(source,"",CROSSING_ROW)

func _settle_crossing(source:Control)->void:
	if not is_instance_valid(source) or source!=_crossing or not session is Water or source.paint_state().get("result")!="crossed":
		return
	var ticket:=_crossing_ticket.duplicate(true)
	if ticket.is_empty() or not session._typed_equal(ticket,session.crossing_ticket()):
		var refreshed:=session.view()
		if refreshed.get("ok",false):
			_return_crossing(source,"",_current_route_focus(refreshed))
		else:
			_return_crossing(source,"Переправа не подтверждена. Проверьте состояние маршрута.",CROSSING_ROW)
		return
	# Close input before dispatch. The source supplies only its accepted tape;
	# the coordinator replays it and alone decides whether the route advanced.
	source.set_process_input(false)
	source.set_physics_process(false)
	var frames:Array=source.accepted_frames()
	var result:=session.dispatch({"kind":"water_complete","ticket":ticket,"frames":frames})
	_crossing_reply=result.duplicate(true)
	if _released_crossing(result,ticket,frames):
		_return_crossing(source,"Переправа пройдена. Путь к Разлому открыт.","room_breach")
	elif result.get("ok",false):
		# An exact retry is acknowledged even if another instance has already
		# advanced the route. Show the authoritative current view without news.
		_return_crossing(source,"",_current_route_focus(result))
	else:
		_return_crossing(source,"Переправа не подтверждена. Проверьте состояние маршрута.",CROSSING_ROW)

func _current_route_focus(result:Dictionary)->String:
	var active:Variant=result.get("ticket")
	return "fight" if result.get("phase")=="battle" and active is Dictionary and not active.is_empty() else ""

func _released_crossing(result:Dictionary,ticket:Dictionary,frames:Array)->bool:
	if typeof(result.get("ok"))!=TYPE_BOOL or not result.ok or result.get("phase")!="choose" \
			or result.get("node")!="spillway" or ticket.get("node")!="spillway" \
			or not ticket.get("run_id") is String or ticket.run_id.is_empty() or result.get("run_id")!=ticket.run_id \
			or result.get("ticket")!={} or result.get("crossing_ticket")!={} \
			or not ticket.get("challenge") is String or ticket.challenge.is_empty() or frames.is_empty():
		return false
	var choices:Variant=result.get("choices")
	if not choices is Array or choices.size()!=1 or not choices[0] is Dictionary or choices[0].get("id")!="breach":
		return false
	var receipt:={"challenge":ticket.challenge,"ticks":frames.size(),"tape_sha":Coordinator.A.digest(frames),"next":"breach"}
	return session._typed_equal(result.get("crossing_receipt"),receipt)

func _return_crossing(source:Control,notice:String,preferred:String)->void:
	if not is_instance_valid(source) or source!=_crossing:return
	_crossing=null
	_crossing_ticket.clear()
	source.quiesce()
	source.set_process_input(false)
	source.set_process_unhandled_input(false)
	source.set_physics_process(false)
	source.hide()
	source.queue_free()
	if is_instance_valid(desk):
		desk.show()
		desk.show_crossing_return(notice,preferred)
