extends "./default_beacon_plate.gd"
const World:=preload("res://core/world/expedition_graph.gd")
var which:=""
var want_new:=false
var frames:Array=[]
var bounds:Array=[]
var visual_count:=0

func _capture()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=5 or argv[1] not in ["gallery","gantry","floodgate"] or argv[2] not in ["800","1280"] \
			or argv[3] not in ["normal","reduced"] or argv[4] not in ["old","new"]:
		quit(2); return
	folder=argv[0]
	which=argv[1]
	want_new=argv[4]=="new"
	var save:=folder.path_join("save")
	if not DirAccess.dir_exists_absolute(folder) or DirAccess.dir_exists_absolute(save) \
			or DirAccess.make_dir_absolute(save)!=OK:
		quit(2); return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1280,720) if argv[2]=="1280" else Vector2i(800,600)
	_pad=argv[2]=="1280"
	host=DefaultMain.instantiate()
	host.data_dir_override=save
	root.add_child(host)
	await settle()
	if argv[3]=="reduced": host.visual_effects.toggle()
	var run:="gallery-inlay-verification-"+which
	var seed:=-1
	for n:int in range(32):
		var graph:=World.for_run(run,n)
		if which in graph.nodes.landing.next:
			seed=n; break
	var made:Dictionary=host.session.dispatch({"kind":"launch","run_id":run,"seed":seed,
		"archetype":"counter","selection":{},"insured":""})
	if not made.ok: quit(3); return
	host.desk.refresh()
	if not activate("room_"+which) or not activate("fight"): quit(3); return
	var duel:Control=host.active_duel
	if not is_instance_valid(duel) or not host._ticket.get("node")==which or host._ticket.get("encounter")!="fixture":
		quit(3); return
	duel.set_physics_process(false)
	await settle()
	_sample_arena("gallery-00",duel.arena)
	var observed:Dictionary={}
	for i:int in range(420):
		if not is_instance_valid(host.active_duel): break
		var b:Dictionary=duel.snapshot
		var zone:Dictionary=duel.C.hazard(b)
		var guard:=InputEventKey.new()
		guard.physical_keycode=KEY_Q
		guard.pressed=b.phase=="warning" and b.tick+1==zone.from_tick
		duel.route_event(guard)
		var attack:=InputEventMouseButton.new()
		attack.button_index=MOUSE_BUTTON_LEFT
		attack.pressed=b.tick+1<b.riposte_until
		attack.position=duel.arena.get_global_transform_with_canvas()*duel.arena.screen_point(Vector2(b.enemy_x,b.enemy_y))
		duel.route_event(attack)
		if duel.advance_seconds(duel.DT)!=1: quit(4); return
		var state:Dictionary=duel.snapshot
		var ops:Array=duel.arena.art_commands()
		var without:=[]
		var count:=0
		for op:Dictionary in ops:
			if op.get("key") in ["set_furnace","set_gallery_inlay"]:
				var expected:="set_gallery_inlay" if want_new and which=="gallery" else "set_furnace"
				expect(op.key==expected and op.rect.size==Vector2(140,112) and op.color==Color.WHITE,
					"only agreed static gallery slot")
				count+=1
				var scrub:=op.duplicate()
				scrub.key="fixed_prop"
				without.append(scrub)
			else:
				without.append(op)
		expect(count<=1,"same fixed static prop at most once")
		frames.append({"tick":state.tick,"combat":var_to_str(state).sha256_text(),
			"scene":var_to_str(without).sha256_text(),"cue":var_to_str(duel.arena.threat_view()).sha256_text()})
		if state.phase in ["warning","active"] and state.outcome=="running" and not observed.has(state.phase):
			observed[state.phase]=true
			_sample_arena("gallery-"+state.phase,duel.arena)
	var end:Dictionary=host.session.view()
	expect(end.phase=="choose" and end.last_battle=="victory" and observed.size()==2 and frames.size()>40,"real fought route reaches next room")
	var f:=FileAccess.open(folder.path_join("gallery.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"frames":frames,"bounds":bounds,"end":var_to_str(end).sha256_text(),
		"room":which,"scenes":str(visual_count)}))
	f.close()
	print("GALLERY INLAY ordinary ",which," ",argv[2],"/",argv[3]," frames=",frames.size()," checks=",_checks," fails=",_fails)
	quit(1 if _fails else 0)

func _sample_arena(id:String,arena:Control)->void:
	var found:=[]
	for op:Dictionary in arena.art_commands():
		if op.get("key") in ["set_furnace","set_gallery_inlay"]:
			found.append(geom(op.rect))
	bounds.append(found)
	snap(id,host,arena)
	visual_count+=1
