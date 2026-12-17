extends SceneTree
# Authoritative command replay. Does not stage secret UI/host state or fabricate loot/clears.
const A = preload("res://core/expedition/authority.gd")
const C = preload("res://core/combat/fixture_combat.gd")
const M = preload("res://core/meta/expedition.gd")
const T = preload("res://core/meta/threat_policy.gd")
const Cat = preload("res://core/items/item_resource.gd")
const ARCHETYPES = ["counter","trapper"]
const PLANS = ["beacon","direct","elite","flex"]
var raw := Cat.copy_v1()
var tapes := {}
var problems := 0

func expect(ok:bool, label:String) -> bool:
	if not ok:
		problems+=1
		printerr("BALANCE ERROR: ",label)
	return ok

func dispatch(s:Dictionary, cmd:Dictionary) -> Dictionary:
	var r := A.reduce(raw,s,cmd)
	expect(r.ok,"%s: %s"%[cmd.kind,r.get("error","")])
	return r.get("state",{})

func enter(s:Dictionary,id:String) -> Dictionary:
	return dispatch(s,{"kind":"enter","run_id":s.graph.run_id,"from":s.node,"to":id})

func input_frame(s:Dictionary, ordinary:bool) -> Dictionary:
	var target_x := signi(s.enemy_x-s.x)
	var target_y := signi(s.enemy_y-s.y)
	var boss: bool=s.get("encounter","")=="quarry_boss"
	var f:={"tick":s.tick+1,"actor_id":C.PLAYER,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}
	if boss or ordinary:
		f.aim_x=target_x if target_x!=0 or target_y!=0 else 1
		f.aim_y=target_y
	var zone := C.hazard(s)
	if ordinary:
		f.action_bits=C.LIGHT
		f.move_x=target_x if absi(s.enemy_x-s.x)>160 else 0
		if s.phase in ["warning","active"]:
			f.move_x=0
			f.move_y=1 if s.y<s.strike_y+129 else 0
		elif boss or s.phase in ["recover","approach"]:
			f.move_y=-signi(s.y)
	elif s.archetype=="counter":
		if s.phase=="warning" and f.tick==zone.from_tick: f.action_bits=C.GUARD
		elif f.tick<s.riposte_until and (not boss or s.phase!="active"): f.action_bits=C.LIGHT
	else:
		var eligible:bool=s.enemy_x>500
		if boss: eligible=maxi(absi(s.enemy_x-s.x),absi(s.enemy_y-s.y))>340
		if s.phase=="approach" and s.mine_placed<0 and eligible and f.tick>=s.mine_ready:
			f.action_bits=C.PLACE
		if s.get("encounter","")!="fixture":
			if s.phase in ["recover","relocate"]:
				f.move_x=-signi(s.x)
				f.move_y=-signi(s.y)
			elif not zone.is_empty() and C.contains(zone,s.x,s.y):
				if zone.shape=="strip" and zone.half_x<zone.half_y: f.move_x=-1
				else: f.move_y=1
	return f

func tape(origin:String, encounter:String, tier:int, ordinary:bool) -> Dictionary:
	var key:="%s/%s/%s/%s"%[origin,encounter,tier,ordinary]
	if tapes.has(key): return tapes[key]
	var s:=C.initial_state(origin,encounter,tier)
	if not expect(not s.is_empty(),"known encounter and tier"): return {}
	var frames:=[]
	var phases:=[[],[]]
	var damage:={}
	var shift:=false
	var first_hp:int=s.hp
	while s.outcome=="running" and s.tick<C.MAX_TICK:
		var f:=input_frame(s,ordinary)
		var r:=C.step(s,f)
		if not expect(r.ok,"valid frame: "+key): return {}
		frames.append(f)
		s=r.state
		shift=shift or s.phase=="relocate"
		for e in r.events:
			if e.kind=="warning" and encounter=="quarry_boss": phases[s.boss_phase].append(e.skill_id)
			if e.kind=="damage" and e.target==C.ENEMY: damage[e.skill_id]=damage.get(e.skill_id,0)+e.amount
	if not expect(s.outcome==("death" if ordinary else "victory"),"unexpected fixture terminal "+key+" "+s.outcome): return {}
	if encounter=="quarry_boss" and not ordinary:
		if not expect(shift and phases[0].size()>=2 and phases[1].size()>=2 and phases[1][0]=="quarry_impale"
				and phases[0][0]==("quarry_crosscut" if tier==1 else "sentinel_slam"),"incorrect phase/tier sequence "+key): return {}
	var report := {"frames":frames,"phases":phases,"damage":damage,"outcome":s.outcome,
		"first_hp":first_hp,"end_hp":s.hp,"trace_sha":A.digest(frames)}
	tapes[key]=report
	return report

func fight(s:Dictionary,row:Dictionary,ordinary:bool=false) -> Dictionary:
	if s.is_empty(): return {}
	var ticket:=A.ticket(s)
	if not expect(not ticket.is_empty(),"real battle ticket"): return {}
	var spec:=tape(ticket.origin,ticket.encounter,ticket.get("threat",0),ordinary)
	if spec.is_empty(): return {}
	var boss:bool=s.node=="breach"
	if not expect(ticket.encounter=="quarry_boss" if boss else not ticket.has("threat"),"no legacy boss or off-boss scaling"):
		return {}
	if boss and not expect(ticket.get("threat",0)==row.tier,"boss ticket respects authorized tier"): return {}
	var result:=dispatch(s,{"kind":"battle","run_id":ticket.run_id,"node":ticket.node,
		"challenge":ticket.challenge,"frames":spec.frames})
	if result.is_empty(): return {}
	var n:int=spec.frames.size()
	row.ticks+=n
	row.fights.append([s.node,ticket.encounter,n])
	if boss:
		row.boss={"tier":ticket.get("threat",0),"phases":spec.phases,"ticks":n,"damage":spec.damage,
			"trace_sha":spec.trace_sha,"first_hp":spec.first_hp,"end_hp":spec.end_hp,"outcome":spec.outcome}
	return result

func distinct(owned:Dictionary) -> Dictionary:
	var out:={}
	for it in owned.values(): out[it.base_id]=true
	return out

func signature(origin:String) -> String:
	return "echo_seal" if origin=="counter" else "angle_lens"

func plan(seed_value:int, id:String, orig:String, mode:String, name:String, pre:Dictionary,
		selection:Dictionary={}, tier:int=0) -> Dictionary:
	var old_view:=A.view(pre)
	var known:=distinct(old_view.owned)
	var row:={"seed":seed_value,"origin":orig,"mode":mode,"tier":tier,"policy":name,"ticks":0,
		"fights":[],"boss":{},"pending":"","rating":0}
	var insured: String=selection.values()[0] if name=="covered" else ""
	var launch := {"kind":"launch","run_id":id,"seed":seed_value,"archetype":orig,"selection":selection,
		"insured":insured,"boss_rules":A.BOSS_RULES}
	if tier==1: launch.threat_stamp={"policy":T.VERSION,"tier":1}
	var s:=dispatch(pre,launch)
	if s.is_empty(): return {}
	var started:=A.view(s)
	if not expect(started.threat==tier and started.loadout.equipped.size()==selection.size(),"verified tier and loadout"):
		return {}
	row.rating=started.loadout.rating
	var sig:=signature(orig)
	s=fight(enter(s,started.choices[0].id),row)
	if s.is_empty(): return {}
	if not expect(A.view(s).owned==old_view.owned,"first battle pays no loot"): return {}
	s=enter(s,"beacon")
	if s.is_empty(): return {}
	var v:=A.view(s)
	var pick:Dictionary=v.offers[0]
	var other:Dictionary=v.offers[1]
	if int(not known.has(other.base_id))*(2 if other.base_id==sig else 1)>int(not known.has(pick.base_id))*(2 if pick.base_id==sig else 1):
		pick=other
	row.beacon=pick.base_id
	s=dispatch(s,{"kind":"secure","run_id":id,"node":s.node,"choice":pick.instance_id})
	if s.is_empty(): return {}
	var elite_id:=""
	if name=="beacon" or (name=="flex" and pick.base_id==sig and not known.has(sig)):
		s=enter(s,"lift")
	else:
		if name=="direct":
			if A.view(s).choices.any(func(n): return n.id=="spillway"):
				s=fight(enter(s,"spillway"),row)
		else:
			s=fight(enter(s,"gate"),row)
			if s.is_empty(): return {}
			var pending:Dictionary=A.view(s).pending
			if not expect(pending.size()==1,"real elite drop"): return {}
			elite_id=pending.keys()[0]
			row.pending=pending[elite_id].base_id
		if s.is_empty(): return {}
		if name=="stake_exit" or (name=="flex" and row.pending==sig and not known.has(sig)):
			s=enter(s,"lift")
		else:
			s=fight(enter(s,"breach"),row,name in ["stake_boss","covered"])
	if s.is_empty(): return {}
	v=A.view(s)
	if not expect(v.phase=="finished" and v.pending.is_empty() and v.owned.has(pick.instance_id),"real terminal settlement"): return {}
	if elite_id!="" and not expect(v.owned.has(elite_id)==(v.outcome!="dead"),"actual elite instance kept or lost"):
		return {}
	var after:=distinct(v.owned)
	row.new_bases=0
	for k in after: row.new_bases+=int(not known.has(k))
	row.first_signature=int(after.has(sig) and not known.has(sig))
	row.wear=v.wear.size()-old_view.wear.size()
	row.items=v.owned.size()-old_view.owned.size()
	row.milestone=int(v.contract_wins.has(id))
	row.outcome=v.outcome
	row.path=s.path
	row.state=s
	return row

func emit_row(kind:String,row:Dictionary) -> bool:
	if row.is_empty(): return false
	var flat:=row.duplicate()
	flat.erase("state")
	print(kind+" "+JSON.stringify(flat))
	return true

func history_check(genesis:Dictionary, pre:Dictionary, selected:Dictionary, orig:String) -> bool:
	var cmd:={"kind":"launch","run_id":"locked_tier_probe","seed":3001,"archetype":orig,
		"selection":{},"insured":"","boss_rules":A.BOSS_RULES,"threat_stamp":{"policy":T.VERSION,"tier":1}}
	var locked:=A.reduce(raw,genesis,cmd)
	var empty:=A.reduce(raw,pre,cmd)
	cmd.selection=selected
	var ready:=A.reduce(raw,pre,cmd)
	return expect(locked.get("error")=="first_contract_not_cleared" and empty.get("error")=="equipped_rating_too_low"
		and ready.ok and A.view(ready.state).threat==1,"authoritative tier locked at genesis and with zero rating")

func exercise(split:String) -> bool:
	for orig in ARCHETYPES:
		var profile:=A.blank(M.new_pair(raw,"balance_live"))
		var prior:=plan(3001,"qualification",orig,"fresh","elite",profile)
		if prior.is_empty(): return false
		var qualified:Dictionary=prior.state
		var rewards:Dictionary=A.view(qualified).owned
		var keys:=rewards.keys()
		keys.sort()
		var equipped:={}
		for key in keys:
			var it:Dictionary=rewards[key]
			var slot:="main_hand" if it.base_id=="trail_staff" else "relic_1"
			var proposal:={slot:key}
			var probe:=T.from_verified_state(raw,qualified,proposal,1)
			if probe.ok and probe.allowed:
				equipped=proposal
				break
		if not expect(prior.milestone==1 and not equipped.is_empty(),"qualify with an earned item, no fabricated history"):
			return false
		if not history_check(profile,qualified,equipped,orig): return false
		print("QUALIFIED "+JSON.stringify({"origin":orig,"id":equipped.values()[0],"base":rewards[equipped.values()[0]].base_id,
			"ticks":prior.ticks}))
		var seeds=range(3011,3019) if split=="train" else (range(4011,4035) if split=="control" else range(5011,5111))
		for seed_value in seeds:
			var id:="live_%d"%seed_value
			for mode in ["fresh","qualified_empty","equipped0","equipped1"]:
				var tier:=int(mode=="equipped1")
				var kit:=equipped if mode.begins_with("equipped") else {}
				var pre:=profile if mode=="fresh" else qualified
				var names:=PLANS.duplicate()
				if not kit.is_empty(): names.append_array(["stake_exit","stake_boss","covered"])
				for name in names:
					if not emit_row("BALANCE ROW",plan(seed_value,id,orig,mode,name,pre,kit,tier)): return false
			# Actual carry-forward. Same focal launch seed and ID, no resetting acquired items.
			var first:=plan(seed_value+20000,"farm_a_%d"%seed_value,orig,"fresh","beacon",profile)
			if first.is_empty(): return false
			var second:=plan(seed_value+40000,"farm_b_%d"%seed_value,orig,"fresh","beacon",first.state)
			if second.is_empty(): return false
			var focal:=plan(seed_value,id,orig,"farmed","direct",second.state)
			if focal.is_empty(): return false
			if not expect(first.milestone==0 and second.milestone==0 and focal.milestone==1
				and A.view(focal.state).owned.size()==(first.items+second.items+focal.items),"profile carries two non-progressing farms"):
				return false
			focal.ticks+=first.ticks+second.ticks
			focal["pre_ticks"]=first.ticks+second.ticks
			if not emit_row("BALANCE FARM",focal): return false
	return true

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or args[0] not in ["train","control","heldout"]:
		printerr("pass train, control or heldout"); quit(2); return
	var ok:=exercise(args[0])
	if ok and problems==0: print("LIVE BALANCE PASS "+args[0])
	quit(0 if ok and problems==0 else 1)
