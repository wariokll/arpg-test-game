extends "res://ui/expedition_host/host.gd"
## New private Host entry point only; never referenced by the ordinary launcher.
const Camp:=preload("camp_return.gd")
const PrivateDesk:=preload("camp_desk.gd")
const MicroRoom:=preload("micro_room.tscn")
const Journal:=preload("room_journal.gd")
var _private_id:=""
var _private_dir:=""
var _room_enabled:=false
var _room_pad:=0
var _room:Control
var _journal_dir:=""
var _journal_pin:Variant=null

static func _fresh_directory(directory:String)->bool:
	var user:=ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	if directory==user or directory.begins_with(user+"/"): return false
	var d:=Coordinator.Store._root(directory)
	if d==null or not d.get_files().is_empty() or not d.get_directories().is_empty(): return false
	# Refuse aliases into the default app data or another checkout, not just a linked leaf.
	var path:=directory
	while path.get_base_dir()!=path:
		var parent:=DirAccess.open(path.get_base_dir())
		if parent==null or parent.is_link(path.get_file()): return false
		path=path.get_base_dir()
	return true

func configure_private_review(directory:String,profile_id:String)->bool:
	if is_inside_tree() or not _private_id.is_empty() or not Camp.private_id(profile_id) \
			or not _fresh_directory(directory): return false
	_private_id=profile_id
	_private_dir=directory
	data_dir_override=directory
	return true

func enable_private_retension_room(device:=0)->bool:
	# A different local opt-in from the accepted read-only first-return panel.
	if is_inside_tree() or _private_id.is_empty() or _room_enabled or device<0 or device>15:
		return false
	_room_enabled=true
	_room_pad=device
	return true

func enable_private_retension_journal(directory:String,version:Variant,device:=0)->bool:
	if is_inside_tree() or not Journal.R.Typed._typed_equal(version,Journal.VERSION) \
			or directory.get_file()!=Journal.ROOT_NAME or directory==_private_dir \
			or directory.get_base_dir()!=_private_dir.get_base_dir() or not _fresh_directory(directory):
		return false
	if not enable_private_retension_room(device):return false
	_journal_dir=directory
	return true

func _open_retension_room(displayed:Dictionary)->void:
	if not _room_enabled or session._root!=_private_dir or not is_instance_valid(desk) or not desk.is_visible_in_tree() \
			or not desk._review_open or desk._selected!="trapper" or desk._stage!="hub" \
			or is_instance_valid(_room) or is_instance_valid(active_duel) or is_instance_valid(_practice) \
			or not _ticket.is_empty() or _retired_duel_id!=0:
		return
	var candidate:=MicroRoom.instantiate()
	var prepared:bool=candidate.prepare_private(session,displayed,_room_pad,visual_effects.reduced) if _journal_dir.is_empty() \
		else candidate.prepare_persisted(session,displayed,_room_pad,visual_effects.reduced,_journal_dir,Journal.VERSION,_journal_pin)
	if not prepared:
		candidate.free()
		desk.refresh("retension_review")
		return
	_room=candidate
	candidate.closed.connect(_close_retension_room.bind(candidate),CONNECT_ONE_SHOT)
	desk.set_practice_room_active(true)
	add_child(candidate)

func _close_retension_room(candidate:Control)->void:
	if not is_instance_valid(candidate) or candidate!=_room:return
	if not _journal_dir.is_empty():_journal_pin=candidate.journal_pin()
	_room=null
	candidate.hide()
	candidate.queue_free()
	if is_instance_valid(desk):
		desk.set_practice_room_active(false)

func _open_duel(ticket:Dictionary)->void:
	if not is_instance_valid(_room):super._open_duel(ticket)

func _ready()->void:
	# Do not call ordinary Host._ready: no default path, preferences or ordinary profile.
	if _private_id.is_empty() or data_dir_override!=_private_dir or not _fresh_directory(data_dir_override):
		_show_problem("Нужен новый отдельный профиль частной проверки.")
		return
	var started:=session.open_session(data_dir_override,Items.copy_v1(),_private_id,[])
	if not started.ok:
		_show_problem("Частный профиль не открыт: "+str(started.error))
		return
	desk=Desk.instantiate()
	desk.set_script(PrivateDesk)
	desk.inspect_return=func()->Dictionary: return Camp.inspect(session)
	desk.playable_room_available=_room_enabled
	if _room_enabled:desk.retension_room_requested.connect(_open_retension_room)
	desk.visual_effects=visual_effects
	desk.practice_lessons_available=false
	add_child(desk)
	desk.bind_session(session)
	desk.combat_requested.connect(_open_duel)
	visual_effects.changed.connect(_on_visual_effects_changed)
