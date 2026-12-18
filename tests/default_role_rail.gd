extends "./default_beacon_plate.gd"
var _role:="counter"
var _expect_cue:=false
var _art_samples:={}
var _seen_poses:={}

func inspect(stage:String, should_show:bool)->void:
	await _sample(stage,host.active_duel.arena if is_instance_valid(host.active_duel) else null)
	var panel:=host.desk.find_child("HeroTripCue",true,false) as PanelContainer
	if not host.desk.is_visible_in_tree() and panel!=null:
		expect(not panel.is_visible_in_tree(),"hidden Hub portrait cannot overlay the arena")
		panel=null
	expect((panel!=null)==(should_show and _expect_cue),stage+" has exactly the scoped cue")
	if panel==null: return
	var portrait:=panel.find_child("HeroTripPortrait",true,false) as TextureRect
	var name_:="guardian" if _role=="counter" else "trapper"
	var labels:=panel.find_children("*","Label",true,false)
	expect(portrait!=null and portrait.texture.resource_path.ends_with("/"+name_+".png")
		and portrait.texture.get_size()==Vector2(48,48) and portrait.size==Vector2(48,48)
		and portrait.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST,"same original nearest 48px portrait for the assigned role")
	expect(labels.size()==2 and labels[0].text=="В ПОХОДЕ" and labels[1].text==host.desk.ORIGIN[_role],"plain current role")
	expect(panel.mouse_filter==Control.MOUSE_FILTER_IGNORE and panel.focus_mode==Control.FOCUS_NONE
		and panel.get_global_rect().end.x<=host.desk._scroll.get_global_rect().position.x
		and panel.get_global_rect().end.y<=root.size.y and host.desk.find_child("BeaconReceiptCue",true,false)==null,
		"restricted passive rail, no control, clipping or Beacon overlap")
	_art_samples[stage]={"role":_role,"texture":portrait.texture.resource_path,"rect":geom(panel.get_global_rect())}

func walk_and_hit()->bool:
	var duel:Control=host.active_duel
	if not is_instance_valid(duel): return false
	duel.set_physics_process(false)
	var right:=InputEventKey.new()
	right.physical_keycode=KEY_D
	right.pressed=true
	duel.route_event(right)
	for i:int in range(18):
		expect(duel.advance_seconds(duel.DT)==1,"one actual accepted walking frame")
		var pose:String=duel.arena.animator.frame(duel.snapshot,false)
		_seen_poses[pose]=true
		_wire.append({"snapshot":var_to_str(duel.snapshot).sha256_text(),"pose":pose,"threat":var_to_str(duel.arena.threat_view()).sha256_text()})
		if pose not in ["idle_a","idle_b"] and not _views.has(pose):
			await inspect(pose,false)
	right.pressed=false
	duel.route_event(right)
	var hit:=InputEventKey.new()
	hit.physical_keycode=KEY_F
	hit.pressed=true
	duel.route_event(hit)
	expect(duel.advance_seconds(duel.DT)==1,"one actual accepted basic attack frame")
	var pose:String=duel.arena.animator.frame(duel.snapshot,false)
	_seen_poses[pose]=true
	_wire.append({"snapshot":var_to_str(duel.snapshot).sha256_text(),"pose":pose,"threat":var_to_str(duel.arena.threat_view()).sha256_text()})
	await inspect("actual_attack",false)
	return _seen_poses.has("walk_a") and _seen_poses.has("walk_b") and _seen_poses.has("walk_c") and _seen_poses.has("attack")

func _capture()->void:
	var dims:=Vector2i(800,600)
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-dir="): folder=arg.split("=",true,1)[1]
		if arg=="--wide": dims=Vector2i(1280,720)
		if arg=="--trapper": _role="trapper"
		if arg=="--hero-rail": _expect_cue=true
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder.path_join("save"))!=OK:
		quit(2)
		return
	_pad=dims.x>800
	root.content_scale_size=Vector2i.ZERO
	root.size=dims
	host=DefaultMain.instantiate()
	host.data_dir_override=folder.path_join("save")
	root.add_child(host)
	await inspect("camp",false)
	if not activate("origin_"+_role): quit(3); return
	expect(host.desk._selected==_role,"true menu input selects requested role")
	# Preserve deterministic launch entropy, using ordinary Coordinator.
	var created:Dictionary=host.session.dispatch({"kind":"launch","run_id":"role-rail-v1-"+_role,"seed":6,
		"archetype":host.desk._selected,"selection":{},"insured":""})
	expect(created.ok and host.session.view().archetype==_role,"actual default authority accepts role")
	host.desk.refresh()
	await inspect("route",true)
	var first:Dictionary=host.session.view().choices[0]
	if not activate("room_"+str(first.id)): quit(3); return
	await inspect("approach",true)
	if not activate("fight"): quit(3); return
	expect(await walk_and_hit(),"true four poses: walk a/b/c and accepted attack")
	expect(host.session.view().phase=="battle" and host.session.view().archetype==_role,"same committed ordinary Host challenge")
	var json:=FileAccess.open(folder.path_join("default-role-rail.json"),FileAccess.WRITE)
	json.store_string(JSON.stringify({"views":_views,"wire":_wire,"portrait":_art_samples}))
	json.close()
	print("DEFAULT ROLE RAIL checks=%d failures=%d role=%s viewport=%dx%d" % [_checks,_fails,_role,dims.x,dims.y])
	quit(int(_fails!=0))
