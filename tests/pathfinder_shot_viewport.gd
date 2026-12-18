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

func art_inside(ops:Array,area:Rect2)->bool:
	for op:Array in ops:
		var r:Rect2=op[0]
		if not r.has_area() or not area.grow(0.001).encloses(r):return false
	return true

func projectile_within_tip(ops:Array,at:Vector2,dir:Vector2)->bool:
	for op:Array in ops:
		var r:Rect2=op[0]
		for pt:Vector2 in [r.position,Vector2(r.end.x,r.position.y),Vector2(r.position.x,r.end.y),r.end]:
			if (pt-at).dot(dir)>1.415:return false
	return true

func keyboard_route(room:Control)->bool:
	joy_pair(JOY_BUTTON_A,2)
	if not ck(not room.advance_tick(),"foreign pad cannot start keyboard room"):return false
	key(KEY_ENTER,true)
	key(KEY_ENTER,true,true)
	if not ck(not room.advance_tick(),"held/echo confirm starts no tick"):return false
	key(KEY_ENTER,false)
	if not roll(room,20):return false
	var still:Dictionary=room.pixel_marks(room.visible_marks())
	if not ck(still.pose=="brace" and still.gait==0 and not still.hero.is_empty() and still.arrow.is_empty(),
		"ready bow stance is readable without indicating an unconfirmed projectile"):return false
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
	var birth_art:Dictionary=room.pixel_marks(birth)
	var static_art:Dictionary=room.pixel_marks(birth,false)
	if not ck(birth_art.pose=="release" and birth_art.facing==Vector2i.RIGHT and birth_art.gait!=0
			and static_art.gait==0 and static_art.hero!=birth_art.hero and static_art.pose==birth_art.pose
			and static_art.arrow==birth_art.arrow and not birth_art.arrow.is_empty()
			and projectile_within_tip(birth_art.arrow,birth.shot,birth.shot_dir),
		"launch chooses the release cel; static art drops only decorative foot motion"):return false
	await process_frame
	key(KEY_E,false)
	key(KEY_RIGHT,false)
	key(KEY_UP,true)
	if not roll(room,1):return false
	var flying:Dictionary=room.visible_marks()
	if not ck(flying.aim_world==Vector2i.UP and flying.aim_to.y<flying.hero.y
		and flying.shot_world==Vector2i(48,0) and flying.shot.x>flying.hero.x and flying.shot_dir==Vector2.RIGHT,
		"drawn aim follows the new direction, while the actual drawn projectile stays on its launch line"):return false
	var held_release:Dictionary=room.pixel_marks(flying)
	if not ck(held_release.pose=="release" and held_release.facing==Vector2i.RIGHT
			and projectile_within_tip(held_release.arrow,flying.shot,Vector2.RIGHT),
		"visual follow-through holds the actual release direction while player aim already moved"):return false
	await process_frame
	if not roll(room,1):return false
	var recover:Dictionary=room.pixel_marks(room.visible_marks())
	if not ck(recover.pose=="recover" and recover.facing==Vector2i.UP and recover.hero!=held_release.hero,
		"bow lowers during the accepted weapon recovery; no extra windup was added"):return false
	if not roll(room,3):return false
	key(KEY_A,false)
	key(KEY_UP,false)
	return ck(hits(room,"pathfinder_shot")==[26] and room.lab_state().body.hp==12
		and not room.visible_marks().has("shot") and room.pixel_marks(room.visible_marks()).arrow.is_empty(),
		"keyboard shot really hits at t26 and the pixel arrow disappears") and replay_ok(room,"keyboard moving shot")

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
	var art_before_blur:Dictionary=room.pixel_marks(room.visible_marks())
	room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	if not ck(not room.advance_tick() and room.accepted_frames().size()==26
			and room.pixel_marks(room.visible_marks())==art_before_blur,"blur freezes the actor, artwork and replay clock"):return false
	joy(JOY_BUTTON_Y,false,3)
	axis(JOY_AXIS_LEFT_X,0.0,3)
	room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	joy(JOY_BUTTON_Y,true) # Physical button still held: not a fresh edge.
	axis(JOY_AXIS_LEFT_X,-1.0) # Held stick must go through its own neutral.
	if not roll(room,11):return false
	var last:Dictionary=room.accepted_frames().back()
	var launches:Array=room.accepted_events().filter(func(e:Dictionary)->bool: return e.kind=="launch" and e.skill_id=="pathfinder_shot")
	var late_art:Dictionary=room.pixel_marks(room.visible_marks())
	if not ck(not last.shoot and last.move_x==0 and room.lab_state().body.x==-144 and launches.size()==1
			and late_art.pose=="brace" and late_art.arrow.is_empty(),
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
	var fresh_art:Dictionary=room.pixel_marks(room.visible_marks())
	return ck(room.accepted_frames().is_empty() and room.accepted_events().is_empty() and room.lab_state()==Lab.start()
		and fresh_art.pose=="carry" and fresh_art.gait==0 and fresh_art.arrow.is_empty()
		and not room.advance_tick(),"own reset clears all effect cels and returns to the exact fresh t0 domain")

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

func new_room()->Control:
	var room:Control=RoomScene.instantiate()
	if not room.configure(SEAT,true):
		room.free()
		return null
	root.add_child(room)
	return room

func axis_pair(x:JoyAxis,y:JoyAxis, vx:float,vy:float,device:=SEAT)->void:
	axis(x,vx,device)
	axis(y,vy,device)

func last_motion(room:Control)->Vector2i:
	var last:Dictionary=room.accepted_frames().back()
	return Vector2i(last.move_x,last.move_y)

func last_aim(room:Control)->Vector2i:
	var last:Dictionary=room.accepted_frames().back()
	return Vector2i(last.aim_x,last.aim_y)

func radial_pairs(room:Control)->bool:
	key_pair(KEY_ENTER)
	axis_pair(JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,0.8,0.6)
	axis_pair(JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y,0.8,0.6)
	if not roll(room,1):return false
	var ok:=ck(last_motion(room)==Vector2i(1,1) and last_aim(room)==Vector2i(1,1),"dual diagonal stick inputs reached the viewport")
	room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok=ck(not room.advance_tick(),"both focus losses freeze tick") and ok
	room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	ok=ck(not room.advance_tick(),"window focus cannot restore an app still blurred") and ok
	# Keep Y actively deflected while only X reports zero.
	axis(JOY_AXIS_LEFT_X,0.0)
	axis(JOY_AXIS_RIGHT_X,0.0)
	room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	axis(JOY_AXIS_LEFT_X,0.8)
	axis(JOY_AXIS_RIGHT_X,0.8)
	if not roll(room,1):return false
	ok=ck(last_motion(room)==Vector2i.ZERO and last_aim(room)==Vector2i.RIGHT,
		"one zero axis does not release either still-deflected radial pair") and ok
	axis_pair(JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,0.0,0.0,3)
	axis_pair(JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y,0.0,0.0,3)
	axis(JOY_AXIS_LEFT_X,0.8)
	axis(JOY_AXIS_RIGHT_X,0.8)
	if not roll(room,1):return false
	ok=ck(last_motion(room)==Vector2i.ZERO and last_aim(room)==Vector2i.RIGHT,
		"foreign neutral and repeated own samples cannot unlock") and ok
	# (.2,.2) lies inside radial .3 but not the old per-axis .05 lock.
	axis_pair(JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,0.2,0.2)
	axis(JOY_AXIS_LEFT_X,0.45)
	if not roll(room,1):return false
	ok=ck(last_motion(room)==Vector2i(1,1),"move resumes with both coordinates, including the unsent Y=.2") and ok
	axis(JOY_AXIS_LEFT_X,0.2)
	if not roll(room,1):return false
	ok=ck(last_motion(room)==Vector2i.ZERO and last_aim(room)==Vector2i.RIGHT,
		"neutral move does not unlock the separate aim pair") and ok
	axis_pair(JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y,0.2,0.2)
	axis(JOY_AXIS_RIGHT_X,0.45)
	if not roll(room,1):return false
	ok=ck(last_motion(room)==Vector2i.ZERO and last_aim(room)==Vector2i(1,1),"aim resumes with the whole rebased radial pair") and ok
	axis(JOY_AXIS_LEFT_X,0.45)
	room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok=ck(not room.advance_tick(),"APP blur alone freezes an input-bearing scene") and ok
	# A full neutral observed while unfocused is remembered; a later single
	# focused coordinate rebases the entire pair rather than replaying a stale axis.
	axis(JOY_AXIS_LEFT_X,0.2)
	axis(JOY_AXIS_RIGHT_X,0.2)
	ok=ck(not room.advance_tick(),"neutral samples while blurred do not advance") and ok
	room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	axis(JOY_AXIS_LEFT_Y,-0.45)
	axis(JOY_AXIS_RIGHT_Y,-0.45)
	if not roll(room,1):return false
	ok=ck(last_motion(room)==Vector2i(1,-1) and last_aim(room)==Vector2i(1,-1),"second blur and full neutral while away rebases both sticks cleanly") and ok
	return replay_ok(room,"paired radial focus samples") and ok

func dash_weapon_route(room:Control,block_tick:int)->bool:
	key_pair(KEY_ENTER)
	key_pair(KEY_SPACE)
	if not roll(room,1):return false
	var body:Dictionary=room.lab_state().body
	var pose:Dictionary=room.pixel_marks(room.visible_marks())
	if not ck(body.tick==1 and body.light_ready<=2 and body.dash_until==4 and pose.pose=="carry"
			and pose.arrow.is_empty() and room.weapon_caption()=="Рывок  ·  оружие недоступно",
		"actual Dash locks the next weapon frame without a false brace"):return false
	if block_tick==3 and not roll(room,1):return false
	key_pair(KEY_E)
	if not roll(room,1):return false
	var event:Dictionary=room.accepted_events().back()
	pose=room.pixel_marks(room.visible_marks())
	if not ck(event.kind=="blocked" and event.effect_id=="weapon_busy" and event.skill_id=="pathfinder_shot"
			and event.tick==block_tick and pose.pose=="carry" and pose.arrow.is_empty()
			and room.weapon_caption()==("Рывок  ·  оружие недоступно" if block_tick==2 else "Выстрел: нужен новый нажим"),
		"blocked real E must not paint a release or a false immediate retry"):return false
	if not roll(room,1):return false
	body=room.lab_state().body
	pose=room.pixel_marks(room.visible_marks())
	if not ck(body.tick==block_tick+1 and body.tick+1>=body.dash_until and not room.lab_state().shoot_held
			and pose.pose=="brace" and pose.arrow.is_empty() and room.weapon_caption()=="Оружие готово",
		"neutral frame and the exclusive Dash boundary restore readiness"):return false
	key_pair(KEY_E)
	if not roll(room,1):return false
	event=room.accepted_events().back()
	pose=room.pixel_marks(room.visible_marks())
	return ck(event.kind=="launch" and event.skill_id=="pathfinder_shot" and event.tick==block_tick+2
		and pose.pose=="release" and not pose.arrow.is_empty() and room.weapon_caption()=="Стрела в полёте",
		"first fresh post-Dash E truly launches without changing Lab timing") and replay_ok(room,"Dash weapon readiness")

func final_weapon_route(room:Control)->bool:
	key_pair(KEY_ENTER)
	var held:Key=KEY_NONE
	# Legal survival input, not a manufactured late snapshot. During each
	# committed warning, walk across its narrow horizontal extent.
	for t:int in range(1,C.MAX_TICK):
		var body:Dictionary=room.lab_state().body
		var desired:Key=KEY_NONE
		if t>=C.MAX_TICK-20:
			desired=KEY_D # The actual close-range Light comparison at the end.
		elif body.phase=="warning":
			var target_x:=144 if body.strike_x==0 else 0
			if body.x<target_x:desired=KEY_D
			elif body.x>target_x:desired=KEY_A
		if held!=desired:
			if held!=KEY_NONE:key(held,false)
			if desired!=KEY_NONE:key(desired,true)
			held=desired
		if not room.advance_tick():return ck(false,"accepted terminal-prefix input t=%d"%t)
		if t==C.MAX_TICK-2:
			var allowed:Dictionary=room.accepted_frames().back().duplicate()
			allowed.tick+=1
			allowed.shoot=true
			var release:=Lab.step(room.lab_state(),allowed)
			if not ck(room.weapon_caption()=="Оружие готово" and room.pixel_marks(room.visible_marks()).pose=="brace"
					and release.ok and release.events.any(func(e:Dictionary)->bool: return e.kind=="launch" and e.tick==C.MAX_TICK-1),
				"last legal bow frame remains available; tested on a detached fork"):return false
	if held!=KEY_NONE:key(held,false)
	var before:Dictionary=room.lab_state()
	if not ck(before.body.tick==C.MAX_TICK-1 and before.body.hp==12 and before.body.outcome=="running"
			and Vector2i(before.body.x,before.body.enemy_x)==Vector2i(480,648)
			and room.pixel_marks(room.visible_marks()).pose=="carry"
			and room.weapon_caption()=="Последний такт  ·  новый выстрел недоступен",
		"living penultimate viewport frame no longer promises a fresh arrow"):return false
	var light_frame:Dictionary=room.accepted_frames().back().duplicate()
	light_frame.tick=C.MAX_TICK
	light_frame.move_x=0
	light_frame.action_bits=C.LIGHT
	var light:=Lab.step(before,light_frame)
	if not ck(light.ok and light.state.body.outcome=="draw" and light.state.body.hp==12
			and light.state.body.enemy_hp==before.body.enemy_hp-1
			and light.events.any(func(e:Dictionary)->bool: return e.kind=="damage" and e.skill_id=="light" and e.tick==C.MAX_TICK),
		"ordinary Light still lands before the terminal on the exact same accepted state"):return false
	key_pair(KEY_E)
	if not roll(room,1):return false
	return ck(room.accepted_frames().back().shoot and room.lab_state().body.tick==C.MAX_TICK
		and room.lab_state().body.outcome=="draw" and room.lab_state().body.hp==12
		and room.lab_state().body.enemy_hp==before.body.enemy_hp and room.pixel_marks(room.visible_marks()).arrow.is_empty()
		and not room.accepted_events().any(func(e:Dictionary)->bool: return e.kind=="launch" and e.skill_id=="pathfinder_shot"),
		"real E on the Core terminal frame cannot launch or display a projectile") and replay_ok(room,"actual final-tick survival tape")

func boundary_route(room:Control)->bool:
	key_pair(KEY_ENTER)
	var at_center:Dictionary=room.visible_marks()
	var ok:=ck(at_center.has("boundary_lines") and at_center.get("boundary_lines",[]).is_empty(),
		"center viewport frame is not misdrawn as a physical board edge")
	key(KEY_D,true)
	if not roll(room,85):return false
	key(KEY_D,false)
	key(KEY_S,true)
	if not roll(room,36):return false
	key(KEY_S,false)
	key(KEY_W,true)
	if not roll(room,8):return false
	key(KEY_RIGHT,true)
	key(KEY_DOWN,true)
	key_pair(KEY_E)
	if not roll(room,1):return false
	var m:Dictionary=room.visible_marks()
	var s:Dictionary=room.lab_state()
	var edge:float=m.hero.x+(C.LIMIT-int(s.body.x))*0.28
	var lines:Array=m.get("boundary_lines",[])
	ok=ck(s.body.tick==130 and Vector2i(s.body.x,s.body.y)==Vector2i(2040,648)
		and m.shot_world==Vector2i(2040,648) and is_equal_approx(edge-m.hero.x,2.24),
		"legal viewport tape reaches the independent t130 near-wall launch") and ok
	ok=ck(lines.size()==1 and is_equal_approx(lines[0][0].x,edge) and is_equal_approx(lines[0][1].x,edge),
		"actual right boundary is drawn at the projection of C.LIMIT, not the viewport frame") and ok
	ok=ck(is_equal_approx(m.aim_to.x,edge) and is_equal_approx(m.aim_to.y-m.hero.y,edge-m.hero.x),
		"diagonal aim stops at the actual wall, with no phantom off-arena direction marker") and ok
	var art:Dictionary=room.pixel_marks(m)
	var unclipped:Dictionary=m.duplicate(true)
	var area:Rect2=m.arena_clip
	unclipped.arena_clip=area.grow(64)
	ok=ck(not art.hero.is_empty() and not art.arrow.is_empty() and art_inside(art.hero,area)
		and art_inside(art.arrow,area) and projectile_within_tip(art.arrow,m.shot,m.shot_dir)
		and art.hero!=room.pixel_marks(unclipped).hero,"pixel cels really clip at the projected physical edge") and ok
	await process_frame
	if not roll(room,1):return false
	key(KEY_W,false)
	key(KEY_RIGHT,false)
	key(KEY_DOWN,false)
	ok=ck(hits(room,"pathfinder_shot")==[131] and not room.visible_marks().has("shot"),
		"boundary presentation preserves the accepted pre-edge shot contact") and ok
	return replay_ok(room,"edge display through real input") and ok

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
	room.free()
	var radial:=new_room()
	if not ck(radial!=null,"mount the separate radial regression viewport"):
		quit(1)
		return
	await process_frame
	var focus_ok:=radial_pairs(radial)
	radial.free()
	var boundary:=new_room()
	if not ck(boundary!=null,"mount the separate edge regression viewport"):
		quit(1)
		return
	await process_frame
	var edge_ok:=await boundary_route(boundary)
	boundary.free()
	var dash_ok:=true
	for block_tick:int in [2,3]:
		var dash:=new_room()
		if not ck(dash!=null,"mount the separate Dash weapon viewport"):
			quit(1)
			return
		await process_frame
		dash_ok=dash_weapon_route(dash,block_tick) and dash_ok
		dash.free()
	var final_room:=new_room()
	if not ck(final_room!=null,"mount the separate final weapon viewport"):
		quit(1)
		return
	await process_frame
	var final_ok:=final_weapon_route(final_room)
	final_room.free()
	ck(tree(user)==before and not before.has("unsafe"),"no file in fresh app-data created or changed by movement, reset or exit")
	good=good and focus_ok and edge_ok and dash_ok and final_ok
	if good and bad==0:
		print("PATHFINDER ROOM VIEWPORT checks=%d failures=0 keyboard_shot=26 pad_shot=26 pad_light=38 replay=true no_files=true"%checks)
	else:
		printerr("PATHFINDER ROOM VIEWPORT FAILED checks=%d failures=%d"%[checks,bad])
	quit(0 if good and bad==0 else 1)
