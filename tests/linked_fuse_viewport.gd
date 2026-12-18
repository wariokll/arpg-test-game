extends SceneTree
const Room:=preload("res://training/linked_fuse/room.tscn")
const Lab:=preload("res://training/linked_fuse/linked_fuse.gd")
const C:=Lab.C
const SEAT:=6
var checks:=0
var bad:=0

func _initialize()->void:
	call_deferred("_test")

func ck(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		printerr("FAIL LINKED FUSE VIEWPORT: "+what)
	return ok

func key(code:Key,down:bool,repeat:=false)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=down
	e.echo=repeat
	root.push_input(e,true)

func key_pair(code:Key)->void:
	key(code,true)
	key(code,false)

func joy(code:JoyButton,down:bool,id:=SEAT)->void:
	var e:=InputEventJoypadButton.new()
	e.device=id
	e.button_index=code
	e.pressed=down
	root.push_input(e,true)

func joy_pair(code:JoyButton,id:=SEAT)->void:
	joy(code,true,id)
	joy(code,false,id)

func axis(code:JoyAxis,n:float,id:=SEAT)->void:
	var e:=InputEventJoypadMotion.new()
	e.device=id
	e.axis=code
	e.axis_value=n
	root.push_input(e,true)

func aim(value:int,id:=SEAT)->void:
	axis(JOY_AXIS_RIGHT_Y,0.8*value,id)

func press_mine(pad:bool,down:bool)->void:
	if pad:joy(JOY_BUTTON_Y,down)
	else:key(KEY_E,down)

func angle(pad:bool,sign_y:int,down:bool)->void:
	if pad:aim(sign_y if down else 0)
	else:key(KEY_UP if sign_y<0 else KEY_DOWN,down)

func directional(pad:bool,sign_y:int,down:bool)->void:
	if pad:
		joy(JOY_BUTTON_DPAD_UP if sign_y<0 else JOY_BUTTON_DPAD_DOWN,down)
	else:key(KEY_W if sign_y<0 else KEY_S,down)

func left(pad:bool,down:bool)->void:
	if pad:joy(JOY_BUTTON_DPAD_LEFT,down)
	else:key(KEY_A,down)

func walk_ticks(room:Control,count:int)->bool:
	for i:int in range(count):
		if not ck(room.advance_tick(),"one accepted tick %d"%(room.accepted_frames().size()+1)):return false
	return true

func hits(events:Array)->Array[int]:
	var out:Array[int]=[]
	for e:Dictionary in events:
		if e.kind=="damage" and e.target==C.ENEMY and e.skill_id in ["mine",Lab.RULE]:
			ck(e.amount==6,"same real damage amount")
			out.append(e.tick)
	return out

func check_replay(room:Control)->bool:
	var tape:Array=room.accepted_frames()
	var proof:=Lab.replay(room.selected_offer(),tape)
	if tape.is_empty() or not proof.ok:return ck(false,"accepted tape replays")
	var all_events:Array=[]
	for cut:Dictionary in proof.trace:all_events.append_array(cut.events)
	var exact:bool=proof.state==room.accepted_state() and all_events==room.accepted_events()
	tape[0].tick=999
	return ck(exact and room.accepted_frames()[0].tick==1,"independent exact input+event/state replay, detached tape")

func drill(room:Control,pad:bool,linked:bool,lane:int,stop_at_hit:=false)->Array:
	if pad:
		if linked:joy_pair(JOY_BUTTON_X)
		if lane>0:joy_pair(JOY_BUTTON_Y)
	else:
		key_pair(KEY_2 if linked else KEY_1)
		key_pair(KEY_3 if lane<0 else KEY_4)
	if not ck(room.selected_offer().base_id==(Lab.UNIQUE if linked else Lab.NEUTRAL) \
			and room.selected_route()==lane and room.visible_marks().route==lane \
			and room._guide.text.contains("не управляет"),"two explicit selected cues; ready choices do not move a character"):return []
	joy_pair(JOY_BUTTON_A,2)
	if not ck(not room.advance_tick() and room.accepted_frames().is_empty(),"foreign device cannot start a chosen lesson"):return []
	if pad:
		joy(JOY_BUTTON_A,true)
		joy(JOY_BUTTON_A,false,2)
		if not ck(not room.advance_tick(),"foreign release cannot start the matched pad's press"):return []
		joy(JOY_BUTTON_A,false)
	else:
		key(KEY_ENTER,true)
		key(KEY_ENTER,true,true)
		if not ck(not room.advance_tick(),"held/echo Enter does not Start"):return []
		key(KEY_ENTER,false)
	if not ck(room.accepted_frames().is_empty(),"Start produces no unsolicited tick"):return []
	angle(pad,-1,true)
	press_mine(pad,true)
	if not walk_ticks(room,1):return []
	press_mine(pad,false)
	angle(pad,-1,false)
	if not ck(room.visible_marks().nodes==[Vector2i(0,-128)] and not room.visible_marks().armed \
			and room.visible_marks().hero==Vector2i.ZERO and room.visible_marks().enemy==Vector2i(936,0), \
			"accepted first node and real actors shown, no early ready wire"):return []
	if not walk_ticks(room,23):return []
	if linked and not ck(room._placement_line.text.contains("допустимая точка") and not room.visible_marks().armed, \
			"single candidate position is legal for next frame but does not publish an armed line"):return []
	angle(pad,1,true)
	press_mine(pad,true)
	if not walk_ticks(room,1):return []
	press_mine(pad,false)
	angle(pad,1,false)
	if linked:
		if not ck(room.visible_marks().nodes==[Vector2i(0,-128),Vector2i(0,128)] \
			and room.visible_marks().armed_at==33 and room._status.text.contains("Взвод до t33"), \
			"visible pair before arming, born only from two genuine presses"):return []
	else:
		if not ck(room.visible_marks().nodes==[Vector2i(0,-128)] and room.visible_marks().radius==80 \
			and room.visible_marks().armed,"same second press does not add a stock mine"):return []
	# Other seat/keyboard cannot inject movement into the active trace.
	joy(JOY_BUTTON_DPAD_RIGHT,true,2)
	if pad:key(KEY_D,true)
	left(pad,true)
	directional(pad,lane,true)
	if not walk_ticks(room,7):return []
	directional(pad,lane,false)
	joy(JOY_BUTTON_DPAD_RIGHT,false,2)
	if pad:key(KEY_D,false)
	if linked and not ck(not room.visible_marks().armed and room.accepted_state().tick==32,"line not yet armed at t32"):return []
	if not walk_ticks(room,1):return []
	await process_frame
	if linked and not ck(room.visible_marks().armed and room._status.text.contains("контакт со следующего"), \
			"solid armed model and exact HUD boundary at t33"):return []
	if not walk_ticks(room,9):return []
	if linked and not ck(room.visible_marks().armed and room.visible_marks().enemy==Vector2i(1,lane*119) \
			and hits(room.accepted_events()).is_empty(),"genuine target still before the armed segment at t42"):return []
	var end_tick:=43 if stop_at_hit else 45
	if not walk_ticks(room,end_tick-42):return []
	left(pad,false)
	var expected:Array=[43] if linked else ([39] if lane<0 else [])
	if not ck(hits(room.accepted_events())==expected and room.accepted_state().tick==end_tick \
			and room._status.text.contains("урон ловушкой: %d"%(expected.size()*6)), \
			"HUD shows only true recorded hit and its normal amount"):return []
	if linked and not ck(room.visible_marks().nodes.is_empty() and not room.visible_marks().armed,"trigger consumes both rendered endpoints"):return []
	if not check_replay(room):return []
	return room.accepted_frames()

func make_room(manual:bool)->Control:
	var r:Control=Room.instantiate()
	if not ck(r.configure(SEAT,manual),"explicit single pad configured before opening"):
		r.free()
		return null
	root.add_child(r)
	return r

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

func _test()->void:
	var user:=ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var fence:=OS.get_environment("ARPG_LINKED_FUSE_ROOM_ROOT").simplify_path()
	if OS.get_name()!="Linux" or not fence.is_absolute_path() or not fence.get_file().begins_with("arpg-linked-fuse-room.") \
			or not user.begins_with(fence.path_join("data")+"/"):
		quit(2)
		return
	var before:=tree(user)
	if not ck(before.is_empty(),"fresh empty app data for all lessons"):quit(1);return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	var totals:Dictionary={}
	for pad:bool in [false,true]:
		var lane:=1 if pad else -1
		var results:Array=[]
		for linked:bool in [false,true]:
			var r:=make_room(true)
			if r==null:quit(1);return
			await process_frame
			var tape:=await drill(r,pad,linked,lane)
			if not tape.is_empty():
				var closes:=[0]
				r.close_requested.connect(func():closes[0]+=1)
				if pad:
					joy(JOY_BUTTON_BACK,true)
					joy(JOY_BUTTON_BACK,false,2)
					if not ck(closes[0]==0,"foreign release cannot close the pad room"):quit(1);return
					joy(JOY_BUTTON_BACK,false)
					joy_pair(JOY_BUTTON_BACK)
				else:
					key(KEY_ESCAPE,true)
					if not ck(closes[0]==0,"Escape down alone cannot close"):quit(1);return
					key(KEY_ESCAPE,false)
					key_pair(KEY_ESCAPE)
				if not ck(closes[0]==1 and not r.advance_tick() and r.accepted_frames()==tape, \
						"one real release-qualified Back closes without altering the accepted trace"):quit(1);return
			r.free()
			if tape.is_empty():quit(1);return
			results.append(tape)
		if not ck(results[0]==results[1],"contested stock/fuse use exact same received input, including aim and movement"):quit(1);return
		totals["pad" if pad else "keyboard"]=var_to_bytes(results[0]).hex_encode().sha256_text()
	var cooldown:=make_room(true)
	if cooldown==null:quit(1);return
	await process_frame
	if not await spent_cooldown(cooldown):quit(1);return
	cooldown.free()
	var held:=make_room(true)
	if held==null:quit(1);return
	await process_frame
	if not held_and_span(held):quit(1);return
	held.free()
	var dash_lab:=make_room(true)
	if dash_lab==null:quit(1);return
	await process_frame
	if not after_dash(dash_lab):quit(1);return
	dash_lab.free()
	var radial:=make_room(true)
	if radial==null:quit(1);return
	await process_frame
	if not dual_focus(radial):quit(1);return
	radial.free()
	var normal:=make_room(false)
	if normal==null:quit(1);return
	for i:int in range(6):await physics_frame
	if not ck(normal.accepted_frames().is_empty(),"real scene clock does not advance before Start"):quit(1);return
	key_pair(KEY_ENTER)
	for i:int in range(12):await physics_frame
	if not ck(not normal.accepted_frames().is_empty(),"standalone physics clock feeds the same room without manual stepping"):quit(1);return
	normal.free()
	ck(tree(user)==before,"opening, input, and closing all rooms create no user files")
	print("LINKED FUSE VIEWPORT checks=%d failures=%d keyboard=43 pad=43 stock_upper=39 stock_lower=0 replay=true no_files=true"%[checks,bad])
	print("LINKED FUSE VIEWPORT TAPE ",totals)
	print("LINKED FUSE GUIDANCE t44=denied t49=placed neutral_edge=true dash_gate=true radial_pair=true")
	quit(int(bad!=0))


func places(room:Control,kind:="link_place")->Array:
	return room.accepted_events().filter(func(e:Dictionary)->bool:return e.kind==kind).map(func(e:Dictionary)->int:return e.tick)

func spent_cooldown(room:Control)->bool:
	var tape:=await drill(room,false,true,-1,true)
	if tape.is_empty():return false
	var g:Dictionary=room.placement_readiness()
	if not ck(g=={"why":"cooldown","tick":44,"until":49} and room._placement_line.text.contains("не раньше t49") \
			and not room._placement_line.text.contains("допустимая точка") and room.visible_marks().nodes.is_empty(), \
			"consumed pair cannot promise placement on tick 44"):return false
	press_mine(false,true)
	if not walk_ticks(room,1):return false
	press_mine(false,false)
	if not ck(room.accepted_frames().back().action_bits==C.PLACE and places(room)==[1,25] \
			and room.accepted_state().tick==44 and room.visible_marks().nodes.is_empty(), \
			"actual fresh PLACE at t44 is accepted input but no node"):return false
	if not walk_ticks(room,4):return false
	g=room.placement_readiness()
	if not ck(g.why=="position" and g.tick==49 and room._placement_line.text.contains("допустимая точка на t49"),
			"after the cooldown a conditional next position is disclosed"):return false
	press_mine(false,true)
	if not walk_ticks(room,1):return false
	press_mine(false,false)
	return ck(places(room)==[1,25,49] and room.visible_marks().nodes==[g.point], \
		"actual t49 press places the exact disclosed point") and check_replay(room)

func held_and_span(room:Control)->bool:
	key_pair(KEY_2)
	key_pair(KEY_ENTER)
	angle(false,-1,true)
	press_mine(false,true)
	if not walk_ticks(room,24):return false
	if not ck(room.placement_readiness().why=="rearm" and room._placement_line.text.contains("на один такт"), \
			"held PLACE at the first possible second tick is not a new edge"):return false
	if not walk_ticks(room,1):return false
	press_mine(false,false)
	if not ck(places(room)==[1] and room.accepted_frames().back().action_bits==C.PLACE \
			and room.placement_readiness().why=="rearm","release before a clock tick is not yet a settled neutral edge"):return false
	if not walk_ticks(room,1):return false
	if not ck(room.accepted_frames().back().action_bits==0 and room.placement_readiness().why=="span" \
			and room._placement_line.text.contains("длина недопустима") and not room._placement_line.text.contains("допустимая точка"), \
			"accepted neutral permits an edge, not the invalid next span"):return false
	press_mine(false,true)
	if not walk_ticks(room,1):return false
	press_mine(false,false)
	if not ck(places(room)==[1] and places(room,"link_refused")==[27],"same-point t27 press really refuses the invalid span"):return false
	if not walk_ticks(room,1):return false
	angle(false,-1,false)
	angle(false,1,true)
	var next:Dictionary=room.placement_readiness()
	if not ck(next.why=="position" and next.tick==29 and next.point==Vector2i(0,128),
			"fresh aim after neutral discloses an admissible second point"):return false
	press_mine(false,true)
	if not walk_ticks(room,1):return false
	press_mine(false,false)
	angle(false,1,false)
	return ck(places(room)==[1,29] and room.visible_marks().nodes==[Vector2i(0,-128),next.point], \
		"fresh second press can place the disclosed node without restarting") and check_replay(room)

func after_dash(room:Control)->bool:
	key_pair(KEY_2)
	key_pair(KEY_ENTER)
	key(KEY_SPACE,true)
	if not walk_ticks(room,1):return false
	key(KEY_SPACE,false)
	if not ck(room.placement_readiness()=={"why":"dash","tick":2,"until":4} \
			and room._placement_line.text.contains("Во время рывка поставить нельзя"),"ongoing dash has precedence over placement readiness"):return false
	press_mine(false,true)
	if not walk_ticks(room,1):return false
	press_mine(false,false)
	if not ck(room.accepted_frames().back().action_bits==C.PLACE and places(room).is_empty(),"actual mine press during dash cannot set a point"):return false
	if not walk_ticks(room,1):return false
	var g:Dictionary=room.placement_readiness()
	if not ck(g.why=="position" and g.tick==4,"dash countdown is exclusive; the first real post-dash tick can place"):return false
	press_mine(false,true)
	if not walk_ticks(room,1):return false
	press_mine(false,false)
	if not ck(places(room)==[4] and room.visible_marks().nodes==[g.point],"actual early post-dash placement agrees with the HUD") \
			or not check_replay(room):return false
	while room.accepted_state().outcome=="running" and room.accepted_frames().size()<room.LIMIT:
		if not walk_ticks(room,1):return false
	return ck(room.placement_readiness().why=="finished" and room._placement_line.text.contains("сравнение завершено") \
		and not room.advance_tick(),"actual terminal or the real training cap outranks any new placement") and check_replay(room)

func current_axes(room:Control)->Array:
	var f:Dictionary=room.accepted_frames().back()
	return [f.move_x,f.move_y,f.aim_x,f.aim_y]

func dual_focus(room:Control)->bool:
	joy_pair(JOY_BUTTON_A)
	axis(JOY_AXIS_LEFT_X,0.8)
	axis(JOY_AXIS_LEFT_Y,0.6)
	axis(JOY_AXIS_RIGHT_X,0.8)
	axis(JOY_AXIS_RIGHT_Y,-0.6)
	if not walk_ticks(room,1):return false
	if not ck(current_axes(room)==[1,1,1,-1],"actual chosen pad has two independently deflected sticks"):return false
	for reverse:bool in [false,true]:
		room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT if reverse else Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT if reverse else Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		if not ck(room.placement_readiness().why=="pause" and room._placement_line.text.contains("на паузе") \
				and not room.advance_tick(),"both focus losses freeze the room and have precedence over guidance"):return false
		room.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN if reverse else Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
		if not ck(not room.advance_tick() and room.placement_readiness().why=="pause", \
				"only one focus recovery cannot advance or announce capacity"):return false
		axis(JOY_AXIS_LEFT_X,0.0)
		axis(JOY_AXIS_RIGHT_X,0.0)
		room.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN if reverse else Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		for a:JoyAxis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y]:axis(a,0.0,2)
		axis(JOY_AXIS_LEFT_X,0.8)
		axis(JOY_AXIS_RIGHT_X,0.8)
		if not walk_ticks(room,1):return false
		if not ck(current_axes(room)==[0,0,1,0],"own partial neutral and foreign full neutral cannot release either stick"):return false
		axis(JOY_AXIS_LEFT_X,0.2)
		axis(JOY_AXIS_LEFT_Y,0.2)
		axis(JOY_AXIS_LEFT_X,0.5)
		if not walk_ticks(room,1):return false
		if not ck(current_axes(room)==[1,0,1,0],"own radial neutral restores only movement"):return false
		axis(JOY_AXIS_RIGHT_X,0.2)
		axis(JOY_AXIS_RIGHT_Y,-0.2)
		axis(JOY_AXIS_RIGHT_X,0.45)
		if not walk_ticks(room,1):return false
		if not ck(current_axes(room)==[1,0,1,-1],"aim resumes independently, preserving its unsent component"):return false
		# Restore genuinely held diagonals before testing the other OUT/IN order.
		axis(JOY_AXIS_LEFT_Y,0.6)
		axis(JOY_AXIS_RIGHT_Y,-0.6)
	return check_replay(room)
