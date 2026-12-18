extends "./quarry_ui_capture.gd"
## Runs the actual project entry scene. The only override is a fresh journal path.
const DefaultMain:=preload("res://main.tscn")
var host:Node
var _new_plate:=false
var _pad:=false
var _views:Dictionary={}
var _wire:Array=[]
var _files:Dictionary={}
var _checks:=0
var _fails:=0

func expect(ok:bool,detail:String)->void:
	_checks+=1
	if not ok:
		_fails+=1
		printerr("FAIL ",detail)

func input(code:Key,pad_code:JoyButton,force_pad:Variant=null)->void:
	var use_pad:bool=_pad if force_pad==null else force_pad
	for down:bool in [true,false]:
		if use_pad:
			var pad:=InputEventJoypadButton.new()
			pad.button_index=pad_code
			pad.pressed=down
			root.push_input(pad,true)
		else:
			var key:=InputEventKey.new()
			key.keycode=code
			key.physical_keycode=code
			key.pressed=down
			root.push_input(key,true)

func activate(id:String)->bool:
	var controls:Dictionary=host.desk._buttons
	expect(controls.has(id),id+" actual button is published")
	if not controls.has(id):return false
	var node:Button=controls[id]
	node.grab_focus()
	input(KEY_ENTER,JOY_BUTTON_A)
	return true

func pic(tex:Texture2D)->String:
	var key:=tex.resource_path
	if key.is_empty():
		for n:String in S.MARKS:
			if S.icon(n)==tex:
				key="pixel_glyph_"+n
				break
	if key.is_empty():return ""
	if _files.has(key):return _files[key]
	var file:="src-"+key.sha256_text().left(16)+".png"
	expect(tex.get_image().save_png(folder.path_join(file))==OK,"export true loaded texture "+key)
	_files[key]=file
	return file

func _facts()->Dictionary:
	var controls:={}
	for id:String in host.desk._buttons:
		var b:Button=host.desk._buttons[id]
		controls[id]={"bounds":geom(b.get_global_rect()),"minimum":[b.get_combined_minimum_size().x,b.get_combined_minimum_size().y],
			"focused":b.has_focus(),"enabled":not b.disabled,"text":b.text,"tip":b.tooltip_text,
			"next":_focus_target(b,b.focus_next),"previous":_focus_target(b,b.focus_previous),"clip":geom(host.desk._scroll.get_global_rect())}
	return controls

func _focus_target(b:Button,path:NodePath)->String:
	var n:=b.get_node_or_null(path)
	return str(n.get_meta("hub_id","")) if n!=null else ""

func _sample(id:String,a:Control=null)->void:
	await settle()
	snap(id,host,a)
	var fname:="%s-%dx%d.json"%[id,root.size.x,root.size.y]
	var art:Crawl=get_tree_crawl()
	var state:Dictionary=host.session.view()
	_views[id]={"source":fname,"state":var_to_str(state).sha256_text(),"facts":_facts(),
		"focus":"" if root.gui_get_focus_owner()==null else str(root.gui_get_focus_owner().get_meta("hub_id","")),
		"plate":art.plate,"plate_box":art.bounds}
	if id in ["offer","offer_confirm","offer_cancelled"]:
		expect(art.plate.ends_with("/beacon.png") if _new_plate else art.plate.ends_with("/seal.png"),
			"actual default offer rail uses its designated motif")
	if id=="gear":
		expect(art.plate.ends_with("/seal.png"),"Arsenal ribbon retains its original illustration")

class Crawl:
	var plate:=""
	var bounds:Array=[]

func get_tree_crawl()->Crawl:
	var q:=Crawl.new()
	if not host.desk.is_visible_in_tree():return q
	var plate:=host.desk.find_child("QuarryIllustration",true,false) as TextureRect
	if is_instance_valid(plate):
		q.plate=plate.texture.resource_path
		q.bounds=geom(plate.get_global_rect())
		expect(plate.texture.get_size()==Vector2(96,104) and plate.mouse_filter==Control.MOUSE_FILTER_IGNORE,
			"original rail geometry and pointer behavior")
	return q

func _played()->bool:
	var duel:Control=host.active_duel
	if not is_instance_valid(duel):return false
	duel.set_physics_process(false)
	var flags:={}
	for i in range(1200):
		if not is_instance_valid(host.active_duel):break
		var b:Dictionary=duel.snapshot
		var zone:Dictionary=duel.C.hazard(b)
		var guard:=InputEventKey.new()
		guard.keycode=KEY_Q
		guard.physical_keycode=KEY_Q
		guard.pressed=b.phase=="warning" and b.tick+1==zone.from_tick
		duel.route_event(guard)
		var hit:=InputEventMouseButton.new()
		hit.button_index=MOUSE_BUTTON_LEFT
		hit.pressed=b.tick+1<b.riposte_until
		hit.position=duel.arena.get_global_transform_with_canvas()*duel.arena.screen_point(Vector2(b.enemy_x,b.enemy_y))
		duel.route_event(hit)
		expect(duel.advance_seconds(duel.DT)==1,"one real accepted and journaled stage")
		var s:Dictionary=duel.snapshot
		var point:Vector2=duel.arena.screen_point(Vector2(s.enemy_x,s.enemy_y))
		_wire.append({"tick":s.tick,"state":var_to_str(s).sha256_text(),"signals":var_to_str(duel.arena.threat_view()).sha256_text(),
			"status":duel.state_label.text,"origin":[point.x,point.y]})
		if s.phase in ["warning","active"] and not flags.has(s.phase) and s.outcome=="running":
			flags[s.phase]=true
			await _sample("arena_"+s.phase,duel.arena)
	return not is_instance_valid(host.active_duel) and host.session.view().phase=="choose" and host.last_submission.ok

func _route()->void:
	await _sample("camp")
	# Keep the real Coordinator/world/item generator. Fix only launch entropy
	# between the old and new copies; all subsequent choices use UI events.
	var start:Dictionary=host.session.dispatch({"kind":"launch","run_id":"default-beacon-look-v1","seed":6,
		"archetype":"counter","selection":{},"insured":""})
	expect(start.ok and host.session.view().phase=="choose","real default Coordinator admits the same launch seed")
	if not start.ok:return
	host.desk.refresh()
	await _sample("route")
	var room:Dictionary=host.session.view().choices[0]
	if not activate("room_"+str(room.id)):return
	await _sample("approach")
	if not activate("fight"):return
	expect(await _played(),"actual default Host accepts battle victory")
	var road:Dictionary=host.session.view()
	expect(road.phase=="choose" and road.choices.any(func(n):return n.id=="beacon"),"real first room leads to Beacon")
	if not activate("room_beacon"):return
	await _sample("offer")
	var unchosen:Dictionary=host.session.view()
	expect(unchosen.phase=="offer" and unchosen.offers.size()==2 and unchosen.owned.is_empty(),"real two offers, not a mock panel")
	var item:String=unchosen.offers[0].instance_id
	var id:="item_"+item
	if not activate(id):return
	await _sample("offer_confirm")
	expect(host.desk._buttons.cancel.has_focus() and host.session.view()==unchosen,"confirmation opens on safe Back without giving a reward")
	input(KEY_ESCAPE,JOY_BUTTON_B)
	await _sample("offer_cancelled")
	expect(host.desk._buttons[id].has_focus() and host.session.view()==unchosen,"cancel restores exactly the original item and state")
	if not activate(id) or not activate("accept"):return
	await _sample("secured")
	var now:Dictionary=host.session.view()
	expect(now.phase=="choose" and now.owned.keys()==[item],"explicit authorization preserves exactly the same named find")
	if not activate("room_lift"):return
	await _sample("lift_confirm")
	expect(host.session.view()==now and host.desk._buttons.cancel.has_focus(),"same evacuation guard and focus")
	if not activate("accept"):return
	await _sample("finished")
	expect(host.session.view().phase=="finished" and host.session.view().owned.keys()==[item],"authoritative Lift finalizes same offer")
	if not activate("camp") or not activate("gear"):return
	await _sample("gear")

func _capture()->void:
	var dims:=Vector2i(800,600)
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-dir="):folder=arg.split("=",true,1)[1]
		if arg=="--wide":dims=Vector2i(1280,720)
		if arg=="--beacon-plate":_new_plate=true
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder):quit(2);return
	var profile:=folder.path_join("save")
	if DirAccess.dir_exists_absolute(profile) or DirAccess.make_dir_absolute(profile)!=OK:
		printerr("fresh proof directory required")
		quit(2)
		return
	_pad=dims.x>800
	root.content_scale_size=Vector2i.ZERO
	root.size=dims
	host=DefaultMain.instantiate()
	host.data_dir_override=profile
	root.add_child(host)
	await _route()
	expect(_views.size()==12 and _wire.size()>40,"complete default route and battle proof")
	var out:=FileAccess.open(folder.path_join("default-beacon.json"),FileAccess.WRITE)
	out.store_string(JSON.stringify({"views":_views,"wire":_wire,"assets":_files}))
	out.close()
	print("DEFAULT BEACON checks=%d failures=%d menus=%d frames=%d viewport=%dx%d"%[
		_checks,_fails,_views.size(),_wire.size(),dims.x,dims.y])
	quit(0 if _fails==0 else 1)
