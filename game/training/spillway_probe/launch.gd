extends SceneTree
const Room=preload("./room.gd")
const S=preload("./spillway.gd")
const Replay=preload("./replay.gd")
const C=preload("res://core/combat/fixture_combat.gd")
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
func record_trace(a:Control)->Dictionary:
	var view:Dictionary=a.paint_state()
	if view.result=="running":view.result="incomplete"
	return {"view":view,"events":a.last_events.duplicate(true)}
func replay_tests(keyboard_frames:Array,pad_frames:Array,keyboard_trace:Array,pad_trace:Array)->void:
	var ka:=Replay.replay("counter",keyboard_frames)
	var pb:=Replay.replay("trapper",pad_frames)
	ck(ka.ok and ka.result=="crossed" and ka.tick==39 and ka.trace==keyboard_trace,"keyboard viewport trace replays exactly")
	ck(pb.ok and pb.result=="crossed" and pb.tick==56 and pb.trace==pad_trace,"pad viewport trace replays exactly")
	ck(Replay.replay("counter",keyboard_frames.slice(0,38)).result=="incomplete","prefix is not a crossing")
	var extra:=keyboard_frames.duplicate(true)
	var last:Dictionary=extra.back().duplicate()
	last.tick=40
	extra.append(last)
	ck(Replay.replay("counter",extra)=={"ok":false,"error":"post_terminal","tick":40,"trace":[]},"no output after suffix following terminal")
	var foreign:=pad_frames.duplicate(true)
	foreign[0].action_bits=C.PLACE
	ck(Replay.replay("trapper",foreign).error=="only_transit_controls","foreign battle opcode")
	foreign=pad_frames.duplicate(true)
	foreign[0]["schema"]=2
	ck(Replay.replay("trapper",foreign).error=="frame_shape","foreign shape")
	var typed:=pad_frames.duplicate(true)
	typed[0].tick=1.0
	ck(Replay.replay("trapper",typed).error=="frame_field","float tick not canonical")
	typed=pad_frames.duplicate(true)
	typed[0].aim_x=0
	typed[0].aim_y=0
	ck(Replay.replay("trapper",typed).error=="physical_aim","physical frame has aim")
	ck(Replay.replay("foreign",keyboard_frames).error=="origin","unknown role")
	var bad_root:=Replay.replay("trapper",{})
	ck(not bad_root.ok and bad_root.trace.is_empty(),"foreign frame container")
	var death:Array=[]
	for t:int in range(1,62):
		death.append({"tick":t,"actor_id":C.PLAYER,"move_x":int(t<=25),"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0})
	var outcome:=Replay.replay("trapper",death)
	ck(outcome.ok and outcome.result=="death" and outcome.tick==61 and outcome.view.hp==0,"recorded defeat is not a crossing")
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
	var ktrace:Array=[]
	for t:int in range(1,40):
		if t==24:key(KEY_SPACE,true)
		if t==25:key(KEY_SPACE,false)
		ck(a.step(),"keyboard advances frame")
		ktrace.append(record_trace(a))
		for e:Dictionary in a.last_events:
			if e.kind=="water_evaded":wh+=1
		var p:Dictionary=a.paint_state()
		ck(p.tick==t and p.water==S.water(t),"display uses exact hazard projection")
		if t in [24,25,28,29]:
			var r:Rect2=a._water_rect(p)
			var parts:=Room._phase_rim(r,p.water.phase)
			var inside:=true
			var pixels:=0.0
			for cell:Rect2 in parts:
				inside=inside and r.encloses(cell)
				pixels+=cell.get_area()
			var want:int={24:864,25:2208,28:2208,29:0}[t]
			ck(r==Rect2(263,245,274,100) and inside and pixels==float(want),"exact inset warning/damage drawing at t=%d"%t)
		if t==24:ck(p.water.phase=="warning","warning is visible before contact")
		if t==25 or t==28:ck(p.water.phase=="active","active edge")
		if t==29:ck(p.water.phase=="calm","calm edge")
	key(KEY_D,false)
	ck(wh==1 and a.paint_state().result=="crossed" and a.paint_state().hp==12 and not a.step(),"keyboard timed dash reached exit, terminal frozen")
	var kframes: Array=a.accepted_frames()
	var detached:Array=a.accepted_frames()
	detached[0].tick=9
	ck(a.accepted_frames()[0].tick==1,"showing tape does not expose a writable alias")
	a.free()
	var b:=room("trapper")
	await process_frame
	pad(JOY_BUTTON_A,true,6);pad(JOY_BUTTON_A,false,6)
	ck(not b.step(),"wrong pad cannot start")
	pad(JOY_BUTTON_A,true);pad(JOY_BUTTON_A,false)
	pad(JOY_BUTTON_DPAD_DOWN,true)
	var ptrace:Array=[]
	for t:int in range(1,57):
		if t==6:
			pad(JOY_BUTTON_DPAD_DOWN,false)
			pad(JOY_BUTTON_DPAD_RIGHT,true)
		if t==53:
			pad(JOY_BUTTON_DPAD_RIGHT,false)
			pad(JOY_BUTTON_DPAD_UP,true)
		ck(b.step(),"pad advances frame")
		ptrace.append(record_trace(b))
		if t==25:ck(b.paint_state().y==120 and b.paint_state().hp==12,"shore is physically out of the strip")
	ck(b.paint_state().result=="crossed" and b.paint_state().tick==56 and b.paint_state().hp==12,"pad route reaches same exit without dash")
	replay_tests(kframes,b.accepted_frames(),ktrace,ptrace)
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
