extends "./earned_trail_v1_trial.gd"
var captures:Dictionary={}
func sample(d:Control)->void:
	var t:int=d.snapshot.tick
	for reduced:bool in [false,true]:
		d.arena.set_reduced_effects(reduced)
		var art:Array=d.arena.art_commands()
		var base:Array=[]
		var shapes:Array=[]
		for op:Dictionary in art:
			if op.has("live_trail_tucked_sole"):
				shapes.append([op.live_trail_tucked_sole,op.points.size()])
			elif op.type=="live_trail_study_glyph":
				shapes.append([-1,op.src])
			else:
				base.append(op)
		var key:="%s-%02d-%s"%["early" if captures.get("lane","early")=="early" else "late",t,"reduced" if reduced else "normal"]
		captures[key]={"base_sha":Co.A.digest(base),"render_sha":Co.A.digest(art),"snapshot_sha":Co.A.digest(d.snapshot),
			"events_sha":Co.A.digest(d.last_events),"frames_sha":Co.A.digest(d._frames),"shapes":str(shapes),"count":shapes.size(),
			"enemy_key":d.arena._actor_ops(d.arena.screen_point(Vector2(d.snapshot.enemy_x,d.snapshot.enemy_y)),true)[0].get("key",""),
			"hazard_sha":Co.A.digest(d.arena.threat_view()),"arena":str(d.arena.get_global_rect())}
	d.arena.set_reduced_effects(false)

func _run()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=1 or not DirAccess.dir_exists_absolute(argv[0]):quit(2);return
	fixture_root=argv[0]
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	for lane:String in ["early","late"]:
		captures["lane"]=lane
		var witness:=await prepare_lens("soles_"+lane)
		if witness.is_empty():quit(1);return
		var duel:Control=host.active_duel
		if lane=="early":
			press_trail(true)
			check(tick_to(duel,1),"synthetic accepted early RB")
			for i in [7,10,20,21,22,23,24,25,26,27,30,31,33]:
				check(tick_to(duel,i),"actual accepted early timeline")
				sample(duel)
			var before:=Co.A.digest(duel.arena.art_commands())
			host.session._phase_for_test=func(p:String,_name:String)->bool:return p=="battle_partial"
			check(duel.advance_seconds(duel.DT)==0 and duel.snapshot.tick==33 and before==Co.A.digest(duel.arena.art_commands()),
				"actual refused t34 leaves t33 art commands identical")
			discard_host()
			host=spawn_at(witness)
			await process_frame
			press("fight")
			duel=host.active_duel
			duel.set_physics_process(false)
			await process_frame
			check(tick_to(duel,34) and on_screen(duel,216),"cold t33 then real accepted redirect")
			sample(duel)
			check(tick_to(duel,52),"actual early contact")
			sample(duel)
		else:
			check(tick_to(duel,34),"actual old locked warning")
			press_trail(false)
			check(tick_to(duel,35) and on_screen(duel,0),"actual late marker does not change warning")
			sample(duel)
			check(tick_to(duel,52) and duel.snapshot.hp==6,"actual late contact")
			sample(duel)
		discard_host()
	captures.erase("lane")
	var f:=FileAccess.open(fixture_root.path_join("results.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(captures," "))
	print("TRAIL SOLES ACTUAL captures=",captures.size()," checks=",checks," failures=",failures)
	quit(int(failures!=0))
