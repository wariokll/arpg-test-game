extends SceneTree
const Room=preload("./room.gd")
const S=preload("./spillway.gd")
var checks:=0
var bad:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		bad+=1
		printerr("FAIL ",what)
func key(c:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=c
	e.pressed=down
	root.push_input(e,true)
func pad(c:JoyButton,down:bool,id:=0)->void:
	var e:=InputEventJoypadButton.new()
	e.button_index=c
	e.device=id
	e.pressed=down
	root.push_input(e,true)
func room(origin:String,manual:=true)->Control:
	var a:=Room.new()
	root.add_child(a)
	a.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	a.setup(origin,0,manual)
	return a
func run()->void:
	root.size=Vector2i(800,600)
	root.content_scale_size=Vector2i.ZERO
	if not "--check" in OS.get_cmdline_user_args():
		var a:=room("trapper",false)
		a.close_requested.connect(func():quit())
		return
	var a:=room("counter")
	await process_frame
	ck(a.size==Vector2(800,600),"real viewport size")
	ck(not a.step() and a.paint_state().tick==0,"explicit start is required")
	key(KEY_ENTER,true)
	ck(not a.step(),"press held does not begin")
	key(KEY_ENTER,false)
	key(KEY_D,true)
	var wh:=0
	for t:int in range(1,40):
		if t==24:key(KEY_SPACE,true)
		if t==25:key(KEY_SPACE,false)
		ck(a.step(),"keyboard advances frame")
		for e:Dictionary in a.last_events:
			if e.kind=="water_evaded":wh+=1
		var p:Dictionary=a.paint_state()
		ck(p.tick==t and p.water==S.water(t),"display uses exact hazard projection")
		if t==24:ck(p.water.phase=="warning","warning is visible before contact")
		if t==25 or t==28:ck(p.water.phase=="active","active edge")
		if t==29:ck(p.water.phase=="calm","calm edge")
	key(KEY_D,false)
	ck(wh==1 and a.paint_state().result=="crossed" and a.paint_state().hp==12 and not a.step(),"keyboard timed dash reached exit, terminal frozen")
	a.free()
	var b:=room("trapper")
	await process_frame
	pad(JOY_BUTTON_A,true,6);pad(JOY_BUTTON_A,false,6)
	ck(not b.step(),"wrong pad cannot start")
	pad(JOY_BUTTON_A,true);pad(JOY_BUTTON_A,false)
	pad(JOY_BUTTON_DPAD_DOWN,true)
	for t:int in range(1,57):
		if t==6:
			pad(JOY_BUTTON_DPAD_DOWN,false)
			pad(JOY_BUTTON_DPAD_RIGHT,true)
		if t==53:
			pad(JOY_BUTTON_DPAD_RIGHT,false)
			pad(JOY_BUTTON_DPAD_UP,true)
		ck(b.step(),"pad advances frame")
		if t==25:ck(b.paint_state().y==120 and b.paint_state().hp==12,"shore is physically out of the strip")
	ck(b.paint_state().result=="crossed" and b.paint_state().tick==56 and b.paint_state().hp==12,"pad route reaches same exit without dash")
	b.free()
	var c:=room("counter")
	await process_frame
	key(KEY_ENTER,true);key(KEY_ENTER,false)
	key(KEY_D,true)
	ck(c.step() and c.paint_state().x==-552,"initial movement")
	c.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	ck(not c.step(),"freeze on focus loss")
	key(KEY_SPACE,true)
	c.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	key(KEY_SPACE,true)
	ck(c.step() and c.paint_state().x==-552,"lost focus does not replay held movement/dash")
	key(KEY_SPACE,false);key(KEY_D,false)
	var closes:=[0]
	c.close_requested.connect(func():closes[0]+=1)
	key(KEY_ESCAPE,true);key(KEY_ESCAPE,true);key(KEY_ESCAPE,false)
	ck(closes[0]==1 and not c.step(),"close signal exactly once")
	print("SPILLWAY_PLAYABLE checks=%d failures=%d keyboard=39 pad=56" % [checks,bad])
	quit(int(bad!=0))
