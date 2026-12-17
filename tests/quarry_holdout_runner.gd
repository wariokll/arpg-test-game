extends "./balance_input_profiles.gd"
## Runs the preregistered matrix using exact launch, item stamps, InputFrames and Meta.
## The inherited controller is not edited or tuned by this harness.
const Policy = preload("res://core/expedition/signature_policy.gd")
const Roll = preload("res://core/items/items.gd")
var spec := {}
var manifest_sha := ""
var cache := {}

func items_for_fixture() -> Dictionary:
	var out:={}
	for base in ["wayfarer_token","echo_seal","angle_lens"]:
		var roll:=Roll.roll(raw,8123,"geometry_pair",base,"source_"+base)
		if not expect(roll.ok,"checked catalog item"): return {}
		out[base]=roll.item
	return out

func selected_base(orig:String,kit:String) -> Variant:
	match kit:
		"neutral": return "wayfarer_token"
		"profile": return signature(orig)
		"offspec": return signature("trapper" if orig=="counter" else "counter")
	return null

func normalized(s:Dictionary,seed_value:int,orig:String,id:String,tier:int,choice:Dictionary,insured:String) -> Dictionary:
	var command:={"kind":"launch","run_id":id,"seed":seed_value,"archetype":orig,
		"selection":choice,"insured":insured,"boss_rules":A.BOSS_RULES}
	if tier==1: command.threat_stamp={"policy":T.VERSION,"tier":1}
	# The exact trusted launch path: ask the same authoritative preflight as Coordinator.
	if A.wants_signature_stamp(raw,s,command): command[Policy.STAMP_KEY]=Policy.stamp()
	return command

func push(s:Dictionary,cmd:Dictionary,log_row:Dictionary) -> Dictionary:
	var result:=A.reduce(raw,s,cmd)
	if not expect(result.ok,str(cmd.kind,": ",result.get("error",""))): return {}
	var next:Dictionary=result.state
	log_row.command_chain=A.digest([log_row.command_chain,A.digest(cmd),next.profile.content_id,next.run.content_id,
		next.phase,next.node,next.last_battle,A.digest(result.ops)])
	log_row.commands+=1
	return next

func go(s:Dictionary,id:String,log_row:Dictionary) -> Dictionary:
	return push(s,{"kind":"enter","run_id":s.graph.run_id,"from":s.node,"to":id},log_row)

func build_fight(t:Dictionary, seed_value:int, controller:String) -> Dictionary:
	var rules:=Policy.decode_ticket(t.origin,t)
	if not expect(rules.ok,"authorized ticket companion"): return {}
	var tier:int=t.get("threat",0)
	var boss:bool=t.encounter=="quarry_boss"
	# Nonboss warm-up uses the same fixed legal ingress policy; only boss has modeled error input.
	var key:=[t.origin,t.encounter,tier,rules.rule_ids, seed_value if boss else 0, controller if boss else "ingress"]
	var digest:=A.digest(key)
	if cache.has(digest): return cache[digest]
	var s:=C.initial_state(t.origin,t.encounter,tier,rules.rule_ids)
	if not expect(not s.is_empty(),"real Core snapshot"): return {}
	var frames:=[]
	var meters:={"guard_offers":0,"follow_offers":0,"mine_offers":0,"dropped":0,"delayed":0,"angled":0,
		"move_deferred":0,"lane_offers":0,"lane_frames":0,"guard_late_sent":0,"follow_aim_frames":0,"mine_late_sent":0,
		"mine_aim_sent":0,"parry":0,"place":0,"mine_hit":0,"player_hits":0,"riposte":0,"light":0}
	var book:={"guard":{},"follow":{},"mine":{},"approach":false,"lane":{}}
	var phases:=[]
	var dmg:=0
	var profile_dmg:=0
	var opportunities:=0
	var last_event:=""
	while s.outcome=="running" and s.tick<C.MAX_TICK:
		var frame:Dictionary
		if boss: frame=perturb(s,seed_value,controller,book,meters)
		else: frame=input_frame(s,t.origin=="trapper" and t.encounter=="fixture")
		var result:=C.step(s,frame)
		if not expect(result.ok,"chosen model emitted invalid InputFrame"): return {}
		frames.append(frame)
		s=result.state
		if boss:
			if not s.boss_phase in phases: phases.append(s.boss_phase)
			if not result.events.is_empty(): last_event=A.digest([last_event,result.events])
			for e in result.events:
				if (t.origin=="counter" and e.kind=="parry") or (t.origin=="trapper" and e.kind=="place"):
					opportunities+=1
				if e.kind=="damage" and e.target==C.ENEMY:
					dmg+=e.amount
					if (t.origin=="counter" and e.skill_id=="riposte") or (t.origin=="trapper" and e.skill_id=="mine" and "prearmed" in e.tags):
						profile_dmg+=e.amount
	if not expect(s.outcome in ["victory","death","draw"],"missing true terminal"): return {}
	var row:={"tape":frames,"sha":A.digest(frames),"outcome":s.outcome,"dmg":dmg,"profile_dmg":profile_dmg,
		"opportunities":opportunities,"phases":phases,"event_sha":last_event,"boss_hp":s.enemy_hp,"player_hp":s.hp}
	if cache.size()>=256: cache.clear()
	cache[digest]=row
	return row

func fight_at(s:Dictionary,seed_value:int,controller:String,l:Dictionary) -> Dictionary:
	var t:=A.ticket(s)
	if not expect(not t.is_empty(),"committed battle challenge"): return {}
	var combat:=build_fight(t,seed_value,controller)
	if combat.is_empty(): return {}
	var before:=A.view(s)
	var fcmd:={"kind":"battle","run_id":t.run_id,"node":t.node,"challenge":t.challenge,"frames":combat.tape}
	var after:=push(s,fcmd,l)
	if after.is_empty(): return {}
	var v:=A.view(after)
	if not expect(v.last_battle==combat.outcome,"same result from real Authority replay"): return {}
	l.ticks+=combat.tape.size()
	l.inputs.append([t.node,t.encounter,t.get("threat",0),combat.sha,combat.tape.size()])
	if combat.outcome=="death": l.pending_lost+=before.pending.size()
	if t.encounter=="quarry_boss":
		l.boss_reached=true
		l.boss_phases=combat.phases
		l.boss_hp=combat.boss_hp
		l.player_hp=combat.player_hp
		l.boss_damage_total=combat.dmg
		l.boss_profile_damage=combat.profile_dmg
		l.profile_opportunities=combat.opportunities
		l.boss_events_sha256=combat.event_sha
	l.draw=(combat.outcome=="draw")
	return after

func empty_log() -> Dictionary:
	return {"ticks":0,"inputs":[],"draw":false,"command_chain":"","commands":0,
		"boss_reached":false,"boss_phases":[],"boss_damage_total":0,"boss_profile_damage":0,
		"profile_opportunities":0,"pending_lost":0}

func voyage(pre:Dictionary,seed_value:int,orig:String,id:String,tier:int,choice:Dictionary,insured:String,
		name:String,controller:String) -> Dictionary:
	var l:=empty_log()
	var start:=push(pre,normalized(pre,seed_value,orig,id,tier,choice,insured),l)
	if start.is_empty(): return {}
	var graph:Dictionary=start.graph
	var known:=distinct(pre.profile.payload.owned)
	var home:=A.view(start)
	var first:Dictionary=home.choices[0]
	var s:=go(start,first.id,l)
	if s.is_empty(): return {}
	s=fight_at(s,seed_value,controller,l)
	if s.is_empty(): return {}
	var loaded:Dictionary=start.run.payload.loadout
	var active:Array=start.get("signature_plan",{}).get("rule_ids",[])
	if l.draw or s.phase=="finished":
		return {"state":s,"log":l,"graph":graph,"loadout":loaded,"active":active}
	s=go(s,"beacon",l)
	if s.is_empty(): return {}
	var v:=A.view(s)
	var target:=signature(orig)
	var item:Dictionary=v.offers[0]
	var other:Dictionary=v.offers[1]
	if int(not known.has(other.base_id))*(2 if other.base_id==target else 1)>int(not known.has(item.base_id))*(2 if item.base_id==target else 1):
		item=other
	l.beacon_base=item.base_id
	s=push(s,{"kind":"secure","run_id":id,"node":s.node,"choice":item.instance_id},l)
	if s.is_empty(): return {}
	if name=="beacon_exit" or (name=="adaptive" and item.base_id==target and not known.has(target)):
		s=go(s,"lift",l)
	else:
		if name in ["elite_exit","elite_boss","adaptive"]:
			s=go(s,"gate",l)
			if s.is_empty(): return {}
			s=fight_at(s,seed_value,controller,l)
			if s.is_empty(): return {}
			if l.draw or s.phase=="finished":
				return {"state":s,"log":l,"graph":graph,"loadout":loaded,"active":active}
			var held:Dictionary=A.view(s).pending
			if not expect(held.size()==1,"actual elite pending trophy"): return {}
			l.elite_pending=held.values()[0].base_id
			if name=="elite_exit" or (name=="adaptive" and l.elite_pending==target and not known.has(target)):
				s=go(s,"lift",l)
				if s.is_empty(): return {}
				return {"state":s,"log":l,"graph":graph,"loadout":loaded,"active":active}
		elif A.view(s).choices.any(func(n): return n.id=="spillway"):
			s=go(s,"spillway",l)
			if s.is_empty(): return {}
			s=fight_at(s,seed_value,controller,l)
			if s.is_empty(): return {}
			if l.draw or s.phase=="finished":
				return {"state":s,"log":l,"graph":graph,"loadout":loaded,"active":active}
		s=go(s,"breach",l)
		if s.is_empty(): return {}
		s=fight_at(s,seed_value,controller,l)
	if s.is_empty(): return {}
	return {"state":s,"log":l,"graph":graph,"loadout":loaded,"active":active}

func slot_for(item:Dictionary) -> String:
	return "main_hand" if item.base_id=="trail_staff" else "relic_1"

func choice_legal(s:Dictionary,selection:Dictionary,tier:int) -> bool:
	var a:=T.from_verified_state(raw,s,selection,tier)
	return a.ok and a.allowed

func victor(v:Dictionary,id:String) -> int:
	return int(A.view(v.state).contract_wins.has(id))

func successor(v:Dictionary,init:Dictionary,seed_value:int,orig:String,tier:int,selection:Dictionary) -> Dictionary:
	var placeholder:={"observed_successor_utility":"unmeasured","successor_evidence_sha256":null,"successor_seed":null,
		"successor_reason":"no retained candidate"}
	if v.log.draw:
		placeholder.successor_reason="unresolved draw cannot launch next contract"
		return placeholder
	var current:Dictionary=v.state.profile.payload.owned
	var known:Dictionary=init.profile.payload.owned
	var old_bases:=distinct(known)
	var own_sig:=signature(orig)
	var ids:=current.keys()
	ids.sort_custom(func(a,b):
		var xa:Dictionary=current[a]
		var xb:Dictionary=current[b]
		return (xa.base_id+"/"+a)<(xb.base_id+"/"+b))
	var candidate:Dictionary={}
	for id in ids:
		var item:Dictionary=current[id]
		if known.has(id): continue
		if item.base_id==own_sig:
			candidate=item
			break
		if candidate.is_empty() and not old_bases.has(item.base_id): candidate=item
	if candidate.is_empty(): return placeholder
	var altered:=selection.duplicate()
	altered[slot_for(candidate)]=candidate.instance_id
	if altered==selection or not choice_legal(v.state,selection,tier) or not choice_legal(v.state,altered,tier):
		placeholder.successor_reason="no lawful same-threat keep/swap pair"
		return placeholder
	var next_seed:int=seed_value+int(spec.successor_probe.seed_offset)
	var id:="quarry_successor_%d"%seed_value
	var profile:String=spec.input.primary[orig]
	var keep:=voyage(v.state,next_seed,orig,id,tier,selection,"","direct",profile)
	var swap:=voyage(v.state,next_seed,orig,id,tier,altered,"","direct",profile)
	if keep.is_empty() or swap.is_empty(): return {}
	var metrics:={"candidate":candidate.base_id,"candidate_id":candidate.instance_id,
		"keep":keep.log,"swap":swap.log,"keep_win":victor(keep,id),"swap_win":victor(swap,id)}
	return {"observed_successor_utility":"measured","successor_evidence_sha256":A.digest(metrics),
		"successor_seed":next_seed,"successor":metrics}

func capture(init:Dictionary,seed_value:int,orig:String,cond:Dictionary,route:String,role:String,kit:String,stock:Dictionary) -> Dictionary:
	var base:Variant=selected_base(orig,kit)
	var selection:={} if base==null else {"relic_1":stock[base].instance_id}
	var insured: String=selection.get("relic_1","") if cond.insurance=="selected" else ""
	var mode:String=spec.input[role][orig]
	var s:=init
	var pre_farms:=[]
	var pre_evidence:=[]
	var prior_ticks:=0
	var prior_lost:=0
	var original_id:="quarry_holdout_%d"%seed_value
	if route=="farm_twice_then_direct":
		for offset in [20000,40000]:
			var q:int=seed_value+offset
			pre_farms.append(q)
			var leg:=voyage(s,q,orig,"quarry_farm_%d"%q,cond.tier,selection,insured,"beacon_exit",mode)
			if leg.is_empty(): return {}
			if not expect(not leg.log.draw and leg.state.phase=="finished","pre-farm draw blocks planned focal comparison, no alternate seed"): return {}
			s=leg.state
			pre_evidence.append([q,leg.log.command_chain,A.digest(leg.log.inputs),leg.log.ticks])
			prior_ticks+=leg.log.ticks
			prior_lost+=leg.log.pending_lost
	var result:=voyage(s,seed_value,orig,original_id,cond.tier,selection,insured,"direct" if route=="farm_twice_then_direct" else route,mode)
	if result.is_empty(): return {}
	var l:Dictionary=result.log
	var after:Dictionary=result.state.profile.payload
	var before:Dictionary=init.profile.payload
	var current:=distinct(after.owned)
	var known:=distinct(before.owned)
	var base_count:=0
	for k in current: base_count+=int(not known.has(k))
	var outcome:String=result.state.outcome
	if outcome=="dead": outcome="death_at_boss" if l.boss_reached else "death_before_boss"
	elif l.draw: outcome="draw_unresolved"
	if not expect(outcome in ["boss_victory","evacuated","death_before_boss","death_at_boss","draw_unresolved"],"legal terminal category"): return {}
	var origin_budget:Variant=null
	if base!=null:
		var x:Dictionary=result.loadout
		origin_budget=A.digest([x.rating,x.raw_rating,x.base_stats,x.capacity_used,x.activation_surcharge,
			x.equipped.relic_1.explicit_rolls])
	var r:={"seed":seed_value,"origin":orig,"condition":cond.name,"route":route,"input_role":role,"kit":kit,
		"main_sha":spec.activation.main_sha,"main_tree":spec.activation.main_tree,"preregister_sha256":manifest_sha,
		"policy_sha256":spec.input.policy_source_sha256,"policy_id":mode,"tier":int(cond.tier),
		"collection":cond.collection,"insurance":cond.insurance,"run_id":original_id,"graph_sha256":A.digest(result.graph),
		"focal_authority_inputs_sha256":A.digest(l.inputs),"authority_evidence_sha256":l.command_chain,
		"outcome":outcome,"accepted_authority_replay":true,"boss_reached":l.boss_reached,"contract_wins":victor(result,original_id),
		"ticks":l.ticks+prior_ticks,"focal_ticks":l.ticks,"boss_damage_total":l.boss_damage_total,
		"boss_profile_damage":l.boss_profile_damage,"profile_opportunities":l.profile_opportunities,"boss_phases":l.boss_phases,
		"retained_new_bases":base_count,"first_signature":int(not known.has(signature(orig)) and current.has(signature(orig))),
		"pending_lost":l.pending_lost+prior_lost,"wear":after.wear.size()-before.wear.size(),
		"pre_farm_seed_ids":pre_farms,"pre_farm_evidence":pre_evidence,"starting_collection_sha256":A.digest(before.owned),
		"qualification_sha256":A.digest(init.contract_wins) if cond.collection=="qualified" else null,
		"selected_base":base,"selected_instance":selection.get("relic_1"),"budget_sha256":origin_budget,
		"rating":result.loadout.rating,"active_rule":result.active[0] if not result.active.is_empty() else null,"replay":l}
	for h in ["boss_hp","player_hp"]:
		if l.has(h): r[h]=l[h]
	var utility:=successor(result,init,seed_value,orig,cond.tier,selection)
	if utility.is_empty(): return {}
	r.merge(utility)
	return r

func execute(seed_value:int) -> bool:
	var gear:=items_for_fixture()
	if gear.is_empty(): return false
	var emitted:=0
	for orig in ARCHETYPES:
		var blank:=A.blank(M.new_pair(raw,"quarry_holdout"))
		var scoped:=A.blank(M.new_pair(raw,"quarry_holdout",gear.values()))
		var done:=voyage(scoped,6001,orig,"quarry_qualify",0,{},"","direct","reference")
		if done.is_empty() or not expect(victor(done,"quarry_qualify")==1,"actual first clear prior to qualified branches"):
			return false
		for cond in spec.conditions:
			for route in cond.plans:
				for role in cond.inputs:
					for k in cond.kits:
						var r:=capture(blank if cond.collection=="fresh" else done.state,seed_value,orig,cond,route,role,k,gear)
						if r.is_empty(): return false
						print("HOLDOUT_ROW "+JSON.stringify(r))
						emitted+=1
	return expect(emitted==92,"incomplete matrix for this seed")

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=5 or args[0] not in ["engineering","unsealed"] or not args[2].is_valid_int() or not args[3].is_valid_int():
		printerr("use the Python runner: mode, verified preregistration, two seed bounds, activation capsule")
		quit(2); return
	manifest_sha=FileAccess.get_sha256(args[1])
	spec=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	if not expect(manifest_sha=="50cd329e13206af0343d5abf9760e518f223063fc8291fed01561bdef13e13a8","exact frozen preregistration"):
		quit(2); return
	var first:=int(args[2])
	var last:=int(args[3])
	if args[0]=="engineering":
		if first<8101 or last>8199 or last<first:
			quit(2); return
	else:
		if first<7001 or last>7100 or last<first or not FileAccess.file_exists(args[4]):
			printerr("holdout remains sealed"); quit(2); return
		var seal:Variant=JSON.parse_string(FileAccess.get_file_as_string(args[4]))
		if not seal is Dictionary or seal.get("main_sha")!=spec.activation.main_sha or seal.get("preregister_sha256")!=manifest_sha:
			printerr("wrong activation capsule"); quit(2); return
	for seed in range(first,last+1):
		cache.clear()
		if not execute(seed): quit(1); return
		print("HOLDOUT_SEED_PASS ",seed," rows=92")
	print("HOLDOUT_RANGE_PASS ",first," ",last)
	quit(0)
