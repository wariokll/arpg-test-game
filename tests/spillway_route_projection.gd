extends "./host_expedition.gd"
const RouteProjection:=preload("res://training/spillway_probe/route_projection.gd")
const DuelScene:=preload("res://ui/duel/duel.tscn")
const StoredBattle:=preload("res://core/expedition/battle_progress.gd")

func bytes_at(dir:String)->Dictionary:
	var out:={}
	for f:String in DirAccess.get_files_at(dir):out[f]=FileAccess.get_sha256(dir.path_join(f))
	for d:String in DirAccess.get_directories_at(dir):out[d+"/"]=bytes_at(dir.path_join(d))
	return out

func physical(style:String,n:int)->Array:
	var fs:=[]
	for t:int in range(1,n+1):
		var move:=Vector2i.ZERO
		if style=="dash" or (style=="center" and t<=20):move=Vector2i.RIGHT
		elif style=="shore":move=Vector2i.DOWN if t<6 else (Vector2i.RIGHT if t<53 else Vector2i.UP)
		var aim:=move if move!=Vector2i.ZERO else Vector2i.RIGHT
		fs.append({"tick":t,"actor_id":C.PLAYER,"move_x":move.x,"move_y":move.y,"aim_x":aim.x,"aim_y":aim.y,"action_bits":C.DASH if style=="dash" and t==24 else 0})
	return fs

func proof(dir:String)->bool:
	root.size=Vector2i(960,640)
	host=spawn_at(dir)
	await process_frame
	if not check(is_instance_valid(host.desk),"fresh stock Host"):return false
	var start:Dictionary=host.session.dispatch({"kind":"launch","run_id":"spillway_readonly_1","seed":5,"archetype":"counter","selection":{},"insured":""})
	if not check(start.get("ok",false),"fixed launch admitted: "+str(start.get("error",""))):return false
	var ingress: Array=start.choices.map(func(v):return v.id)
	if not check(start.phase=="choose" and start.run_id=="spillway_readonly_1" and start.seed==5 and start.node=="landing" and ingress==["gallery","floodgate"],"known ordered ingress: "+str(ingress)):return false
	host.desk.refresh()
	press("room_floodgate")
	if not check(host.session.challenge_ticket().get("node")=="floodgate","Floodgate opened by its actual button ID"):return false
	if not await fight_desk("fixture"):return false
	press("room_beacon")
	var beacon:Dictionary=host.session.view()
	if not check(beacon.phase=="offer" and beacon.offers.size()==2,"genuine landmark offers"):return false
	press("item_"+str(beacon.offers[0].instance_id))
	press("accept")
	var secured: Dictionary=host.session.view()
	var onward: Array=secured.choices.map(func(v):return v.id)
	if not check(secured.phase=="choose" and secured.node=="beacon" and onward==["lift","spillway","gate"] and host.desk._buttons.has("room_spillway") and secured.owned.has(beacon.offers[0].instance_id),"genuine offered branch in order: "+str(onward)):return false
	check(RouteProjection.observe(RouteProjection.MODE,host.session._state).is_empty(),"before enter no projection")
	press("room_spillway")
	var ticket:Dictionary=host.session.challenge_ticket()
	if not check(ticket.get("node")=="spillway" and ticket.get("encounter")=="fixture","stock uses ordinary battle"):return false
	var before:=bytes_at(dir)
	root.remove_child(host)
	host.free()
	host=spawn_at(dir)
	await process_frame
	if not check(is_instance_valid(host.desk) and host.session.challenge_ticket()==ticket and bytes_at(dir)==before,"cold opened identical stock ticket"):return false
	var old:Dictionary=host.session.view()
	var old_seq:int=host.session._route_seq
	if not check(old.phase=="battle" and not old.battle_resumable,"only enter, not battle_open"):return false
	var folded:Dictionary=host.session._state.duplicate(true)
	var obs:=RouteProjection.observe(RouteProjection.MODE,folded)
	if not check(not obs.is_empty() and not obs.authoritative and obs.source=={"run":ticket.run_id,"legacy_challenge":ticket.challenge,"origin":ticket.origin} and obs.exit=="breach","detached projection bound to old route observation"):return false
	check(obs.arena.tick==0 and obs.arena.water.phase=="warning" and obs.arena.water.zone.half_x==264 and obs.arena.water.zone.half_y==96 and obs.arena.water.zone.from_tick==25,"initial water geometry")
	for spec in [["dash",39,"crossed",12],["shore",56,"crossed",12],["center",61,"death",0],["idle",61,"incomplete",12],["dash",38,"incomplete",12]]:
		var r:=RouteProjection.project(RouteProjection.MODE,folded,{"source":obs.source,"frames":physical(spec[0],spec[1])})
		check(r.get("ok",false) and r.tick==spec[1] and r.result==spec[2] and r.view.hp==spec[3],"playback "+str(spec))
	var other:Dictionary=obs.source.duplicate(true)
	other.legacy_challenge="a".repeat(64)
	check(RouteProjection.project(RouteProjection.MODE,folded,{"source":other,"frames":physical("dash",39)}).get("error")=="projection_context","correlation mismatch")
	check(RouteProjection.observe("unknown",folded).is_empty() and RouteProjection.observe(RouteProjection.MODE,ticket).is_empty() and RouteProjection.observe(RouteProjection.MODE,old).is_empty(),"no public view or ticket promotion")
	var suffix:=RouteProjection.project(RouteProjection.MODE,folded,{"source":obs.source,"frames":physical("dash",40)})
	check(suffix=={"ok":false,"error":"post_terminal","tick":40,"trace":[]},"legal physical t40 after crossing leaks no partial path")
	var illegal:=physical("dash",1)
	illegal[0].action_bits=C.LIGHT
	check(RouteProjection.project(RouteProjection.MODE,folded,{"source":obs.source,"frames":illegal}).get("error")=="only_transit_controls","stock strike rejected by projection")
	var duel:Control=DuelScene.instantiate()
	check(not duel.begin_challenge(obs) and not host.session.resume_battle(obs).ok and not host.session.dispatch(obs).ok,"live consumers refuse diagnostic")
	duel.free()
	obs.arena.water.zone.half_x=1
	obs.source.run="wrong"
	var again:=RouteProjection.observe(RouteProjection.MODE,folded)
	check(again.arena.water.zone.half_x==264 and host.session.challenge_ticket()==ticket and bytes_at(dir)==before,"no writes or exposed aliases")
	if not await fight_desk("fixture"):return false
	var done:Dictionary=host.session.view()
	if not check(done.phase=="choose" and done.choices.map(func(w):return w.id)==["breach"] and done.owned==old.owned and done.pending==old.pending and done.wear==old.wear and done.contract_wins==old.contract_wins and host.session._route_seq==old_seq+2,"genuine old settlement, no loot, same successor"):return false
	var opened: Variant=bytes_to_var(FileAccess.get_file_as_bytes(dir.path_join("%06d.event"%(old_seq+1))))
	var ev: Variant=bytes_to_var(FileAccess.get_file_as_bytes(dir.path_join("%06d.event"%(old_seq+2))))
	var expected_open: Dictionary={"kind":"battle_open","run_id":ticket.run_id,"node":"spillway","challenge":ticket.challenge}
	if not check(opened is Dictionary and opened.data.command==expected_open and ev is Dictionary and ev.data.prev==opened.digest and ev.data.command.kind=="battle" and ev.data.command.run_id==ticket.run_id and ev.data.command.node=="spillway" and ev.data.command.challenge==ticket.challenge,"one linked open and settlement retain the issued old challenge"):return false
	var frames:Array=ev.data.command.frames
	var seen:={}
	for i:int in range(frames.size()):
		var f:Dictionary=frames[i]
		if not check(f.tick==i+1 and f.move_x==0 and f.move_y==0 and f.action_bits in [0,C.GUARD,C.LIGHT],"legacy stationary frame"):return false
		seen[f.action_bits]=true
	var persisted:=StoredBattle.read(DirAccess.open(dir),ticket)
	var raw:=FileAccess.get_file_as_bytes(dir.path_join("battle_progress").path_join(ticket.challenge+".frames"))
	return check(seen.has(C.GUARD) and seen.has(C.LIGHT) and persisted.get("ok",false) and persisted.frames==frames and persisted.state.outcome=="victory" and raw.size()==StoredBattle.ROW*frames.size(),"stationary accepted legacy WAL and reachable victory read back")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not args[0].is_absolute_path() or not args[0].get_file().begins_with("arpg-spillway-route.") or args[0]!=OS.get_environment("ARPG_SPILLWAY_ROUTE_ROOT") or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty() or not DirAccess.get_directories_at(args[0]).is_empty():
		quit(2)
		return
	var ok:=await proof(args[0])
	print("SPILLWAY ROUTE PROJECTION checks=%d failures=%d"%[checks,failures])
	quit(0 if ok and failures==0 else 1)
