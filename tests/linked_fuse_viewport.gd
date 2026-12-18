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

func aim(value:int,id:=SEAT)->void:
	var e:=InputEventJoypadMotion.new()
	e.device=id
	e.axis=JOY_AXIS_RIGHT_Y
	e.axis_value=0.8*value
	root.push_input(e,true)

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

func drill(room:Control,pad:bool,linked:bool,lane:int)->Array:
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
	if linked and not ck(room._status.text.contains("второй узел доступен") and not room.visible_marks().armed, \
			"one node still has no armed line"):return []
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
	if not walk_ticks(room,3):return []
	left(pad,false)
	var expected:Array=[43] if linked else ([39] if lane<0 else [])
	if not ck(hits(room.accepted_events())==expected and room.accepted_state().tick==45 \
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
	quit(int(bad!=0))
