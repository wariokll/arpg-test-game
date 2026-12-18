extends "./earned_trail_v1_trial.gd"
func recorded_notice(duel:Control)->String:
	var l:=duel.find_child("EarnedTrailStatus",true,false) as Label
	return l.text if l!=null else ""

func failed_warning(phase:String)->bool:
	var partial:=phase=="battle_partial"
	var path:=await prepare_lens(phase)
	if path.is_empty():return false
	var d:Control=host.active_duel
	var t:Dictionary=host.session.challenge_ticket()
	press_trail(true)
	if not check(d.advance_seconds(d.DT)==1 and tick_to(d,33),"real paid marker followed by 33 accepted frames"):return false
	var before:Dictionary=d.snapshot.duplicate(true)
	var raw:=FileAccess.get_file_as_bytes(wal(path,t))
	var route:=host.session._route_seq as int
	var route_tip:=FileAccess.get_file_as_bytes(path.path_join("%06d.tip"%route))
	host.session._phase_for_test=func(p:String,_f:String)->bool:return p==phase
	if not check(d.advance_seconds(2*d.DT)==0 and d.snapshot==before and not is_instance_valid(host.active_duel)
		and not recorded_notice(d).contains("Цель переведена"),"no unacknowledged effect was published before actual Host exit"):return false
	var interrupted:=FileAccess.get_file_as_bytes(wal(path,t))
	if not check(raw.size()==33*46 and interrupted.size()==raw.size()+(14 if partial else 46)
		and interrupted.slice(0,raw.size())==raw and FileAccess.get_file_as_bytes(path.path_join("%06d.tip"%route))==route_tip,
		"only known torn/full tail; route tip and accepted prefix bytes unchanged"):return false
	discard_host()
	host=spawn_at(path)
	await process_frame
	press("fight")
	d=host.active_duel
	if not check(is_instance_valid(d),"cold Host can reopen actual accepted prefix"):return false
	d.set_physics_process(false)
	var cold_tick:=33 if partial else 34
	if not check(d.snapshot.tick==cold_tick and not recorded_notice(d).contains("Цель переведена"),
		"cold state does not invent a just-now event"):return false
	if partial:
		if not check(d.snapshot==before and d.advance_seconds(2*d.DT)==2 and d.snapshot.tick==35
			and on_screen(d,216) and recorded_notice(d).contains("Цель переведена"),
			"torn tail replaced; only successful batch t34→35 shows its real redirect"):return false
	else:
		if not check(on_screen(d,216) and d.advance_seconds(d.DT)==1 and d.snapshot.tick==35
			and not recorded_notice(d).contains("Цель переведена"),
			"durable full row restores aimed warning without replaying transient notice"):return false
	var read:Dictionary=host.session.resume_battle(t)
	if not check(read.ok and read.state==d.snapshot and read.frames.size()==35
		and FileAccess.get_file_as_bytes(wal(path,t)).size()==35*46,"shared WAL and visible render agree exactly after recovery"):return false
	print("TRAIL FOOTER FAULT ",phase," cold=",cold_tick," resumed=35 target=216")
	discard_host()
	return true

func _run()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=1 or not DirAccess.dir_exists_absolute(argv[0]):quit(2);return
	fixture_root=argv[0]
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	for phase:String in ["battle_partial","battle_flushed"]:
		if not await failed_warning(phase):quit(1);return
	print("TRAIL FOOTER FAULTS checks=",checks," failures=",failures)
	quit(int(failures!=0))
