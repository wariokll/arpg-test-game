extends "./quarry_counter_window_pricing.gd"
## Training probe. Does not write or patch fixture_combat.gd, even temporarily.
const CORE_FILE := "res://core/combat/fixture_combat.gd"
const CORE_SHA := "edb820bc12466196fa30d91eb16b0c945362a44e8fed478cc543e39cbe1e9014"
const BEFORE := "Signatures.pulse_contains(dx, dy, f.aim_x, f.aim_y)"
const AFTER := "_two_zone_training(dx, dy, f.aim_x, f.aim_y)"
const CANDIDATE := """
static func _two_zone_training(dx: int, dy: int, ax: int, ay: int) -> bool:
	if dx*dx+dy*dy <= 160*160:
		var along := dx*ax + dy*ay
		var cross_abs := absi(dx*ay - dy*ax)
		return along >= 0 and cross_abs*4 <= along*3
	return Signatures.pulse_contains(dx,dy,ax,ay)
"""
var training:Script

func setup() -> bool:
	if not expect(FileAccess.get_sha256(CORE_FILE)==CORE_SHA,"exact gameplay source before creating test-only replica"): return false
	var original:=FileAccess.get_file_as_string(CORE_FILE)
	if not expect(original.count(BEFORE)==1,"one precise geometric predicate site"): return false
	var replica:=GDScript.new()
	replica.source_code=original.replace(BEFORE,AFTER)+CANDIDATE
	if not expect(replica.reload()==OK,"derived opt-in training replica loads without changing production"): return false
	training=replica
	return true

func frame(t:int, action:int=0, ax:int=1, ay:int=0, mx:int=0) -> Dictionary:
	return {"tick":t,"actor_id":C.PLAYER,"move_x":mx,"move_y":0,"aim_x":ax,"aim_y":ay,"action_bits":action}

func prefix(tier:int,scenario:String) -> Array:
	var s:=C.initial_state("counter","quarry_boss",tier)
	var fs:=[]
	while s.riposte_until==0 and s.tick<160:
		var t:int=s.tick+1
		var action:=C.GUARD if s.phase=="warning" and t==C.hazard(s).from_tick else 0
		if scenario=="ordinary" and s.enemy_x<=224:
			fs.append(frame(t,C.LIGHT))
			return fs
		var f:=frame(t,action)
		fs.append(f)
		var tested:=C.step(s,f)
		if not expect(tested.ok,"legal neutral prefix"): return []
		s=tested.state
	if not expect(s.riposte_until>0,"real parry for reach/axis control"): return []
	if scenario=="front_reach":
		for i in range(1,5): fs.append(frame(s.tick+i,0,1,0,-1))
		fs.append(frame(s.tick+5,C.LIGHT))
	else:
		fs.append(frame(s.tick+1,C.LIGHT,0,1))
	return fs

func damage(trace:Dictionary,skill:String) -> int:
	var n:=0
	for k in trace.trace:
		for e in k.events:
			if e.kind=="damage" and e.skill_id==skill: n+=e.amount
	return n

func check_frozen_controls() -> bool:
	var available:=true
	var coords := [[100,70,false,true],[128,96,false,true],[128,97,false,false],
		[100,100,false,false],[0,120,false,false],[-120,0,false,false],
		[280,130,true,true],[280,150,false,false],[352,0,true,true],[353,0,false,false]]
	for x in coords:
		var ordinary:=Shape.pulse_contains(x[0],x[1],1,0)
		var local:bool=training._two_zone_training(x[0],x[1],1,0)
		available=expect([ordinary,local]==[x[2],x[3]],"boundary control "+str(x)) and available
	for tier in [0,1]:
		for name in ["front_reach","side","ordinary"]:
			var fs:=prefix(tier,name)
			if fs.is_empty(): return false
			var neutral:=C.replay("counter",fs,"quarry_boss",tier)
			var exact:=C.replay("counter",fs,"quarry_boss",tier,[Shape.COUNTER])
			var candidate:Dictionary=training.replay("counter",fs,"quarry_boss",tier,[Shape.COUNTER])
			var replica_neutral:Dictionary=training.replay("counter",fs,"quarry_boss",tier)
			var replica_wrong:Dictionary=training.replay("counter",fs,"quarry_boss",tier,[Shape.TRAP])
			var clear:bool=neutral.ok and exact.ok and candidate.ok and neutral==replica_neutral and neutral==replica_wrong
			if not expect(clear,"inactive geometry leaves exact replay bytes equal"): return false
			var skill:="light" if name=="ordinary" else "riposte"
			var trio:=[damage(neutral,skill),damage(exact,skill),damage(candidate,skill)]
			var expected:Array={"front_reach":[0,6,6],"side":[6,0,0],"ordinary":[1,1,1]}[name]
			if not expect(trio==expected,"same negative/positive control in all arms"): return false
			print("TWO_ZONE_CONTROL ",tier," ",name," ",JSON.stringify(trio))
	return available

func route_to_boss(pre:Dictionary,seed_value:int,tier:int,gear:Dictionary,kit:String) -> Dictionary:
	var id:="quarry_twozone_eng_%d"%seed_value
	var selection:={"relic_1":gear["wayfarer_token" if kit=="neutral" else "echo_seal"].instance_id}
	var log_row:=empty_log()
	var at:=push(pre,normalized(pre,seed_value,"counter",id,tier,selection,""),log_row)
	if at.is_empty(): return {}
	var first:Dictionary=A.view(at).choices[0]
	var s:=go(at,first.id,log_row)
	if s.is_empty(): return {}
	s=fight_at(s,seed_value,"reference",log_row)
	if s.is_empty(): return {}
	s=go(s,"beacon",log_row)
	if s.is_empty(): return {}
	var v:=A.view(s)
	s=push(s,{"kind":"secure","run_id":id,"node":s.node,"choice":v.offers[0].instance_id},log_row)
	if s.is_empty(): return {}
	if A.view(s).choices.any(func(n): return n.id=="spillway"):
		s=go(s,"spillway",log_row)
		if s.is_empty(): return {}
		s=fight_at(s,seed_value,"reference",log_row)
		if s.is_empty(): return {}
	return go(s,"breach",log_row)

func simulate_two(s:Dictionary,seed_value:int,kit:String) -> Dictionary:
	var ticket:=A.ticket(s)
	var resolved:=Policy.decode_ticket(ticket.origin,ticket)
	if not expect(resolved.ok and resolved.rule_ids.size()==int(kit!="neutral"),"authorized rule matching chosen item"): return {}
	var engine:Script=training if kit=="candidate" else C
	var tier:int=ticket.get("threat",0)
	var state:Dictionary=engine.initial_state("counter",ticket.encounter,tier,resolved.rule_ids)
	if not expect(not state.is_empty(),"known Core state"): return {}
	var inputs:=[]
	var windows:=[0,0]
	var hits:=[0,0]
	var axes:=[0,0]
	var reach_losses:=[0,0]
	var widened:=[0,0]
	var spaces:=[0,0]
	var phase_ticks:=[0,0]
	var actor_phase_start:=-1
	var rank:=A.digest(["inputs-v1","counter","limited",seed_value])
	var damage_total:=0
	var book:={"guard":{},"follow":{},"mine":{},"approach":false,"lane":{}}
	var meter:={"guard_offers":0,"follow_offers":0,"mine_offers":0,"dropped":0,"delayed":0,"angled":0,
		"move_deferred":0,"lane_offers":0,"lane_frames":0,"guard_late_sent":0,"follow_aim_frames":0,
		"mine_late_sent":0,"mine_aim_sent":0,"parry":0,"place":0,"mine_hit":0,"player_hits":0,"riposte":0,"light":0}
	var event_hash:=""
	while state.outcome=="running" and state.tick<C.MAX_TICK:
		var f:=profile_frame(state,seed_value,book,meter)
		var prior:=state
		var step:Dictionary=engine.step(state,f)
		if not expect(step.ok,"legal identical early controller frame"): return {}
		state=step.state
		inputs.append(f)
		phase_ticks[state.boss_phase]+=1
		if not step.events.is_empty(): event_hash=A.digest([event_hash,step.events])
		var attempt:bool=f.action_bits==C.LIGHT and f.tick<prior.riposte_until and f.tick>=prior.light_ready and f.tick>=prior.dash_until
		var observed_hit:=false
		for e in step.events:
			if e.kind=="parry": windows[state.boss_phase]+=1
			elif e.kind=="phase_shift": actor_phase_start=state.tick
			elif e.kind=="damage" and e.target==C.ENEMY and e.skill_id=="riposte":
				if not expect(attempt,"real active response at damage"): return {}
				hits[state.boss_phase]+=1
				damage_total+=e.amount
				observed_hit=true
		if attempt:
			var dx:int=state.enemy_x-state.x
			var dy:int=state.enemy_y-state.y
			var sq:=dx*dx+dy*dy
			var old:=Shape.pulse_contains(dx,dy,f.aim_x,f.aim_y)
			var wide:bool=training._two_zone_training(dx,dy,f.aim_x,f.aim_y)
			spaces[state.boss_phase]+=int(wide and not old)
			if not observed_hit:
				var bound:=C.MELEE_REACH if kit=="neutral" else Shape.PULSE_RANGE
				if sq>bound*bound: reach_losses[state.boss_phase]+=1
				else: axes[state.boss_phase]+=1
			if kit=="candidate" and observed_hit and not old and wide: widened[state.boss_phase]+=1
	if not expect(state.outcome in ["victory","death","draw"],"natural same-clock terminal"): return {}
	var settled:Variant=null
	if kit!="candidate":
		var accepted:=A.reduce(raw,s,{"kind":"battle","run_id":ticket.run_id,"node":ticket.node,
			"challenge":ticket.challenge,"frames":inputs})
		if not expect(accepted.ok and A.view(accepted.state).last_battle==state.outcome,
				"live controls settled only by unchanged Authority"): return {}
		settled=A.digest([accepted.state.profile.content_id,accepted.state.run.content_id,accepted.state.phase])
	var v:=A.view(s)
	var b:Dictionary=v.loadout
	return {"seed":seed_value,"tier":tier,"kit":kit,"terminal":state.outcome,"authority_settlement":settled,
		"ticks":state.tick,"windows":windows,"hits":hits,"axis_losses":axes,"range_losses":reach_losses,
		"candidate_added_hits":widened,"widened_spatial_attempts":spaces,"damage":damage_total,"phase_ticks":phase_ticks,
		"p1_start":actor_phase_start,"frame_sha":A.digest(inputs),"event_sha":event_hash,"rank_sha":rank,
		"graph_sha":A.digest(s.graph),"challenge":ticket.challenge,"budget_sha":A.digest([b.rating,b.raw_rating,b.base_stats,
			b.capacity_used,b.activation_surcharge,b.equipped.relic_1.explicit_rolls])}

func exercise_new_seeds() -> bool:
	var gear:=items_for_fixture()
	if gear.is_empty(): return false
	var owned:=A.blank(M.new_pair(raw,"two_zone_training",gear.values()))
	var qualification:=voyage(owned,6001,"counter","quarry_qualify",0,{},"","direct","reference")
	if qualification.is_empty() or not expect(victor(qualification,"quarry_qualify")==1,"actual first clear"): return false
	earlier=true
	for seed in range(8501,8513):
		for tier in [0,1]:
			var neutral:=route_to_boss(qualification.state,seed,tier,gear,"neutral")
			var profile:=route_to_boss(qualification.state,seed,tier,gear,"profile")
			if neutral.is_empty() or profile.is_empty(): return false
			for kit in ["neutral","current","candidate"]:
				var r:=simulate_two(neutral if kit=="neutral" else profile,seed,kit)
				if r.is_empty(): return false
				print("TWO_ZONE_ROW "+JSON.stringify(r))
	return true

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or FileAccess.get_sha256(args[1])!="57553109beee2d5a5a9c1edf32840140e52925c1a8627acfb4fd647bd85d7704":
		printerr("missing frozen preregistration/protocol; only uses engineering 8501–8512"); quit(2); return
	manifest_sha=FileAccess.get_sha256(args[0])
	if manifest_sha!="50cd329e13206af0343d5abf9760e518f223063fc8291fed01561bdef13e13a8":
		quit(2); return
	spec=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var ok:=setup() and check_frozen_controls() and exercise_new_seeds()
	if ok and problems==0: print("TWO ZONE TRAINING PASS")
	quit(0 if ok and problems==0 else 1)
