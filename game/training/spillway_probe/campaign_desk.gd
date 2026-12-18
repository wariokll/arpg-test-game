extends "res://ui/hub/hub.gd"
## Only the two water actions own their physical release. Other Hub actions
## and both old profiles use the original input path.
const WATER_BUTTONS := ["room_spillway","crossing_enter"]
var _water_pairs := {}
var _water_window_blurred := false
var _water_app_blurred := false

func _notification(what:int)->void:
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT: _water_window_blurred=true
		NOTIFICATION_WM_WINDOW_FOCUS_IN: _water_window_blurred=false
		NOTIFICATION_APPLICATION_FOCUS_OUT: _water_app_blurred=true
		NOTIFICATION_APPLICATION_FOCUS_IN: _water_app_blurred=false
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		# Keep physical identities until their own releases, but destroy intent.
		for id in _water_pairs:_water_pairs[id]=[]
	super._notification(what)

func _input(e:InputEvent)->void:
	var id := ""
	var pad_id := ""
	if e is InputEventKey:
		var code:int=e.physical_keycode if e.physical_keycode!=0 else e.keycode
		if code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:id="key:%d:%d"%[e.device,code]
	elif e is InputEventJoypadButton and e.button_index==JOY_BUTTON_A:
		pad_id="%d:%d"%[e.device,e.button_index]
		id="pad:"+pad_id
	if id.is_empty() or not campaign_crossing_available:
		super._input(e)
		return
	var view:=get_viewport()
	var b:=view.gui_get_focus_owner() as Button
	var water:bool=is_visible_in_tree() and is_instance_valid(b) and is_ancestor_of(b) \
		and b.get_meta("hub_id","") in WATER_BUTTONS and not b.disabled
	if not water and not _water_pairs.has(id):
		super._input(e)
		return
	view.set_input_as_handled()
	if not pad_id.is_empty():_pad_latch.erase(pad_id)
	if e.is_echo():return
	if e.is_pressed():
		if not _water_pairs.has(id):
			_water_pairs[id]=[b.get_instance_id(),_epoch] if water and not _water_window_blurred and not _water_app_blurred else []
		return
	var owner:Array=_water_pairs.get(id,[])
	_water_pairs.erase(id)
	if not water or _water_window_blurred or _water_app_blurred or owner!=[b.get_instance_id(),_epoch]:
		return
	if e is InputEventJoypadButton:_camp_practice_pad=e.device
	b.pressed.emit()
	_camp_practice_pad=-1
