extends "./balance_live_boss.gd"
## Engineering probes, not a held-out win-rate experiment.
## Inputs originate in neutral Core, are hashed and retransmitted verbatim.
const Co := preload("res://core/expedition/coordinator.gd")
const I := preload("res://core/items/items.gd")
const R := preload("res://core/combat/signature_rules.gd")
const COMPANION := "combat_rules"
const PRIVATE_STAMP := "signature_stamp"

func frame(t:int, action:int=0, ax:int=1, ay:int=0, mx:int=0, my:int=0) -> Dictionary:
	return {"tick":t,"actor_id":C.PLAYER,"move_x":mx,"move_y":my,"aim_x":ax,"aim_y":ay,"action_bits":action}

# Prefix geometry derived from tests/combat_signatures.gd (Core's dedicated fixture).
# Build before seeing either item's response; frames never adapt inside a pair.
func counter_prefix(tier:int, scenario:String) -> Array:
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
	if not expect(s.riposte_until>0,"real parry before counter comparison"): return []
	if scenario=="front_reach":
		for i in range(1,5): fs.append(frame(s.tick+i,0,1,0,-1))
		fs.append(frame(s.tick+5,C.LIGHT))
	else:
		fs.append(frame(s.tick+1,C.LIGHT,0,1))
	return fs

func mine_prefix(scenario:String) -> Array:
	var lure:int={"centre":0,"upper_lobe":1,"lower_lobe":-1,"late_lobe":1}[scenario]
	var place_at:=21 if scenario=="late_lobe" else 1
	var fs:=[]
	for t in range(1,53):
		var place:=t==place_at
		fs.append(frame(t,C.PLACE if place else 0,1 if place else -1,0,0,lure if t in [2,3,4,5,6] else 0))
	return fs

func eq_budget(seed_value:int) -> Dictionary:
	var items:={}
	var owned:={}
	var neutral:={}
	for base in ["wayfarer_token","echo_seal","angle_lens"]:
		var roll:=I.roll(raw,seed_value,"geometry_pair",base,"source_"+base)
		if not expect(roll.ok,"real fixture item could not be rolled"): return {}
		items[base]=roll.item
		owned[roll.item.instance_id]=roll.item
		if base=="wayfarer_token": neutral=roll.item
	for base in items:
		var item:Dictionary=items[base]
		var kit:=I.select_loadout(raw,owned,{"relic_1":item.instance_id},M.LIMITS)
		var start:=I.select_loadout(raw,owned,{"relic_1":neutral.instance_id},M.LIMITS)
		if not expect(kit.ok and kit.rating==8 and kit.raw_rating==start.raw_rating and
				kit.base_stats==start.base_stats and kit.capacity_used==start.capacity_used and
				kit.activation_surcharge==start.activation_surcharge and item.explicit_rolls==neutral.explicit_rolls
				and owned.size()==3,"identical rating, base stats, capacity and rolls"): return {}
	return items

func run_command(state:Dictionary,co:Variant,command:Dictionary) -> Dictionary:
	if co==null:
		var r:=A.reduce(raw,state,command)
		if not expect(r.ok,"unstamped authority: "+str(r.get("error",""))): return {}
		return r.state
	var v:Dictionary=co.dispatch(command)
	if not expect(v.ok,"public Coordinator: "+str(v.get("error",""))): return {}
	return v

func inspect(s:Dictionary,co:Variant) -> Dictionary:
	return A.view(s) if co==null else s

func travel(s:Dictionary,co:Variant,id:String) -> Dictionary:
	var v:=inspect(s,co)
	return run_command(s,co,{"kind":"enter","run_id":v.run_id,"from":v.node,"to":id})

func fight_reference(s:Dictionary,co:Variant) -> Dictionary:
	var v:=inspect(s,co)
	var t:Dictionary=v.ticket
	var ids:Array=t.get(COMPANION,{}).get("ids",[])
	var input:=[]
	# Actual authorized rules may affect ingress and elite; complete those fights legally first.
	var st:=C.initial_state(t.origin,t.encounter,t.get("threat",0),ids)
	while st.outcome=="running" and st.tick<C.MAX_TICK:
		var f:=input_frame(st,t.origin=="trapper" and t.encounter=="fixture")
		var r:=C.step(st,f)
		if not expect(r.ok,"valid reference input"): return {}
		input.append(f)
		st=r.state
	if st.outcome!="victory":
		expect(false,"route qualification/arrival failed ("+str(t.encounter)+")")
		return {}
	return run_command(s,co,{"kind":"battle","run_id":t.run_id,"node":t.node,"challenge":t.challenge,"frames":input})

func first_boss(s:Dictionary,co:Variant,orig:String,seed_value:int,chosen:Dictionary,tier:int,launch_id:String) -> Dictionary:
	var selection:={} if chosen.is_empty() else {"relic_1":chosen.instance_id}
	var command:={"kind":"launch","run_id":launch_id,"seed":seed_value,"archetype":orig,
		"selection":selection,"insured":""}
	if co==null:
		command.boss_rules=A.BOSS_RULES
		if tier==1: command.threat_stamp={"policy":T.VERSION,"tier":1}
	else:
		command.threat=tier
		var injected:=command.duplicate(true)
		injected[PRIVATE_STAMP]={"policy":R.VERSION}
		if not expect(not co.dispatch(injected).ok,"stamp must never be supplied by public caller"): return {}
	s=run_command(s,co,command)
	if s.is_empty(): return {}
	var v:=inspect(s,co)
	if not expect(v.threat==tier and v.loadout.equipped.size()==selection.size(),"real paired tier and kit size"): return {}
	if not chosen.is_empty() and not expect(v.loadout.equipped.relic_1.instance_id==chosen.instance_id,"exact chosen real item"):
		return {}
	s=travel(s,co,v.choices[0].id)
	if s.is_empty(): return {}
	s=fight_reference(s,co)
	if s.is_empty(): return {}
	s=travel(s,co,"beacon")
	if s.is_empty(): return {}
	v=inspect(s,co)
	s=run_command(s,co,{"kind":"secure","run_id":v.run_id,"node":v.node,"choice":v.offers[0].instance_id})
	if s.is_empty(): return {}
	# Do not replay an unrelated elite to claim a benefit; take the same direct route.
	v=inspect(s,co)
	if v.choices.any(func(n):return n.id=="spillway"):
		s=travel(s,co,"spillway")
		if s.is_empty(): return {}
		s=fight_reference(s,co)
		if s.is_empty(): return {}
	return travel(s,co,"breach")

func ticket_arm(mode:String, dir:String, items:Dictionary, origin:String, tier:int,
		seed_value:int, base:String) -> Dictionary:
	var co:Variant=null
	var s:Dictionary
	if mode=="live":
		co=Co.new()
		if not expect(co.has_method("record_battle_frame"),"live resume/stamp API is not integrated"): return {}
		if not expect(DirAccess.make_dir_absolute(dir)==OK,"unique temporary ledger"): return {}
		s=co.open_session(dir,raw,"geometry_balance",items.values())
	else:
		s=A.blank(M.new_pair(raw,"geometry_balance",items.values()))
	if not expect(not s.is_empty() and inspect(s,co).ok,"valid owned starter items"): return {}
	if tier==1:
		s=first_boss(s,co,origin,8001,{},0,"geometry_prerequisite")
		if s.is_empty(): return {}
		s=fight_reference(s,co)
		if not expect(not s.is_empty() and inspect(s,co).outcome=="boss_victory","real prerequisite victory"):
			return {}
	s=first_boss(s,co,origin,seed_value,items[base],tier,"geometry_pair_"+str(seed_value))
	if s.is_empty(): return {}
	var v:=inspect(s,co)
	var ticket:Dictionary=v.ticket
	if not expect(ticket.encounter=="quarry_boss" and ticket.origin==origin and ticket.get("threat",0)==tier,"same exact boss and threat"):
		return {}
	var correct:=signature(origin)==base
	var rule:=R.COUNTER if origin=="counter" else R.TRAP
	var resolved:Array=ticket.get(COMPANION,{}).get("ids",[])
	if mode=="live" and correct:
		if not expect(ticket.get(COMPANION)=={"version":R.VERSION,"ids":[rule]},"compatible item absent from actual committed ticket"):
			return {}
	else:
		if not expect(not ticket.has(COMPANION),"neutral/incompatible/historical arm must not turn on a signature"): return {}
	var measured:Array=v.loadout.rule_ids if mode=="isolated" else resolved
	return {"ticket":ticket,"co":co,"basis":v.loadout.rating,"base":base,"rule_ids":measured}

func score(result:Dictionary,skill:String) -> Dictionary:
	var metric := {"damage":0,"armed":0,"damage_tick":0,"miss":0}
	for tick in result.trace:
		for e in tick.events:
			if e.skill_id!=skill: continue
			match e.kind:
				"damage":
					metric.damage+=e.amount
					metric.damage_tick=e.tick
				"armed": metric.armed=e.tick
				"miss": metric.miss+=1
	return metric

func checkpoint(dir:String, arm:Dictionary, fs:Array, replay:Dictionary) -> bool:
	var co:Variant=arm.co
	var t:Dictionary=arm.ticket
	var opened:Dictionary=co.resume_battle(t)
	if not expect(opened.ok and opened.frames.is_empty(),"clean persisted boss prefix"): return false
	for f in fs:
		var accepted:Dictionary=co.record_battle_frame(f,t)
		if not expect(accepted.ok,"authority refused actual prefix frame"): return false
	var other:Variant=Co.new()
	var reopened:Dictionary=other.open_session(dir,raw,"geometry_balance")
	if not expect(reopened.ok and reopened.ticket==t,"reopen exact issued ticket"): return false
	var after:Dictionary=other.resume_battle(t)
	return expect(after.ok and after.frames==fs and after.state==replay.state and
		after.state.outcome=="running","persisted frames validate exactly; partial never considered victory")

func pair(mode:String,root_path:String,seed_value:int,tier:int,origin:String,items:Dictionary,probe:String) -> bool:
	var cases:=["front_reach","side_cost","ordinary"] if origin=="counter" else ["centre","upper_lobe","lower_lobe","late_lobe"]
	var frozen:={}
	for label in cases:
		frozen[label]=counter_prefix(tier,label) if origin=="counter" else mine_prefix(label)
		if frozen[label].is_empty(): return false
	var arms:={}
	var other_class:="angle_lens" if origin=="counter" else "echo_seal"
	for base in ["wayfarer_token",signature(origin),other_class]:
		var dir:=root_path.path_join("%s_%s_%s_%s"%[seed_value,tier,origin,base])
		var arm:=ticket_arm(mode,dir,items,origin,tier,seed_value,base)
		if arm.is_empty(): return false
		arm.dir=dir
		arms[base]=arm
	var correct:=signature(origin)
	var charged:Dictionary=arms[correct].ticket
	var uncharged:Dictionary=arms.wayfarer_token.ticket
	if not expect(charged.run_id==uncharged.run_id and charged.node==uncharged.node and
			charged.encounter==uncharged.encounter and charged.get("threat",0)==uncharged.get("threat",0) and
			charged.challenge!=uncharged.challenge,"matched route; tickets bind distinct owned selections"): return false
	var checkpoint_case:=""
	if probe=="benefit": checkpoint_case="front_reach" if origin=="counter" else "upper_lobe"
	elif probe=="price": checkpoint_case="side_cost" if origin=="counter" else "late_lobe"
	elif probe=="coverage": checkpoint_case="ordinary" if origin=="counter" else "centre"
	for label in cases:
		var fs:Array=frozen[label]
		var hash:=A.digest(fs)
		var arm_results:={}
		for base in ["wayfarer_token",correct,other_class]:
			var arm:Dictionary=arms[base]
			var result:=C.replay(origin,fs,charged.encounter,tier,arm.rule_ids)
			if not expect(result.ok and result.trace.size()==fs.size() and
					result.state.outcome=="running" and result.state.hp>0 and A.digest(fs)==hash,"both still alive at identical prefix horizon"): return false
			arm_results[base]=result
		var n:Dictionary=arm_results.wayfarer_token
		var s:Dictionary=arm_results[correct]
		var skill:="light" if label=="ordinary" else ("riposte" if origin=="counter" else "mine")
		var base_score:=score(n,skill)
		var next_score:=score(s,skill)
		if not expect(n==arm_results[other_class],"other class exactly matches neutral trace"): return false
		if mode=="unstamped":
			if not expect(n==s,"inactive historical item must give no combat effect despite actual selection"): return false
		else:
			var targets:Dictionary={"front_reach":[0,6],"side_cost":[6,0],"ordinary":[1,1],
				"centre":[6,0],"upper_lobe":[0,6],"lower_lobe":[0,6],"late_lobe":[6,0]}
			if not expect([base_score.damage,next_score.damage]==targets[label],"unexpected geometric result "+label): return false
			if origin=="trapper":
				var arm_tick:=21 if label=="late_lobe" else 1
				if not expect([base_score.armed,next_score.armed]==[arm_tick+8,arm_tick+18],"paid ten additional setup ticks"): return false
		if mode=="live" and label==checkpoint_case:
			for base in ["wayfarer_token",correct,other_class]:
				if not checkpoint(arms[base].dir,arms[base],fs,arm_results[base]): return false
		print("SIGNATURE BALANCE "+JSON.stringify({"mode":mode,"tier":tier,"seed":seed_value,"origin":origin,"scenario":label,
			"frames":fs.size(),"sha256":hash,"neutral":base_score,"profile":next_score,"health":[n.state.hp,s.state.hp],"outcome":"prefix_only",
			"persisted":mode=="live" and label==checkpoint_case}))
	return true

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=5 or args[0] not in ["unstamped","isolated","live"] or not args[2].is_valid_int() or args[3] not in ["0","1","both"] or args[4] not in ["benefit","price","coverage"]:
		printerr("pass mode, new private parent directory, engineering seed 8101–8199 tier 0/1/both and benefit/price/coverage checkpoint policy")
		quit(2); return
	var seed_value:=int(args[2])
	if seed_value<8101 or seed_value>8199:
		printerr("outside engineering range; acceptance seeds remain unopened"); quit(2); return
	var kits:=eq_budget(seed_value)
	if kits.is_empty(): quit(1); return
	for tier in ([0,1] if args[3]=="both" else [int(args[3])]):
		for origin in ARCHETYPES:
			if not pair(args[0],args[1],seed_value,tier,origin,kits,args[4]): quit(1); return
	print("SIGNATURE BALANCE PASS "+args[0])
	quit(0)
