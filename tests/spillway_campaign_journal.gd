extends "./host_expedition.gd"
const Water := preload("res://training/spillway_probe/campaign_coordinator.gd")
const Stock := preload("res://core/expedition/coordinator.gd")
const StdHost := preload("res://ui/expedition_host/host.gd")
const Room := preload("res://training/spillway_probe/room.gd")
const FixtureItems := preload("res://core/items/item_resource.gd")
const Launcher := preload("res://ui/expedition_host/launcher.gd")

class WaterHost extends StdHost:
	func _open_profile(dir:String)->Dictionary:
		var co := Water.new()
		session=co
		return co.create_water(dir,Items.copy_v1())

func scan(path:String,quota:Array,depth:=0)->Dictionary:
	var d:=DirAccess.open(path)
	if d==null or depth>6:return {"ok":false}
	d.include_hidden=true
	var rows:={}
	for name:String in d.get_files():
		quota[0]-=1
		if quota[0]<0 or d.is_link(name):return {"ok":false}
		var file:=FileAccess.open(path.path_join(name),FileAccess.READ)
		if file==null or file.get_length()>4*1024*1024:return {"ok":false}
		file.close()
		var sha:=FileAccess.get_sha256(path.path_join(name))
		if sha.length()!=64:return {"ok":false}
		rows[name]=sha
	for name:String in d.get_directories():
		quota[0]-=1
		if quota[0]<0 or d.is_link(name):return {"ok":false}
		var sub:=scan(path.path_join(name),quota,depth+1)
		if not sub.ok:return sub
		rows[name+"/"]=""
		for k:String in sub.rows: rows[name+"/"+k]=sub.rows[k]
	return {"ok":true,"rows":rows}

func manifest(path:String)->Dictionary:
	return scan(path,[512])

func disk_event(slot:String,seq:int)->Dictionary:
	var bytes:=FileAccess.get_file_as_bytes(slot.path_join("route").path_join("%06d.event"%seq))
	if bytes.is_empty():return {}
	var d:Variant=bytes_to_var(bytes)
	return d.get("data",{}).get("command",{}) if d is Dictionary else {}

func key_to_room(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	root.push_input(e,true)

func viewport_tape(dash:bool)->Array:
	var room:=Room.new()
	if not room.setup("counter",0,true):
		room.free()
		return []
	root.add_child(room)
	await process_frame
	key_to_room(KEY_ENTER,true)
	key_to_room(KEY_ENTER,false)
	var ok:=room.begun and room.accepted_frames().is_empty()
	key_to_room(KEY_D,true)
	for t:int in range(1,40 if dash else 62):
		if not dash and t==21:key_to_room(KEY_D,false)
		if dash and t==24:key_to_room(KEY_SPACE,true)
		if dash and t==25:key_to_room(KEY_SPACE,false)
		ok=room.step() and ok
	key_to_room(KEY_D,false)
	var standing:=room.paint_state()
	var frames:=room.accepted_frames()
	room.free()
	if not check(ok and standing.result==("crossed" if dash else "death") and frames.size()==(39 if dash else 61),"actual viewport reaches exact water terminal"):
		return []
	return frames

func record_entry(slot:String)->bool:
	if not check(not DirAccess.dir_exists_absolute(slot),"fresh candidate slot"):return false
	var h:=WaterHost.new()
	h.data_dir_override=slot
	host=h
	root.add_child(h)
	await process_frame
	var co:Water=h.session
	if not check(is_instance_valid(h.desk) and co.view().ok and co._route_seq==1 \
			and disk_event(slot,1).get("kind")=="water_enroll","new scope enrolled before launch"):return false
	var start:=co.dispatch({"kind":"launch","run_id":"spillway_readonly_1","seed":5,"archetype":"counter","selection":{},"insured":""})
	if not check(start.ok and start.node=="landing" and start.choices.map(func(v):return v.id)==["gallery","floodgate"],"exact ordered ingress"):return false
	h.desk.refresh()
	press("room_floodgate")
	if not await fight_desk("fixture"):return false
	press("room_beacon")
	var beacon:=co.view()
	if not check(beacon.phase=="offer" and beacon.offers.size()==2,"real Landmark offers"):return false
	press("item_"+str(beacon.offers[0].instance_id))
	press("accept")
	if not check(h.desk._buttons.has("room_spillway") and co.view().choices.map(func(x):return x.id)==["lift","spillway","gate"],"exact ordered Beacon edges"):return false
	press("room_spillway")
	var reached:=co.view()
	var water:=co.crossing_ticket()
	var disk:=manifest(slot)
	if not check(disk.ok and reached.phase==Water.PHASE_WATER and reached.node=="spillway" and reached.owned.has(beacon.offers[0].instance_id) \
			and not water.is_empty() and reached.choices.is_empty() and co.challenge_ticket().is_empty(),"real route in crossing, no stock ticket"):return false
	var stock:=Stock.new()
	var refused:=stock.open_session(slot.path_join("route"),FixtureItems.copy_v1(),co._profile_id)
	return check(refused.get("error")=="historical_command_rejected" and not co.resume_battle(water).ok \
		and not co.dispatch({"kind":"enter","run_id":water.run_id,"from":"spillway","to":"breach"}).ok \
		and manifest(slot)==disk,"legacy reader and premature breach refuse without writes")

func settle_entry(slot:String)->bool:
	var disk:=manifest(slot)
	var co:=Water.new()
	var v:=co.open_water(slot,FixtureItems.copy_v1())
	var t:=co.crossing_ticket()
	if not check(disk.ok and v.ok and v.phase==Water.PHASE_WATER and not t.is_empty() and manifest(slot)==disk,"cold restores exact crossing without write"):return false
	var seq:int=co._route_seq
	var success:=await viewport_tape(true)
	var death:=await viewport_tape(false)
	if success.is_empty() or death.is_empty():return false
	var wrong:=t.duplicate(true)
	wrong.scope="a".repeat(64)
	var suffix:=success.duplicate(true)
	var last:Dictionary=success.back().duplicate(true)
	last.tick=40
	suffix.append(last)
	for rejected:Array in [[t,success.slice(0,38)],[t,suffix],[t,death],[wrong,success]]:
		var bad:=co.dispatch({"kind":"water_complete","ticket":rejected[0],"frames":rejected[1]})
		if not check(not bad.ok and co._route_seq==seq and co.crossing_ticket()==t and manifest(slot)==disk,"prefix/suffix/death/foreign exact ticket refused"):return false
	var cmd:={"kind":"water_complete","ticket":t,"frames":success}
	var saved:=co.dispatch(cmd)
	var after:=manifest(slot)
	if not check(saved.ok and not saved.retry and co._route_seq==seq+1 and saved.phase=="choose" and saved.node=="spillway" \
			and saved.choices.map(func(w):return w.id)==["breach"] and saved.ticket.is_empty() \
			and saved.crossing_receipt.ticks==39 and saved.crossing_receipt.tape_sha==Stock.A.digest(success) \
			and saved.owned==v.owned and saved.pending==v.pending and saved.loadout==v.loadout and saved.contract_wins==v.contract_wins \
			and after.ok and disk_event(slot,seq+1)==cmd,"real complete opens only breach and awards nothing"):return false
	var added:Array=after.rows.keys().filter(func(rel):return not disk.rows.has(rel))
	return check(added.size()==2 and added.has("route/%06d.event"%(seq+1)) and added.has("route/%06d.tip"%(seq+1)) \
		and disk.rows.keys().all(func(rel):return after.rows.get(rel)==disk.rows[rel]),"one event and tip; ledger, scope and prior WAL bytes intact")

func cold_terminal(slot:String)->bool:
	var before:=manifest(slot)
	var co:=Water.new()
	var state:=co.open_water(slot,FixtureItems.copy_v1())
	if not check(before.ok and state.ok and state.phase=="choose" and state.choices.map(func(x):return x.id)==["breach"] \
			and co.crossing_ticket().is_empty() and manifest(slot)==before,"third process cold-verifies terminal without writes"):return false
	var event:=disk_event(slot,co._route_seq)
	if not check(event.get("kind")=="water_complete","actual durable complete command"):return false
	var retry:=co.dispatch(event)
	if not check(retry.ok and retry.retry and manifest(slot)==before and co.view()==state,"exact same request idempotent on cold retry"):return false
	var next:=co.dispatch({"kind":"enter","run_id":state.run_id,"from":"spillway","to":"breach"})
	return check(next.ok and co.challenge_ticket().get("encounter")=="quarry_boss","normal next encounter is authentic boss")

func refuse_unmarked(slot:String)->bool:
	var before:=manifest(slot)
	if not check(before.ok and Water._dedicated_slot(slot,false),"unmarked copy occupies canonical pilot path"):return false
	var co:=Water.new()
	var result:=co.open_water(slot,FixtureItems.copy_v1())
	var fresh:=Water.new()
	return check(result.get("error")=="campaign_journal_incomplete" \
		and fresh.create_water(slot,FixtureItems.copy_v1()).get("error")=="water_scope_path" \
		and manifest(slot)==before,"exact missing-tip refusal, not an outer-path rejection or repair")

func cold_existing(title:String,dir:String,campaign:bool)->bool:
	var node:=Main.instantiate()
	root.add_child(node)
	await process_frame
	var chosen:Array=[]
	for b in node._rows:
		if b is Button and b.text==title:chosen.append(b)
	if not check(chosen.size()==1 and not is_instance_valid(node.desk),"fresh Main offers exact profile selection"):
		node.free()
		return false
	chosen[0].grab_focus()
	key_to_room(KEY_ENTER,true)
	key_to_room(KEY_ENTER,false)
	await process_frame
	await process_frame
	var v:Dictionary=node.session.view()
	var ok:=check(is_instance_valid(node.desk) and node.session._root==dir and node.server_ward_study==campaign \
		and v.get("phase")=="finished" and v.get("outcome")=="boss_victory" and v.get("contract_wins",{}).get(v.get("run_id"))=="close_sluice",
		"existing profile opens its genuine settled run through the unchanged Main")
	node.free()
	return ok

func fences(slot:String,user:String)->bool:
	var ordinary:=user.path_join("expedition_v2")
	var archive:=user.path_join(Launcher.CAMPAIGN_HOME).path_join(Launcher.CAMPAIGN_ID)
	var stock_before:=manifest(ordinary)
	var archive_before:=manifest(archive)
	var home:=slot.get_base_dir()
	var user_dir:=DirAccess.open(user)
	if not check(stock_before.ok and archive_before.ok and user_dir!=null and not DirAccess.dir_exists_absolute(home),"genuine stock and archived cuts; dedicated home not created"):return false
	for path:String in [ordinary,archive]:
		for sub:String in ["","ledger","battle_progress"]:
			var backed:=path if sub.is_empty() else path.path_join(sub)
			if not check(DirAccess.dir_exists_absolute(backed),"actual route/ledger/WAL parent exists"):return false
			var nested:=backed.path_join(Water.SLOT)
			var bad:=Water.new()
			if not check(bad.create_water(nested,FixtureItems.copy_v1()).get("error")=="water_scope_path" \
				and bad.open_water(nested,FixtureItems.copy_v1()).get("error")=="water_scope_path" \
				and not DirAccess.dir_exists_absolute(nested),"nested pilot is refused before mkdir"):return false
	if not check(user_dir.create_link(ordinary,home)==OK and user_dir.is_link(Water.DEDICATED_HOME),"real dedicated-home symlink to ordinary"):return false
	var home_block:=Water.new()
	if not check(home_block.create_water(slot,FixtureItems.copy_v1()).get("error")=="water_scope_path" \
		and home_block.open_water(slot,FixtureItems.copy_v1()).get("error")=="water_scope_path" \
		and DirAccess.remove_absolute(home)==OK,"reject both opens through aliased home"):return false
	if not check(user_dir.make_dir(Water.DEDICATED_HOME)==OK,"fresh test-owned dedicated parent"):return false
	var home_dir:=DirAccess.open(home)
	if not check(home_dir!=null and home_dir.create_link(archive,slot)==OK and home_dir.is_link(Water.SLOT),"real pilot leaf symlink to /3"):return false
	var leaf_block:=Water.new()
	if not check(leaf_block.create_water(slot,FixtureItems.copy_v1()).get("error")=="water_scope_path" \
		and leaf_block.open_water(slot,FixtureItems.copy_v1()).get("error")=="water_scope_path" \
		and DirAccess.remove_absolute(slot)==OK,"reject both opens through aliased leaf"):return false
	var retained:=FileAccess.open(home.path_join(".retained"),FileAccess.WRITE)
	if not check(retained!=null and retained.store_buffer("not a water slot".to_utf8_buffer()),"unrelated hidden file in expected namespace"):return false
	retained.close()
	var hidden:=Water.new()
	if not check(hidden.create_water(slot,FixtureItems.copy_v1()).get("error")=="water_scope_path" \
		and FileAccess.get_file_as_string(home.path_join(".retained"))=="not a water slot" \
		and not DirAccess.dir_exists_absolute(slot),"expected home with unrelated file never reused"):return false
	if not check(DirAccess.remove_absolute(home.path_join(".retained"))==OK and DirAccess.remove_absolute(home)==OK \
		and manifest(ordinary)==stock_before and manifest(archive)==archive_before,"exact legacy names and bytes with no created water subtree"):return false
	if not await cold_existing("Обычный профиль",ordinary,false):return false
	if not await cold_existing("Продолжить экспедицию",archive,true):return false
	return check(manifest(ordinary)==stock_before and manifest(archive)==archive_before,"fresh stock and /3 reopen leave exact byte manifests unchanged")

func _run()->void:
	var a:=OS.get_cmdline_user_args()
	if a.size()!=2 or a[0] not in ["fence","record","settle","cold","refuse"]:quit(2);return
	var fence:=a[1].simplify_path()
	var data:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	if not fence.is_absolute_path() or fence!=OS.get_environment("ARPG_WATER_PROOF_ROOT") \
			or not fence.get_file().begins_with("arpg-water-journal.") or not DirAccess.dir_exists_absolute(fence) \
			or not Water._safe_chain(fence) or data!=fence.path_join("reject-data" if a[0]=="refuse" else "data") \
			or not user.begins_with(data+"/"):
		quit(2);return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(960,640)
	var slot:=Water.profile_slot()
	var ok:=false
	match a[0]:
		"fence":ok=await fences(slot,user)
		"record":ok=await record_entry(slot)
		"settle":ok=await settle_entry(slot)
		"cold":ok=cold_terminal(slot)
		"refuse":ok=refuse_unmarked(slot)
	print("SPILLWAY CAMPAIGN JOURNAL %s checks=%d failures=%d" % [a[0],checks,failures])
	quit(0 if ok and failures==0 else 1)
