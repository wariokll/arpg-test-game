extends "./quarry_geometry_counterfactual.gd"
var earlier := false
var diagnostics:Dictionary={}

func valid_hit(rule:String,dx:int,dy:int,ax:int,ay:int) -> bool:
	if rule==Shape.COUNTER: return Shape.pulse_contains(dx,dy,ax,ay)
	return dx*ax+dy*ay>=0 and dx*dx+dy*dy<=C.MELEE_REACH*C.MELEE_REACH

func profile_frame(s:Dictionary,seed_value:int,book:Dictionary,meter:Dictionary) -> Dictionary:
	var f:=perturb(s,seed_value,"limited",book,meter)
	if earlier and s.phase=="active" and s.strike_spent and f.tick<s.riposte_until and f.action_bits==0:
		var q:Dictionary=book.follow
		if not q.is_empty() and not q.drop and f.tick>=s.riposte_until-8+q.delay and f.tick>=s.light_ready and f.tick>=s.dash_until:
			f.action_bits=C.LIGHT
			angle(f,q.angle)
	return f

func open_window(s:Dictionary) -> Dictionary:
	return {"start":s.tick,"phase":s.boss_phase,"until":s.riposte_until,"end":0,"answer":0,"attempt":0,
		"cause":"","target_moved_off":false,"player_moved_off":false,"target_delta":0,
		"before_dx":0,"before_dy":0,"after_dx":0,"after_dy":0,"angle":[0,0],"early":false,
		"input_dropped":false,"late_ticks":0,"planned_axis_error":0,"active_ready_ticks":0,"recover_ready_ticks":0}

func store_window(w:Dictionary,s:Dictionary,done:Array) -> void:
	if w.is_empty() or w.end!=0: return
	w.end=s.tick
	if w.cause=="":
		if w.input_dropped: w.cause="chosen_skip"
		elif s.outcome!="running": w.cause="terminal_censor"
		else: w.cause="expired_without_legal_swing"
	done.append(w.duplicate(true))

func build_fight(t:Dictionary,seed_value:int,controller:String) -> Dictionary:
	if controller=="reference" or t.encounter!="quarry_boss":
		return super.build_fight(t,seed_value,controller)
	var known:=Policy.decode_ticket(t.origin,t)
	if not expect(known.ok and t.origin=="counter","actual committed counter ticket, not mocked state"): return {}
	var rule:String=known.rule_ids[0] if not known.rule_ids.is_empty() else ""
	var state:=C.initial_state(t.origin,t.encounter,t.get("threat",0),known.rule_ids)
	if not expect(not state.is_empty(),"known Core state"): return {}
	var inputs:=[]
	var windows:=[]
	var current:={}
	var book:={"guard":{},"follow":{},"mine":{},"approach":false,"lane":{}}
	var meter:={"guard_offers":0,"follow_offers":0,"mine_offers":0,"dropped":0,"delayed":0,"angled":0,
		"move_deferred":0,"lane_offers":0,"lane_frames":0,"guard_late_sent":0,"follow_aim_frames":0,"mine_late_sent":0,
		"mine_aim_sent":0,"parry":0,"place":0,"mine_hit":0,"player_hits":0,"riposte":0,"light":0}
	var stages:={"p0_warning":null,"p0_parry":null,"p0_hit":null,"p1_started":null,"p1_warning":null,"p1_parry":null,"p1_hit":null}
	var warning_counts:=[0,0]
	var phase_ticks:=[0,0]
	var phases:=[]
	var full_damage:=0
	var profile_damage:=0
	var declined_early:=0
	var used_early:=0
	var event_hash:=""
	while state.outcome=="running" and state.tick<C.MAX_TICK:
		var frame:=profile_frame(state,seed_value,book,meter)
		var responded:=false
		if not current.is_empty() and state.riposte_until>0 and frame.tick<state.riposte_until:
			var decision:Dictionary=book.follow
			if not decision.is_empty():
				current.input_dropped=decision.drop
				current.late_ticks=decision.delay
				current.planned_axis_error=decision.angle
			var ready:bool=frame.tick>=state.light_ready and frame.tick>=state.dash_until
			var offered:bool=ready and not decision.is_empty() and not decision.drop and frame.tick>=state.riposte_until-8+decision.delay
			if offered:
				if state.phase=="active" and state.strike_spent:
					current.active_ready_ticks+=1
					if not earlier: declined_early+=1
				else: current.recover_ready_ticks+=1
			responded=ready and frame.action_bits==C.LIGHT and current.attempt==0
		var tested:=C.step(state,frame)
		if not expect(tested.ok,"valid deterministic input"): return {}
		var after:Dictionary=tested.state
		inputs.append(frame)
		phase_ticks[after.boss_phase]+=1
		if not after.boss_phase in phases: phases.append(after.boss_phase)
		if not tested.events.is_empty(): event_hash=A.digest([event_hash,tested.events])
		if responded:
			var dx:int=after.enemy_x-after.x
			var dy:int=after.enemy_y-after.y
			current.attempt=frame.tick
			current.angle=[frame.aim_x,frame.aim_y]
			current.before_dx=state.enemy_x-state.x
			current.before_dy=state.enemy_y-state.y
			current.after_dx=dx
			current.after_dy=dy
			current.early=state.phase=="active"
			used_early+=int(current.early)
			var radius:=Shape.PULSE_RANGE if rule==Shape.COUNTER else C.MELEE_REACH
			var ok_now:=valid_hit(rule,dx,dy,frame.aim_x,frame.aim_y)
			if not ok_now:
				var prior_actor_ok:=valid_hit(rule,after.enemy_x-state.x,after.enemy_y-state.y,frame.aim_x,frame.aim_y)
				var prior_target_ok:=valid_hit(rule,state.enemy_x-after.x,state.enemy_y-after.y,frame.aim_x,frame.aim_y)
				current.target_delta=absi(after.enemy_x-state.enemy_x)+absi(after.enemy_y-state.enemy_y)
				current.player_moved_off=prior_actor_ok and (after.x!=state.x or after.y!=state.y)
				current.target_moved_off=prior_target_ok and current.target_delta!=0
				current.cause="range" if dx*dx+dy*dy>radius*radius else "axis"
			else:
				current.cause="legal_swing_without_damage"
		for e in tested.events:
			var p:="p%d_"%after.boss_phase
			if e.kind=="warning":
				warning_counts[after.boss_phase]+=1
				if stages[p+"warning"]==null: stages[p+"warning"]=after.tick
			elif e.kind=="phase_shift":
				stages.p1_started=after.tick
			elif e.kind=="parry":
				if not current.is_empty(): store_window(current,after,windows)
				current=open_window(after)
				if stages[p+"parry"]==null: stages[p+"parry"]=after.tick
			elif e.kind=="damage" and e.target==C.ENEMY:
				full_damage+=e.amount
				if e.skill_id=="riposte":
					profile_damage+=e.amount
					if not expect(not current.is_empty() and responded,"true damage from an opened accepted window"): return {}
					current.answer=e.amount
					current.cause="hit"
					if stages[p+"hit"]==null: stages[p+"hit"]=after.tick
		if not current.is_empty() and (after.riposte_until==0 or after.tick>=current.until or after.outcome!="running"):
			store_window(current,after,windows)
			current={}
		state=after
	if not expect(state.outcome in ["victory","death","draw"] and phase_ticks[0]+phase_ticks[1]==state.tick,"natural terminal partition"): return {}
	var out:={"tape":inputs,"sha":A.digest(inputs),"outcome":state.outcome,"dmg":full_damage,"profile_dmg":profile_damage,
		"opportunities":windows.size(),"phases":phases,"event_sha":event_hash,"boss_hp":state.enemy_hp,"player_hp":state.hp}
	diagnostics={"boss_ticks":state.tick,"phase_ticks":phase_ticks,"stages":stages,"windows":windows,
		"warnings":warning_counts,"used_early":used_early,"declined_early":declined_early,"damage":profile_damage,
		"frame_sha":out.sha,"terminal":state.outcome,"rank_id":A.digest(["inputs-v1","counter","limited",seed_value])}
	return out

func execute_windows(first:int,last:int) -> bool:
	var gear:=items_for_fixture()
	if gear.is_empty(): return false
	var stock:=A.blank(M.new_pair(raw,"window_engineer",gear.values()))
	var qualified:=voyage(stock,6001,"counter","quarry_qualify",0,{},"","direct","reference")
	if qualified.is_empty() or not expect(victor(qualified,"quarry_qualify")==1,"actual clearance"):
		return false
	for seed in range(first,last+1):
		for tier in [0,1]:
			for mode in [false,true]:
				earlier=mode
				for kit in ["neutral","profile"]:
					var base:Variant=selected_base("counter",kit)
					var choice:={"relic_1":gear[base].instance_id}
					var id:="quarry_windows_eng_%d"%seed
					diagnostics={}
					var answer:=voyage(qualified.state,seed,"counter",id,tier,choice,"","direct","limited")
					if answer.is_empty(): return false
					if not expect(not diagnostics.is_empty() and answer.log.boss_reached and answer.active.size()==int(kit=="profile"),"actual authorized adjudication"):
						return false
					var k:Dictionary=answer.loadout
					var row:={"seed":seed,"tier":tier,"earlier":mode,"kit":kit,"graph_sha":A.digest(answer.graph),
						"budget_sha":A.digest([k.rating,k.raw_rating,k.base_stats,k.capacity_used,k.activation_surcharge,
							k.equipped.relic_1.explicit_rolls]),"authority_sha":answer.log.command_chain}
					row.merge(diagnostics)
					print("COUNTER_WINDOW "+JSON.stringify(row))
	return true

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3 or not args[1].is_valid_int() or not args[2].is_valid_int():
		printerr("pass frozen manifest and engineered seed bounds 8401..8408"); quit(2); return
	var first:=int(args[1])
	var last:=int(args[2])
	if first<8401 or last>8408 or first>last:
		printerr("do not use acceptance seeds"); quit(2); return
	manifest_sha=FileAccess.get_sha256(args[0])
	if manifest_sha!="50cd329e13206af0343d5abf9760e518f223063fc8291fed01561bdef13e13a8":
		quit(2); return
	spec=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var ok:=execute_windows(first,last)
	if ok and problems==0: print("COUNTER WINDOW PASS")
	quit(0 if ok and problems==0 else 1)
