extends SceneTree
## Actual ordinary Host and Viewport events; no chosen loot roll, no forced seed.
const Trial:=preload("res://training/expedition_v1_knowledge_actions/camp_host.gd")
const Gate:=preload("res://training/expedition_v1_knowledge_actions/camp_return.gd")
const PlainDesk:=preload("res://ui/hub/hub.tscn")
const C:=preload("res://core/combat/fixture_combat.gd")
var host:Trial
var checks:=0
var failed:=0

func _initialize()->void: call_deferred("_main")

func yes(passed:bool,detail:String)->bool:
	checks+=1
	if not passed:
		failed+=1
		printerr("FAIL ",detail)
	return passed

func press_pad(code:int)->void:
	for down:bool in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.pressed=down
		e.button_index=code
		root.push_input(e,true)

func press_key(code:Key)->void:
	for down:bool in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down
		e.keycode=code
		e.physical_keycode=code
		root.push_input(e,true)

func pick(id:String,keyboard:=false)->bool:
	var b:Button=host.desk._buttons.get(id)
	if not yes(is_instance_valid(b) and not b.disabled,"interactive "+id): return false
	b.grab_focus()
	if keyboard: press_key(KEY_ENTER)
	else: press_pad(JOY_BUTTON_A)
	return true

func axis(one:JoyAxis,n:int)->void:
	var e:=InputEventJoypadMotion.new()
	e.axis=one
	e.axis_value=n
	root.push_input(e,true)

func snapshot(dir:String)->Dictionary:
	var out:={}
	for file:String in DirAccess.get_files_at(dir):
		out[file]=FileAccess.get_sha256(dir.path_join(file))
	for sub:String in DirAccess.get_directories_at(dir):
		out[sub]=snapshot(dir.path_join(sub))
	return out

func label(id:String)->String:
	var node:=host.desk._list.get_node_or_null(id) as Label
	return "" if node==null else node.text

func win_first()->bool:
	var first:Dictionary=host.session.view().choices[0]
	if not pick("room_"+first.id) or not pick("fight"): return false
	var duel:Control=host.active_duel
	if not yes(is_instance_valid(duel),"actual first arena"): return false
	duel.set_physics_process(false)
	for _i:int in range(900):
		if not is_instance_valid(host.active_duel): break
		var s:Dictionary=duel.snapshot
		var t:int=s.tick+1
		var aim:=Vector2i(signi(s.enemy_x-s.x),signi(s.enemy_y-s.y))
		if aim==Vector2i.ZERO: aim=Vector2i.RIGHT
		var walk:=Vector2i.ZERO
		var dis:=Vector2i(s.enemy_x-s.x,s.enemy_y-s.y).length_squared()
		var z:=C.hazard(s)
		var action:=-1
		if not z.is_empty() and C.contains(z,s.x,s.y) and t>=z.from_tick-5:
			aim=Vector2i.LEFT if z.shape=="strip" and z.half_x<z.half_y else Vector2i.DOWN
			walk=aim
			if t==z.from_tick-2: action=JOY_BUTTON_B
		elif s.phase=="approach" and s.mine_placed<0 and dis>=420*420:
			action=JOY_BUTTON_Y
		elif dis<=200*200 and not s.phase in ["approach","relocate"]:
			action=JOY_BUTTON_A
		axis(JOY_AXIS_LEFT_X,walk.x)
		axis(JOY_AXIS_LEFT_Y,walk.y)
		axis(JOY_AXIS_RIGHT_X,aim.x)
		axis(JOY_AXIS_RIGHT_Y,aim.y)
		if action>=0: press_pad(action)
		if duel.advance_seconds(duel.DT)!=1: return false
	return not is_instance_valid(host.active_duel) and host.last_submission.get("ok",false) and host.session.view().last_battle=="victory"

func lane(dir:String,index:int)->bool:
	if DirAccess.make_dir_absolute(dir)!=OK: return false
	host=Trial.new()
	root.size=Vector2i(800,600) if index==0 else Vector2i(960,640)
	if not yes(not host.configure_private_review(dir,"local_player") and host.configure_private_review(dir,"knowledge_lab_panel"+str(index)),"explicit fresh private host"): return false
	root.add_child(host)
	await process_frame
	if not yes(host.session.view().owned.is_empty() and not host.desk._buttons.has("retension_review") and not Gate.inspect(host.session).ok,"fresh, empty, not eligible"): return false
	var keyboard:=index==0
	if not pick("origin_trapper",keyboard) or not pick("launch",keyboard) or not yes(win_first(),"synthetic pad wins the genuine first ordinary fight") or not pick("room_beacon",keyboard):
		return false
	var offer:Dictionary=host.session.view().offers[index]
	if not pick("item_"+offer.instance_id,keyboard) or not pick("accept",keyboard) or not pick("room_lift",keyboard):
		return false
	var pre:=snapshot(dir)
	if keyboard: press_key(KEY_ESCAPE)
	else: press_pad(JOY_BUTTON_B)
	if not yes(host.session._state.profile.payload.knowledge.first_landmark and not Gate.inspect(host.session).ok \
			and not host.desk._buttons.has("retension_review") and snapshot(dir)==pre,"knowledge alone and cancelled lift are not a settled return"):
		return false
	if not pick("room_lift",keyboard) or not pick("accept",keyboard) or not pick("camp",keyboard):
		return false
	var recorded:=snapshot(dir)
	var proof:=Gate.inspect(host.session)
	if not yes(proof.get("ok",false) and proof.draft_only and not proof.usable and not proof.durable_spend \
			and host.session._route_seq==7 and host.session.view().loadout.equipped.is_empty(),"exact returned first camp, no gear or skill grant"):
		return false
	var old:Button=host.desk._buttons.retension_review
	if not pick("retension_review",keyboard): return false
	if not yes("недоступна в бою" in label("RetensionStatus") and "исходный 131-й" in label("RetensionExample") \
			and not is_instance_valid(host.active_duel) and snapshot(dir)==recorded,"truthful visible draft and sample only"):
		return false
	press_key(KEY_C)
	press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	if keyboard: press_key(KEY_ESCAPE)
	else: press_pad(JOY_BUTTON_B)
	old.pressed.emit() # Old epoch cannot open again.
	if not yes(label("RetensionStatus").is_empty() and root.gui_get_focus_owner()==host.desk._buttons.retension_review \
			and snapshot(dir)==recorded,"cancel restores focus; neither shortcuts nor stale button write"): return false
	var d:=DirAccess.open(dir)
	if d.make_dir("route.lock")!=OK: return false
	if not pick("retension_review",keyboard): return false
	if not yes(not Gate.inspect(host.session).ok and "не подтверждено" in label("RetensionStatus"),"lock invalidates prior eligibility"):
		return false
	if d.remove("route.lock")!=OK: return false
	var tmp_file:="rogue.hidden"
	var tmp:=FileAccess.open(dir.path_join(tmp_file),FileAccess.WRITE)
	if not yes(tmp!=null,"test can add stray file to isolated lane"): return false
	tmp.store_string("test-only")
	tmp.close()
	if not yes(not Gate.inspect(host.session).ok,"stray route file denies even though trusted memory is intact") or d.remove(tmp_file)!=OK: return false
	var detached:=Gate.inspect(host.session)
	detached.heads.clear()
	if not yes(Gate.inspect(host.session).heads.size()==2 and snapshot(dir)==recorded,"read-only detached projection"):
		return false
	host.free()
	return true

func _main()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var plain:=PlainDesk.instantiate()
	root.add_child(plain)
	yes(not plain._buttons.has("retension_review") and not plain.has_method("_open_review"),"ordinary UI does not install private panel")
	plain.free()
	for i:int in range(2):
		if not await lane(args[0].path_join("camp"+str(i)),i):
			if is_instance_valid(host): host.free()
			quit(1)
			return
	print("retension camp checks=%d failures=%d"%[checks,failed])
	quit(1 if failed>0 else 0)
