extends "./quarry_holdout_runner.gd"
const ScreenPolicy = preload("./quarry_visible_policy.gd")
const S = preload("res://core/combat/signature_rules.gd")
var measured:Dictionary={}

func snap16(v:int) -> int:
	return 16*roundi(float(v)/16.0)

func projected(s:Dictionary) -> Dictionary:
	var xy:=Vector2i(snap16(s.x),snap16(s.y))
	var z:=C.hazard(s)
	var marker:={}
	if not z.is_empty():
		var p:=Vector2i(xy.x-snap16(z.x),xy.y-snap16(z.y))
		var away:=Vector2i(0,signi(p.y) if p.y!=0 else 1)
		if z.shape=="strip" and z.half_x<z.half_y:
			away=Vector2i(signi(p.x) if p.x!=0 else -1,0)
		marker={"shape":z.shape,"on_marker":C.contains(z,xy.x,xy.y),"away":away}
	var pose:String={"warning":"telegraph","active":"strike","approach":"approach","recover":"recover","relocate":"relocate"}[s.phase]
	return {"frame":s.tick,"pose":pose,"enemy":Vector2i(snap16(s.enemy_x),snap16(s.enemy_y))-xy,
		"warning_tenths":ceili(float(z.from_tick-s.tick)/6.0) if pose=="telegraph" else 0,
		"warning_zone":marker,"reply_shown":s.outcome=="running" and s.tick+1<s.riposte_until,
		"mine_shown":s.mine_placed>=0,"active":s.outcome=="running"}

func plain_frame(t:int,action:int=0,aim:Vector2i=Vector2i(1,0)) -> Dictionary:
	return {"tick":t,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":aim.x,"aim_y":aim.y,"action_bits":action}

func trace_damage(res:Dictionary,skill:String) -> int:
	var hp:=0
	for tick in res.trace:
		for e in tick.events:
			if e.kind=="damage" and e.target==C.ENEMY and e.skill_id==skill: hp+=e.amount
	return hp

func exact_geometry_negative() -> bool:
	# Same unchanged paired Core controls as the earlier prefix benchmark; no RNG/seed and no new training knobs.
	for tier in [0,1]:
		var f:=[]
		var initial:=C.initial_state("counter","quarry_boss",tier)
		var s:=initial
		while s.riposte_until==0 and s.tick<C.MAX_TICK and s.outcome=="running":
			var tick:int=s.tick+1
			var guard:=C.GUARD if s.phase=="warning" and tick==C.hazard(s).from_tick else 0
			var move:=plain_frame(tick,guard)
			f.append(move)
			var r:=C.step(s,move)
			if not r.ok: return false
			s=r.state
		if not expect(s.riposte_until>0,"real parry for side-negative"): return false
		f.append(plain_frame(s.tick+1,C.LIGHT,Vector2i(0,1)))
		var sideneutral:=C.replay("counter",f,"quarry_boss",tier)
		var sideprofile:=C.replay("counter",f,"quarry_boss",tier,[S.COUNTER])
		var line:=[]
		for t in range(1,53):
			line.append(plain_frame(t,C.PLACE if t==1 else 0,Vector2i(1 if t==1 else -1,0)))
		var centre_neutral:=C.replay("trapper",line,"quarry_boss",tier)
		var centre_profile:=C.replay("trapper",line,"quarry_boss",tier,[S.TRAP])
		if not expect(sideneutral.ok and sideprofile.ok and centre_neutral.ok and centre_profile.ok,
				"legal same tapes for public negative controls"): return false
		if not expect([trace_damage(sideneutral,"riposte"),trace_damage(sideprofile,"riposte"),
				trace_damage(centre_neutral,"mine"),trace_damage(centre_profile,"mine")]==[6,0,6,0],
				"lateral counter and central-mine cost still present in actual Core"): return false
	return true

func negative_controls() -> bool:
	# Synchronous displayed cue cannot arrive from any hidden Core fields, even if forged input carries them.
	var s:=C.initial_state("counter","quarry_boss",0,[S.COUNTER])
	var observation:=projected(s)
	var forged:=observation.duplicate()
	forged.enemy_hp=1
	if not expect(ScreenPolicy.tick(forged,"counter",8601,ScreenPolicy.blank()).is_empty(),"reject hidden field injection"): return false
	var junk:=s.duplicate()
	junk.hp=1
	junk.enemy_hp=1
	junk.guard_ready=999
	junk.light_ready=999
	junk.mine_ready=999
	if not expect(projected(junk)==observation,"hidden HP and timers do not affect view"): return false
	var mem:=ScreenPolicy.blank()
	for i in range(1,7):
		observation.frame=i
		if not expect(ScreenPolicy.tick(observation,"counter",8601,mem).action_bits==0,"no reply without a cue"): return false
	var fake_lure:=ScreenPolicy.blank()
	fake_lure.mine_px_deadline=10
	observation.enemy=Vector2i(0,0)
	observation.mine_shown=false
	var f:=ScreenPolicy.tick(observation,"trapper",8601,fake_lure)
	if not expect(f.move_x==0 and f.move_y==0,"no flank command without a visible mine"): return false
	return expect(not S.pulse_contains(0,120,1,0) and not S.fan_contains(90,0,1,0),"side/centre geometric negatives remain")

func build_fight(t:Dictionary,seed_value:int,controller:String) -> Dictionary:
	if controller!="visible" or t.encounter!="quarry_boss": return super.build_fight(t,seed_value,controller)
	var known:=Policy.decode_ticket(t.origin,t)
	if not expect(known.ok,"committed public rules only"): return {}
	var s:=C.initial_state(t.origin,t.encounter,t.get("threat",0),known.rule_ids)
	if not expect(not s.is_empty(),"known Core state"): return {}
	var frames:=[]
	var phases:=[]
	var meter:=ScreenPolicy.blank()
	var observed:={"parry":0,"response_hits":0,"actual_mines":0,"mine_hits":0,"seen_reply_cues":0,
		"seen_mine_cues":0,"shots_outside_cue":0,"flank_without_mine":0}
	var dmg:=0
	var tagged:=0
	var events_sha:=""
	var observations_sha:=""
	var prev_reply:=false
	var prev_mine:=false
	while s.outcome=="running" and s.tick<C.MAX_TICK:
		var view:=projected(s)
		observations_sha=A.digest([observations_sha,view])
		var prev_steps:int=meter.errors.flank_steps
		var f:=ScreenPolicy.tick(view,t.origin,seed_value,meter)
		var tested:=C.step(s,f)
		if not expect(tested.ok,"visible policy proposed actual legal frame"): return {}
		if view.reply_shown and not prev_reply: observed.seen_reply_cues+=1
		if view.mine_shown and not prev_mine: observed.seen_mine_cues+=1
		prev_reply=view.reply_shown
		prev_mine=view.mine_shown
		if f.action_bits==C.LIGHT and not view.reply_shown: observed.shots_outside_cue+=1
		if meter.errors.flank_steps>prev_steps and not view.mine_shown: observed.flank_without_mine+=1
		frames.append(f)
		s=tested.state
		if not s.boss_phase in phases: phases.append(s.boss_phase)
		if not tested.events.is_empty(): events_sha=A.digest([events_sha,tested.events])
		for e in tested.events:
			if e.kind=="parry": observed.parry+=1
			elif e.kind=="place": observed.actual_mines+=1
			elif e.kind=="damage" and e.target==C.ENEMY:
				dmg+=e.amount
				if e.skill_id=="riposte":
					observed.response_hits+=1
					tagged+=e.amount
				elif e.skill_id=="mine" and "prearmed" in e.tags:
					observed.mine_hits+=1
					tagged+=e.amount
	if not expect(s.outcome in ["victory","death","draw"] and observed.shots_outside_cue==0 and
			observed.flank_without_mine==0,"natural terminal, no leaked decision"): return {}
	var info:={"phases":phases,"ticks":s.tick,"terminal":s.outcome,"events":observed,"applied":meter.errors,
		"observations_sha":observations_sha,"rank_sha":A.digest(["visible-v1",seed_value,t.origin]),"damage":tagged,
		"inputs_sha":A.digest(frames)}
	measured=info
	return {"tape":frames,"sha":info.inputs_sha,"outcome":s.outcome,"dmg":dmg,"profile_dmg":tagged,
		"opportunities":observed.parry if t.origin=="counter" else observed.actual_mines,
		"phases":phases,"event_sha":events_sha,"boss_hp":s.enemy_hp,"player_hp":s.hp}

func exercise_new_seeds() -> bool:
	var gear:=items_for_fixture()
	if gear.is_empty(): return false
	for origin in ARCHETYPES:
		var stock:=A.blank(M.new_pair(raw,"visible_engineer",gear.values()))
		var qualified:=voyage(stock,6001,origin,"quarry_qualify",0,{},"","direct","reference")
		if qualified.is_empty() or not expect(victor(qualified,"quarry_qualify")==1,"actual first clear"): return false
		for seed in range(8601,8609):
			for tier in [0,1]:
				for kit in ["neutral","profile"]:
					var base:Variant=selected_base(origin,kit)
					var choice:={"relic_1":gear[base].instance_id}
					var id:="quarry_visible_eng_%d"%seed
					measured={}
					var answer:=voyage(qualified.state,seed,origin,id,tier,choice,"","direct","visible")
					if answer.is_empty(): return false
					if not expect(not measured.is_empty() and answer.log.boss_reached and
							answer.active.size()==int(kit=="profile"),"both actual equipped arms get same observation channel"):
						return false
					var k:Dictionary=answer.loadout
					var row:={"seed":seed,"class":origin,"tier":tier,"kit":kit,"graph_sha":A.digest(answer.graph),
						"budget_sha":A.digest([k.rating,k.raw_rating,k.base_stats,k.capacity_used,k.activation_surcharge,
							k.equipped.relic_1.explicit_rolls]),"authority_sha":answer.log.command_chain}
					row.merge(measured)
					print("VISIBLE_TRACE "+JSON.stringify(row))
	return true

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or FileAccess.get_sha256(args[1])!="9e90b9dc8650a4d0ecc0082a55afd90a3bb16cb3a8fa959e03fcba27c05172f0":
		printerr("missing frozen preregistration/protocol; only executes 8601–8608"); quit(2); return
	manifest_sha=FileAccess.get_sha256(args[0])
	if manifest_sha!="50cd329e13206af0343d5abf9760e518f223063fc8291fed01561bdef13e13a8":
		quit(2); return
	spec=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var ok:=negative_controls() and exact_geometry_negative() and exercise_new_seeds()
	if ok and problems==0: print("VISIBLE TACTICS PASS")
	quit(0 if ok and problems==0 else 1)
