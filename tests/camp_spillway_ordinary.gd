extends SceneTree
const MAIN:=preload("res://main.tscn")
const ID:="spillway_practice"
var checks:=0

func _initialize()->void:
	create_timer(15.0,true,false,true).timeout.connect(func():
		printerr("FAIL CAMP SPILLWAY ORDINARY: watchdog")
		quit(3))
	call_deferred("_run")

func require(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		printerr("FAIL CAMP SPILLWAY ORDINARY: "+label)
		quit(1)
	return ok

func canon(p:String)->String:
	var s:=p.replace("\\","/").simplify_path().trim_suffix("/")
	return s.to_lower() if OS.get_name()=="Windows" else s

func beneath(path:String,fence:String)->bool:
	var p:=path
	if not canon(p).begins_with(canon(fence)+"/"):return false
	for i:int in range(12):
		var parent_path:=p.get_base_dir()
		var dir:=DirAccess.open(parent_path)
		if dir==null or dir.is_link(p.get_file()):return false
		if canon(p)==canon(fence):return true
		if parent_path==p:return false
		p=parent_path
	return false

func scan(path:String,budget:Array,depth:=0)->Dictionary:
	var d:=DirAccess.open(path)
	if d==null or depth>6:return {"ok":false}
	d.include_hidden=true
	var entries:={}
	for file in d.get_files():
		budget[0]-=1
		if budget[0]<0 or d.is_link(file):return {"ok":false}
		var f:=FileAccess.open(path.path_join(file),FileAccess.READ)
		if f==null or f.get_length()>4*1024*1024:return {"ok":false}
		f.close()
		var hash:=FileAccess.get_sha256(path.path_join(file))
		if hash.length()!=64:return {"ok":false}
		entries[file]=hash
	for name in d.get_directories():
		budget[0]-=1
		if budget[0]<0 or d.is_link(name):return {"ok":false}
		if depth==0 and name=="logs":continue
		var nested:=scan(path.path_join(name),budget,depth+1)
		if not nested.ok:return nested
		entries[name+"/"]=nested.entries
	return {"ok":true,"entries":entries}

func settle()->void:
	for i:int in range(4):await process_frame

func key(code:Key)->void:
	for down:bool in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=down
		root.push_input(e,true)

func pad(code:JoyButton,down:bool,id:int)->void:
	var e:=InputEventJoypadButton.new()
	e.button_index=code
	e.pressed=down
	e.device=id
	root.push_input(e,true)

func pair(code:JoyButton,id:int)->void:
	pad(code,true,id)
	pad(code,false,id)

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or OS.get_name() not in ["Linux","Windows"]:quit(2);return
	var fence:=args[0].replace("\\","/").simplify_path()
	var data:=OS.get_environment("APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME")
	var user:=ProjectSettings.globalize_path("user://").replace("\\","/").trim_suffix("/")
	if not fence.is_absolute_path() or canon(fence)!=canon(OS.get_environment("ARPG_CAMP_SPILLWAY_ROOT")) \
		or not fence.get_file().begins_with("arpg-spillway-ordinary.") or canon(data)!=canon(fence.path_join("appdata")) \
		or not canon(user).begins_with(canon(data)+"/") or not beneath(user,fence):
		printerr("FAIL CAMP SPILLWAY ORDINARY: requires a fresh isolated app-data root")
		quit(2);return
	var empty:=scan(user,[192])
	if not empty.ok or not empty.entries.is_empty():quit(2);return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	var host:=MAIN.instantiate()
	root.add_child(host)
	await settle()
	var chosen:Array=[]
	for b in host._rows:
		if b is Button and b.text=="Обычный профиль":chosen.append(b)
	if not require(chosen.size()==1 and not is_instance_valid(host.desk) and scan(user,[192])==empty,"ordinary chooser does not create data"):return
	chosen[0].grab_focus()
	key(KEY_ENTER)
	await settle()
	var desk:Control=host.desk
	if not require(is_instance_valid(desk) and not host.server_ward_study,"real ordinary profile"):return
	var before:Dictionary=host.session.view()
	var saved:=scan(user,[192])
	if not require(saved.ok and not saved.entries.is_empty() and before.phase=="hub" and desk._stage=="hub","fresh ordinary ledger only in test root"):return
	var tile:Button=desk._buttons.get(ID)
	if not require(is_instance_valid(tile),"named practice exists"):return
	desk._scroll.ensure_control_visible(tile)
	tile.grab_focus()
	await settle()
	if not require(root.gui_get_focus_owner()==tile and desk._scroll.get_global_rect().encloses(tile.get_global_rect()),"named practice is focused and visible"):return
	pad(JOY_BUTTON_A,true,6)
	pad(JOY_BUTTON_A,false,0)
	if not require(not is_instance_valid(host._practice),"foreign release does not mount"):return
	pad(JOY_BUTTON_A,false,6)
	await settle()
	var room:Control=host._practice
	if not require(is_instance_valid(room) and room._seat==6 and not room.begun and room.paint_state().tick==0 and room.accepted_frames().is_empty(),"opener does not start transit"):return
	room.set_physics_process(false)
	pair(JOY_BUTTON_A,0)
	pair(JOY_BUTTON_BACK,0)
	if not require(host._practice==room and not room.begun,"foreign pad cannot start or close"):return
	pair(JOY_BUTTON_A,6)
	pad(JOY_BUTTON_DPAD_RIGHT,true,6)
	var moved:bool=room.step()
	pad(JOY_BUTTON_DPAD_RIGHT,false,6)
	if not require(moved and room.paint_state().tick==1 and room.accepted_frames().size()==1 and room.accepted_frames()[0].move_x==1,"seat starts and moves through real input"):return
	pair(JOY_BUTTON_BACK,6)
	await settle()
	if not require(not is_instance_valid(host._practice) and root.gui_get_focus_owner()==tile and scan(user,[192])==saved,"Back returns to exact row without writing"):return
	var origin:Button=desk._buttons.get("origin_counter")
	if not require(is_instance_valid(origin),"independent focus anchor"):return
	origin.grab_focus()
	await settle()
	if not require(root.gui_get_focus_owner()==origin,"second entry cannot reuse sticky focus"):return
	tile.grab_focus()
	await settle()
	key(KEY_ENTER)
	await settle()
	room=host._practice
	if not require(is_instance_valid(room) and room._seat==-1 and not room.begun and room.paint_state().tick==0,"keyboard opens a fresh room without a tick"):return
	key(KEY_ESCAPE)
	await settle()
	if not require(not is_instance_valid(host._practice) and root.gui_get_focus_owner()==tile and scan(user,[192])==saved and host.session.view()==before and host.session.challenge_ticket().is_empty(),"Esc restores exact focus and ordinary data remain unchanged"):return
	print("CAMP SPILLWAY ORDINARY checks=",checks," failures=0")
	quit(0)
