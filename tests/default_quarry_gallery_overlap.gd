extends "./default_quarry_gallery_inlay.gd"

func _capture()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=5 or argv[1] not in ["800","1280"] or argv[2] not in ["normal","reduced"] or argv[3] not in ["old","new"]:
		quit(2); return
	folder=argv[0]
	var alpha:=Image.load_from_file(argv[4])
	if alpha==null or alpha.get_size()!=Vector2i(70,56): quit(2); return
	var save:=folder.path_join("save")
	if DirAccess.make_dir_absolute(save)!=OK: quit(2); return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1280,720) if argv[1]=="1280" else Vector2i(800,600)
	_pad=argv[1]=="1280"
	host=DefaultMain.instantiate()
	host.data_dir_override=save
	root.add_child(host)
	await settle()
	if argv[2]=="reduced": host.visual_effects.toggle()
	var run:="gallery-inlay-verification-gallery"
	var seed:=-1
	for n:int in range(32):
		if "gallery" in World.for_run(run,n).nodes.landing.next:
			seed=n; break
	var made:Dictionary=host.session.dispatch({"kind":"launch","run_id":run,"seed":seed,
		"archetype":"counter","selection":{},"insured":""})
	if not made.ok: quit(3); return
	host.desk.refresh()
	if not activate("room_gallery") or not activate("fight") or not is_instance_valid(host.active_duel):
		quit(3); return
	var duel:Control=host.active_duel
	duel.set_physics_process(false)
	await settle()
	var matched:Dictionary={}
	for i:int in range(400):
		if not is_instance_valid(host.active_duel): break
		var b:Dictionary=duel.snapshot
		var goal:=Vector2i(660,-440)-Vector2i(b.x,b.y)
		# Reach the prop by ordinary native-shaped input, not a restored
		# or moved snapshot; then stay still long enough for a real warning.
		var before_threat:Dictionary=duel.C.hazard(b)
		var just_guard:bool=b.phase=="warning" and b.tick+1==before_threat.from_tick
		for specification:Array in [[KEY_D,goal.x>18],[KEY_A,goal.x< -18],[KEY_W,goal.y< -18],[KEY_S,goal.y>18],[KEY_Q,just_guard]]:
			var event:=InputEventKey.new()
			event.physical_keycode=specification[0]
			event.pressed=specification[1]
			duel.route_event(event)
		if duel.advance_seconds(duel.DT)!=1: quit(4); return
		var state:Dictionary=duel.snapshot
		if not state.phase in ["warning","active"] or state.outcome!="running" or matched.has(state.phase): continue
		var threat:Dictionary=duel.arena.threat_view()
		var drawing:Array=duel.arena.art_commands()
		var prop:Rect2=Rect2()
		var order:=-1
		var expected:="set_gallery_inlay" if argv[3]=="new" else "set_furnace"
		for n:int in range(drawing.size()):
			if drawing[n].get("key")==expected:
				prop=drawing[n].rect
				order=n
		if order<0: continue
		var points:int=0
		# Require intersections with the actual opaque sprite, not just
		# its transparent 140×112 bounding rectangle. Traverse the
		# real command contour at ≤1 screen px intervals.
		var outline:PackedVector2Array=threat.outline
		for j:int in range(outline.size()-1):
			var a:Vector2=outline[j]
			var b_:Vector2=outline[j+1]
			var intervals:=maxi(1,ceili(a.distance_to(b_)))
			for n:int in range(intervals+1):
				var point:=a.lerp(b_,float(n)/float(intervals))
				if prop.has_point(point):
					var texel:=Vector2i((point-prop.position)/2.0)
					if alpha.get_pixelv(texel).a>0.0: points+=1
		if points==0: continue
		expect(order<drawing.size()-1,"floor decoration precedes the remaining cue commands")
		matched[state.phase]={"tick":str(state.tick),"overlap_points":str(points),"state":var_to_str(state).sha256_text(),
			"box":geom(prop),"from":str(threat.zone.from_tick),"until":str(threat.zone.until_tick)}
		snap("overlap-"+state.phase,host,duel.arena)
		if matched.size()==2: break
	var record:=FileAccess.open(folder.path_join("overlap.json"),FileAccess.WRITE)
	record.store_string(JSON.stringify(matched))
	record.close()
	print("GALLERY OVERLAP ",matched.keys()," at ",argv[1]," ",argv[2])
	quit(0 if matched.size()==2 and _fails==0 else 5)
