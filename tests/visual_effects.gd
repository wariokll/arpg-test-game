extends "./hub_route.gd"
const Host:=preload("res://ui/expedition_host/host.gd")
const Duel:=preload("res://ui/duel/duel.tscn")
const F:=preload("res://art/quarry/footprint.gd")

func art_frame(s: Dictionary, style: String, at: int) -> Dictionary:
	var z:=Combat.hazard(s)
	var f:={"tick":s.tick+1,"actor_id":Combat.PLAYER,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}
	if at==2:f.action_bits=Combat.DASH
	elif at==0:f.action_bits=Combat.LIGHT # Genuine miss while still outside reach.
	elif style=="counter":
		if s.phase=="warning" and f.tick==z.from_tick:f.action_bits=Combat.GUARD
		elif f.tick < s.riposte_until:
			f.aim_x=signi(s.enemy_x-s.x)
			f.aim_y=signi(s.enemy_y-s.y)
			if f.aim_x==0 and f.aim_y==0:f.aim_x=1
			f.action_bits=Combat.LIGHT
	return f

func _run():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):quit(2);return
	path=args[0]
	root.content_scale_size=Vector2i.ZERO;root.size=Vector2i(800,600)
	var host:=Host.new()
	host.data_dir_override=path
	root.add_child(host);await settle()
	hub=host.desk
	var start:=digest_dir(path)
	var camp_state: Dictionary=host.session.view()
	expect(hub._buttons.visual_effects.text.contains("обычно"),"default normal is visible before a battle")
	for i in range(hub._order.size()):
		if focus_id()=="visual_effects": break
		pad(JOY_BUTTON_DPAD_DOWN)
		await settle()
	if focus_id()!="visual_effects":
		printerr("FAIL: camp setting is unreachable by actual controller navigation")
		quit(1)
		return
	expect(true,"camp setting is reachable by actual controller navigation")
	pad(JOY_BUTTON_A)
	expect(host.visual_effects.reduced and hub._buttons.visual_effects.text.contains("меньше"),"camp toggle applies on A")
	expect(digest_dir(path)==start and host.session.view()==camp_state,"camp toggle does not read or write authority")
	await settle();click("launch");await settle()
	var choose: Dictionary=host.session.view()
	click("room_"+str(choose.choices[0].id));await settle();click("fight")
	var d: Control=host.active_duel
	if not is_instance_valid(d):printerr("no active duel");quit(1);return
	d.set_physics_process(false)
	expect(d.arena._reduced_effects,"arena inherits option before its first draw")
	var before: Dictionary=d.snapshot.duplicate(true)
	var prefix:=digest_dir(path)
	var ticket: Dictionary=host.session.challenge_ticket().duplicate(true)
	pad(JOY_BUTTON_BACK);await settle()
	if not host._paused:printerr("no pause");quit(1);return
	expect(root.gui_get_focus_owner()==host._pause_panel.resume_button,"resume focus is the safe default")
	pad(JOY_BUTTON_DPAD_DOWN)
	expect(root.gui_get_focus_owner()==host._pause_panel.effects_button,"pad focus reaches setting")
	pad(JOY_BUTTON_A);await settle()
	expect(host._paused and not d.arena._reduced_effects and host._pause_panel.effects_button.text.contains("обычно"),"A changes the focused setting without resuming")
	expect(d.snapshot==before and digest_dir(path)==prefix and host.session.challenge_ticket()==ticket,"no tick, no changed ticket, exact gameplay files")
	pad(JOY_BUTTON_DPAD_UP);pad(JOY_BUTTON_A);await settle()
	expect(not host._paused and host.active_duel==d,"A on Resume keeps same duel")
	d.set_physics_process(false)
	host.queue_free();await settle()

	var v: Control=Duel.instantiate()
	root.add_child(v)
	v.set_physics_process(false)
	var clone: Control=Duel.instantiate()
	root.add_child(clone)
	clone.set_physics_process(false)
	await settle()
	var lowered: Control=v.arena
	var standard: Control=clone.arena
	lowered.set_reduced_effects(true)
	expect(standard.art_commands()==lowered.art_commands(),"no encounter is repainted when no effect is present")
	var records:=[]
	var types:={}
	var threats:={}
	var misses:=0
	var tracked_expiry:=0
	var shrunk_travel:=false
	for spec in [["counter","quarry_boss"],["none","fixture"]]:
		var s:=Combat.initial_state("counter",spec[1])
		standard.observe_snapshot(s,[])
		lowered.observe_snapshot(s,[])
		var peak:=false
		for i in 550:
			var r:=Combat.step(s,art_frame(s,spec[0],i))
			if not r.ok:break
			s=r.state
			lowered.observe_snapshot(s,r.events)
			standard.observe_snapshot(s,r.events)
			var dust: Array=standard._travel_ops(standard.screen_point(Vector2(s.x,s.y)))
			if not dust.is_empty():
				shrunk_travel = shrunk_travel or lowered._travel_ops(lowered.screen_point(Vector2(s.x,s.y))).is_empty()
			var std: Array=standard._impact_ops()
			var quiet: Array=lowered._impact_ops()
			var damage:=false
			var miss:=false
			for ev: Dictionary in r.events:
				if ev.kind=="miss":miss=true
				if ev.kind=="damage":damage=true
			if miss and quiet.is_empty():misses+=1
			if damage and not quiet.is_empty():
				peak=true
				var valid:=true
				for o: Dictionary in quiet:
					types[o.quiet_impact]=true
					valid = valid and o.type=="line" and o.color.a==1.0 and o.points.size() in [2,3]
				expect(valid and std.size()*4==quiet.size(),"actual damage still has a non-color shape without any flashing sprite")
				expect(quiet.front().points!=quiet[2].points,"paired marks have two distinct segments")
				records.append(s.tick)
			if peak and not records.is_empty() and s.tick==int(records.back())+9:
				tracked_expiry+=1
				expect(quiet.is_empty(),"quiet shape ends on same canonical impact expiry")
			var frame: Dictionary=standard.threat_view()
			if not frame.is_empty():
				var id: String=frame.mode+":"+str(frame.zone.shape)
				expect(frame==lowered.threat_view(),"same exact threat shape, window, layout and tick "+id)
				if not threats.has(id):
					threats[id]=true
					var points: PackedVector2Array=frame.outline.duplicate();points.remove_at(points.size()-1)
					var tell:=F.commands(points,F.Phase.WINDUP if frame.mode=="warning" else F.Phase.ACTIVE)
					var ops: Array=lowered.art_commands()
					for mark: Dictionary in tell: expect(ops.has(mark),"checker/hatch/rim/fill command remains identical "+id)
					expect(standard._lunge_marker(frame.zone)==lowered._lunge_marker(frame.zone),"directional cue unchanged")
			if s.outcome!="running":break
	expect(shrunk_travel,"decorative dash streak is removed, pose unchanged")
	expect(types.has("hit") and types.has("hurt") and misses>0 and tracked_expiry>0,"positive and negative impact routes tested")
	expect(threats.has("warning:disk") and threats.has("active:disk") and threats.has("warning:strip") and threats.has("active:strip"),"round and stripe warnings/live are exercised")
	v.queue_free();clone.queue_free();await settle()
	print("VISUAL EFFECTS checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
