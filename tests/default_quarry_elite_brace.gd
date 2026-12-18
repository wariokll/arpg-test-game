extends "./default_beacon_plate.gd"
var elite_trace:Array=[]
var eligible:=0
var author:=false
var reduced_mode:=false
var sampled:Dictionary={}
var once:=false

func _capture()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=4 or argv[1] not in ["800","1280"] or argv[2] not in ["normal","reduced"] or argv[3] not in ["old","new"]:
		quit(2); return
	folder=argv[0]
	var save:=folder.path_join("save")
	if DirAccess.make_dir_absolute(save)!=OK: quit(2); return
	author=argv[3]=="new"
	reduced_mode=argv[2]=="reduced"
	_new_plate=true
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1280,720) if argv[1]=="1280" else Vector2i(800,600)
	_pad=argv[1]=="1280"
	host=DefaultMain.instantiate()
	host.data_dir_override=save
	root.add_child(host)
	await settle()
	if reduced_mode: host.visual_effects.toggle()
	var issued:Dictionary=host.session.dispatch({"kind":"launch","run_id":"old-cue-pending","seed":6,
		"archetype":"counter","selection":{},"insured":""})
	if not issued.ok: quit(3); return
	host.desk.refresh()
	var room:Dictionary=host.session.view().choices[0]
	if not activate("room_"+str(room.id)) or not activate("fight") or not await _played() \
			or not activate("room_beacon"):
		quit(3); return
	var treasure:Dictionary=host.session.view().offers[1]
	if not activate("item_"+treasure.instance_id) or not activate("accept") \
			or not activate("room_gate") or not activate("fight"): quit(3); return
	var duel:Control=host.active_duel
	if not is_instance_valid(duel) or host._ticket.get("node")!="gate" or duel.snapshot.get("encounter")!="quarry_elite":
		quit(3); return
	duel.set_physics_process(false)
	await settle()
	for i:int in range(430):
		if not is_instance_valid(host.active_duel): break
		var b:Dictionary=duel.snapshot
		var zone:Dictionary=duel.C.hazard(b)
		var shield:=InputEventKey.new()
		shield.physical_keycode=KEY_Q
		shield.pressed=b.phase=="warning" and b.tick+1==zone.from_tick
		duel.route_event(shield)
		var hit:=InputEventMouseButton.new()
		hit.button_index=MOUSE_BUTTON_LEFT
		hit.pressed=b.tick+1<b.riposte_until or (zone.is_empty() and b.phase=="recover")
		hit.position=duel.arena.get_global_transform_with_canvas()*duel.arena.screen_point(Vector2(b.enemy_x,b.enemy_y))
		duel.route_event(hit)
		if duel.advance_seconds(duel.DT)!=1: quit(4); return
		var observed:Dictionary=duel.snapshot
		var danger:Dictionary=duel.C.hazard(observed)
		var remaining:=int(danger.get("from_tick",0))-int(observed.tick)
		var relevant:bool=observed.phase=="warning" and danger.get("shape")=="strip" and not danger.get("behavior")=="lunge" \
			and remaining>=1 and remaining<=8 and observed.outcome=="running"
		var count:=0
		var actor_rect:=Rect2()
		var ops:Array=[]
		for op:Dictionary in duel.arena.art_commands():
			if op.get("key") in ["elite_windup","elite_crosscut_brace"]:
				var clone:=op.duplicate()
				clone.key="elite_safe_windup_position"
				ops.append(clone)
				if op.key=="elite_crosscut_brace": count+=1
				actor_rect=op.rect
			else:
				ops.append(op)
		expect(count==(1 if relevant and author and not reduced_mode else 0),"only final eight accepted wind-up ticks")
		elite_trace.append({"tick":str(observed.tick),"state":var_to_str(observed).sha256_text(),
			"scene":var_to_str(ops).sha256_text(),"cue":var_to_str(duel.arena.threat_view()).sha256_text()})
		if relevant:
			eligible+=1
			if remaining in [8,4,1]:
				sampled[str(observed.tick)]={"box":geom(actor_rect),"phase":observed.phase}
				snap("elite-"+str(observed.tick),host,duel.arena)
				if remaining==4 and not once:
					once=true
					var saved_pose:Array=duel.arena.art_commands().duplicate(true)
					host._toggle_pause()
					await settle()
					expect(duel.snapshot==observed,"paused without adding attack time")
					host._toggle_pause()
					duel.set_physics_process(false)
					expect(duel.snapshot==observed and duel.arena.art_commands()==saved_pose,"same pose/tick after pause")
		elif observed.tick in [115,139] and observed.outcome=="running":
			sampled[str(observed.tick)]={"box":[],"phase":observed.phase}
			snap("elite-"+str(observed.tick),host,duel.arena)
	var end:Dictionary=host.session.view()
	expect(end.phase=="choose" and end.last_battle=="victory" and eligible>=8 and once,"actual ordinary elite victory after captured brace")
	var f:=FileAccess.open(folder.path_join("elite.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"trace":elite_trace,"eligible":str(eligible),"samples":sampled,"end":var_to_str(end).sha256_text()}))
	f.close()
	print("ELITE BRACE ",argv[1]," ",argv[2]," frames=",elite_trace.size()," eligible=",eligible," failures=",_fails)
	quit(1 if _fails else 0)
