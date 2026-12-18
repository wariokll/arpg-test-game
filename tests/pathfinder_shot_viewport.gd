extends SceneTree
const RoomScene := preload("res://training/pathfinder_shot/room.tscn")
const Lab := preload("res://training/pathfinder_shot/shot_lab.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const SEAT := 6
var checks:=0
var bad:=0

func _initialize()->void:
	call_deferred("_test")

func ck(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		printerr("FAIL pathfinder viewport: ",what)
	return ok

func key(code:Key, down:bool, echo:=false)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=down
	e.echo=echo
	root.push_input(e,true)

func key_pair(code:Key)->void:
	key(code,true)
	key(code,false)

func joy(code:JoyButton,down:bool,device:=SEAT)->void:
	var e:=InputEventJoypadButton.new()
	e.device=device
	e.button_index=code
	e.pressed=down
	root.push_input(e,true)

func joy_pair(code:JoyButton,device:=SEAT)->void:
	joy(code,true,device)
	joy(code,false,device)

func axis(code:JoyAxis,n:float,device:=SEAT)->void:
	var e:=InputEventJoypadMotion.new()
	e.device=device
	e.axis=code
	e.axis_value=n
	root.push_input(e,true)

func roll(room:Control,count:int)->bool:
	for i:int in range(count):
		if not ck(room.advance_tick(),"one accepted manual tick at %d"%(room.accepted_frames().size()+1)):return false
	return true

func hits(room:Control,skill:String)->Array[int]:
	var out:Array[int]=[]
	for e:Dictionary in room.accepted_events():
		if e.kind=="damage" and e.target==C.ENEMY and e.skill_id==skill:
			out.append(e.tick)
			ck(e.amount==1,"same combat amount, no UI damage adjustment")
	return out

func replay_ok(room:Control,label:String)->bool:
	var tape:Array=room.accepted_frames()
	var proof:=Lab.replay(tape)
	if tape.is_empty():return ck(false,"empty replay: "+label)
	tape[0].tick=999
	return ck(proof.ok and proof.state==room.lab_state() and proof.events==room.accepted_events()
		and room.accepted_frames()[0].tick==1,"detached tape and independent exact replay: "+label)

# Fingerprint only the fresh isolated user directory, not any live profile.
func tree(path:String,depth:=0)->Dictionary:
	if depth>5:return {"unsafe":true}
	var dir:=DirAccess.open(path)
	if dir==null:return {}
	dir.include_hidden=true
	var out:Dictionary={}
	for name:String in dir.get_files():
		if dir.is_link(name):return {"unsafe":true}
		out[name]=FileAccess.get_sha256(path.path_join(name))
	for name:String in dir.get_directories():
		if dir.is_link(name):return {"unsafe":true}
		out[name+"/"]=tree(path.path_join(name),depth+1)
	return out

func keyboard_route(room:Control)->bool:
	joy_pair(JOY_BUTTON_A,2)
	if not ck(not room.advance_tick(),"foreign pad cannot start keyboard room"):return false
	key(KEY_ENTER,true)
	key(KEY_ENTER,true,true)
	if not ck(not room.advance_tick(),"held/echo confirm starts no tick"):return false
	key(KEY_ENTER,false)
	if not roll(room,20):return false
	key(KEY_A,true)
	key(KEY_RIGHT,true)
	key(KEY_E,true)
	if not roll(room,1):return false
	var birth:Dictionary=room.visible_marks()
	var command:Dictionary=room.accepted_frames().back()
	if not ck(command.shoot and command.move_x==-1 and command.aim_x==1 and not command.aim_y
		and birth.aim_world==Vector2i.RIGHT and birth.shot_world==Vector2i(-24,0)
		and birth.hero==birth.shot and birth.aim_to.x>birth.hero.x,
		"keyboard moves left while aiming and drawing right, then draws a real launch"):return false
	await process_frame
	key(KEY_E,false)
	key(KEY_RIGHT,false)
	key(KEY_UP,true)
	if not roll(room,1):return false
	var flying:Dictionary=room.visible_marks()
	if not ck(flying.aim_world==Vector2i.UP and flying.aim_to.y<flying.hero.y
		and flying.shot_world==Vector2i(48,0) and flying.shot.x>flying.hero.x and flying.shot_dir==Vector2.RIGHT,
		"drawn aim follows the new direction, while the actual drawn projectile stays on its launch line"):return false
	await process_frame
	if not roll(room,4):return false
	key(KEY_A,false)
	key(KEY_UP,false)
	return ck(hits(room,"pathfinder_shot")==[26] and room.lab_state().body.hp==12
		and not room.visible_marks().has("shot"),"keyboard shot really hits at t26 and the marker disappears") and replay_ok(room,"keyboard moving shot")

func pad_route(room:Control)->bool:
	key_pair(KEY_R)
	if not ck(not room.advance_tick() and room.accepted_frames().is_empty(),"keyboard reset clears the tape and waits for Start"):return false
	joy(JOY_BUTTON_A,true)
	joy(JOY_BUTTON_A,false,3)
	if not ck(not room.advance_tick(),"foreign release cannot start a seated pad"):return false
	joy(JOY_BUTTON_A,false)
	if not roll(room,20):return false
	axis(JOY_AXIS_LEFT_X,-1.0)
	axis(JOY_AXIS_RIGHT_X,1.0)
	joy_pair(JOY_BUTTON_Y,3)
	joy(JOY_BUTTON_Y,true)
	if not roll(room,6):return false
	if not ck(hits(room,"pathfinder_shot")==[26] and room.lab_state().body.x==-144 and room.lab_state().body.hp==12,
		"bound pad steers, aims and fires Y at the same actual enemy"):return false
	room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	if not ck(not room.advance_tick() and room.accepted_frames().size()==26,"blur freezes the actor and replay clock"):return false
	joy(JOY_BUTTON_Y,false,3)
	axis(JOY_AXIS_LEFT_X,0.0,3)
	room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	joy(JOY_BUTTON_Y,true) # Physical button still held: not a fresh edge.
	axis(JOY_AXIS_LEFT_X,-1.0) # Held stick must go through its own neutral.
	if not roll(room,11):return false
	var last:Dictionary=room.accepted_frames().back()
	var launches:Array=room.accepted_events().filter(func(e:Dictionary)->bool: return e.kind=="launch" and e.skill_id=="pathfinder_shot")
	if not ck(not last.shoot and last.move_x==0 and room.lab_state().body.x==-144 and launches.size()==1,
		"no phantom shot after recovery or stale axis after focus restoration"):return false
	joy(JOY_BUTTON_Y,false)
	axis(JOY_AXIS_LEFT_X,0.0)
	axis(JOY_AXIS_RIGHT_X,0.0)
	joy_pair(JOY_BUTTON_Y)
	if not roll(room,1):return false
	last=room.accepted_frames().back()
	if not ck(last.shoot and room.visible_marks().has("shot"),"genuine matching release and new press work after the blur"):return false
	if not replay_ok(room,"bound pad and focus hygiene"):return false
	joy(JOY_BUTTON_START,true)
	joy(JOY_BUTTON_START,false,3)
	if not ck(room.accepted_frames().size()==38,"foreign pad cannot reset"):return false
	joy(JOY_BUTTON_START,false)
	return ck(room.accepted_frames().is_empty() and room.accepted_events().is_empty() and room.lab_state()==Lab.start()
		and not room.advance_tick(),"own reset returns the exact fresh t0 domain with no in-flight state")

func normal_route(room:Control)->bool:
	joy_pair(JOY_BUTTON_A)
	if not roll(room,34):return false
	axis(JOY_AXIS_LEFT_X,-1.0)
	axis(JOY_AXIS_LEFT_Y,-1.0)
	if not roll(room,3):return false
	axis(JOY_AXIS_LEFT_X,0.0)
	axis(JOY_AXIS_LEFT_Y,0.0)
	axis(JOY_AXIS_RIGHT_X,1.0)
	if not ck(room.lab_state().body.phase=="warning" and Vector2i(room.lab_state().body.x,room.lab_state().body.y)==Vector2i(-51,-51),
		"same real close and off-axis stock warning from the autonomous probe"):return false
	joy_pair(JOY_BUTTON_A)
	if not roll(room,1):return false
	var last:Dictionary=room.accepted_frames().back()
	return ck(last.action_bits==C.LIGHT and not last.shoot and not room.visible_marks().has("shot")
		and hits(room,"light")==[38] and room.lab_state().body.hp==12,
		"ordinary A is still a real useful alternative from the same world rules") and replay_ok(room,"pad ordinary close hit")

func _test()->void:
	var user:=ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var fence:=OS.get_environment("ARPG_PATHFINDER_ROOM_ROOT").simplify_path()
	if OS.get_name()!="Linux" or not fence.is_absolute_path() or not fence.get_file().begins_with("arpg-pathfinder-room.") or not user.begins_with(fence.path_join("data")+"/"):
		quit(2)
		return
	var before:=tree(user)
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	var room:Control=RoomScene.instantiate()
	if not ck(room.configure(SEAT,true),"set a specific bound pad and controlled viewport clock before mounting"):
		quit(1)
		return
	root.add_child(room)
	await process_frame
	var good:=await keyboard_route(room)
	if good:good=pad_route(room)
	if good:good=normal_route(room)
	if good:
		var closes:=[0]
		room.close_requested.connect(func():closes[0]+=1)
		joy_pair(JOY_BUTTON_BACK,3)
		joy(JOY_BUTTON_BACK,true)
		var frames_before:Array=room.accepted_frames()
		joy(JOY_BUTTON_BACK,false)
		joy_pair(JOY_BUTTON_BACK)
		good=ck(closes[0]==1 and not room.advance_tick() and room.accepted_frames()==frames_before,
			"only matched exit closes once, with no extra accepted input")
	ck(tree(user)==before and not before.has("unsafe"),"no file in fresh app-data created or changed by movement, reset or exit")
	room.free()
	if good and bad==0:
		print("PATHFINDER ROOM VIEWPORT checks=%d failures=0 keyboard_shot=26 pad_shot=26 pad_light=38 replay=true no_files=true"%checks)
	else:
		printerr("PATHFINDER ROOM VIEWPORT FAILED checks=%d failures=%d"%[checks,bad])
	quit(0 if good and bad==0 else 1)
