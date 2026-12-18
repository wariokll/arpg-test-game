extends "./ward_v1_trial.gd"
## Live enabled Host and real viewport input; no synthetic snapshots or renderer capture.

func box(rect:Rect2)->Array:
	return [rect.position.x,rect.position.y,rect.size.x,rect.size.y]

func label_spec(label:Label)->Dictionary:
	if not is_instance_valid(label):return {}
	var g:=label.get_global_rect()
	var need:=label.get_combined_minimum_size()
	return {"text":label.text,"rect":box(g),"min":[need.x,need.y],
		"font":label.get_theme_font_size("font_size"),"focus":label.focus_mode,"mouse":label.mouse_filter}

func sha(value:Variant)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(value))
	return h.finish().hex_encode()

func record(duel:Control)->Dictionary:
	var ticket:Dictionary=host.session.challenge_ticket()
	var done:Dictionary=host.session.resume_battle(ticket)
	var arena:Control=duel.arena
	var in_window:=Rect2(Vector2.ZERO,root.get_visible_rect().size)
	var play:=arena.get_global_rect()
	var hint:Label=duel.instruction
	var status:=duel.find_child("EarnedWardStatus",true,false) as Label
	var pointer:=Vector2(186,-67)
	var hero:=Vector2(duel.snapshot.x,duel.snapshot.y)
	var selected:bool=arena._reduced_effects
	arena.set_reduced_effects(false)
	var normal_sha:=sha(arena.art_commands())
	arena.set_reduced_effects(true)
	var reduced_sha:=sha(arena.art_commands())
	arena.set_reduced_effects(selected)
	if not check(done.ok and done.state==duel.snapshot and done.frames.size()==duel.snapshot.tick
			and (done.frames.is_empty() or done.frames.back()==duel.last_frame)
			and in_window.encloses(play) and in_window.encloses(hint.get_global_rect())
			and not play.intersects(hint.get_global_rect()) and hint.get_combined_minimum_size().x<=hint.size.x
			and arena.pointer_world_at(arena.project_at(pointer,hero),hero).distance_to(pointer)<0.001,
			"accepted footer/no clipping and exact input projection"):return {}
	if is_instance_valid(status):
		var r:=status.get_global_rect()
		if not check(in_window.encloses(r) and not play.intersects(r)
				and not r.intersects(hint.get_global_rect()) and r.position.y==hint.get_global_rect().position.y
				and status.get_combined_minimum_size().x<=r.size.x and status.get_combined_minimum_size().y<=r.size.y
				and status.focus_mode==Control.FOCUS_NONE and status.mouse_filter==Control.MOUSE_FILTER_IGNORE,
				"separate readable ward label in same dock row, no focus capture"):return {}
	return {"state":done.state,"events":duel.last_events.duplicate(true),"frame":duel.last_frame.duplicate(),
		"tape":Co.A.digest(done.frames),"ticket":ticket,"art":normal_sha,"reduced_art":reduced_sha,"rect":box(play),
		"bottom":box(duel.hud.bottom_panel.get_global_rect()),"threat":sha(arena.threat_view()),
		"hint":label_spec(hint),"ward":label_spec(status),"pad":duel.hud.pad_mode}

func mouse_mode(duel:Control)->void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_RIGHT
	e.pressed=true
	e.position=duel.arena.get_global_rect().get_center()
	e.global_position=e.position
	root.push_input(e,true)

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3:quit(2);return
	root.gui_disable_input=false
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600) if args[2]=="800" else Vector2i(1024,720)
	fixture_root=args[0]
	if args[1]=="prepare":
		var seed:=await begin_test("scope_a",true)
		if seed.is_empty() or failures>0:quit(1);return
		print("WARD FOOTER PREPARED ",seed)
		discard_host()
		quit(0)
		return
	if args[1] not in ["early","late","latepad"]:quit(2);return
	host=spawn_at(fixture_root)
	await process_frame
	var ticket:Dictionary=host.session.challenge_ticket()
	if not ticket.has(Ward.TICKET_KEY):quit(1);return
	press("fight")
	var duel:Control=host.active_duel
	if not is_instance_valid(duel):quit(1);return
	duel.set_physics_process(false)
	await process_frame
	await process_frame
	var rows:Dictionary={}
	for i:int in range(83):
		if i==(1 if args[1]=="early" else 35):physical(Ward.OPCODE,args[1]!="late")
		if i==54 and args[1]=="early":mouse_mode(duel)
		if not tick_to(duel,i):quit(1);return
		if i not in [0,1,5,34,35,39,51,52,53,54,81,82]:continue
		await process_frame
		var data:=record(duel)
		if data.is_empty():quit(1);return
		rows[str(i)]=data
	var f:=FileAccess.open(fixture_root.path_join("footer.json"),FileAccess.WRITE)
	if not f:quit(1);return
	f.store_string(JSON.stringify({"size":[root.size.x,root.size.y],"checks":checks,"rows":rows},"",true,true))
	f.close()
	print("WARD FOOTER ",args[1],"/",args[2]," checks=",checks," failures=",failures)
	discard_host()
	quit(int(failures!=0))
