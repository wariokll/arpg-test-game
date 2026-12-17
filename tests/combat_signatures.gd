extends SceneTree
const C := preload("res://core/combat/fixture_combat.gd")
const S := preload("res://core/combat/signature_rules.gd")
const Items := preload("res://core/items/items.gd")
const ItemResource := preload("res://core/items/item_resource.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func frame(t: int, a: int = 0, ax: int = 1, ay: int = 0, mx: int = 0, my: int = 0) -> Dictionary:
	return {"tick":t,"actor_id":C.PLAYER,"move_x":mx,"move_y":my,"aim_x":ax,"aim_y":ay,"action_bits":a}

func expert_prefix(tier: int, followup: String) -> Array:
	var s := C.initial_state("counter","quarry_boss",tier)
	var fs: Array = []
	while s.riposte_until == 0 and s.tick < 160:
		var t: int = s.tick + 1
		var a := C.GUARD if s.phase=="warning" and t==C.hazard(s).from_tick else 0
		if followup == "ordinary" and s.enemy_x <= 224:
			fs.append(frame(t,C.LIGHT))
			return fs
		var f := frame(t,a)
		fs.append(f)
		s=C.step(s,f).state
	check(s.riposte_until>0,"genuine parry opens the follow-up")
	if followup=="long":
		for i in 4:
			fs.append(frame(s.tick+i+1,0,1,0,-1,0))
		fs.append(frame(s.tick+5,C.LIGHT))
	else:
		fs.append(frame(s.tick+1,C.LIGHT,0,1))
	return fs

func mine_path(lure_y: int, place_tick: int = 1) -> Array:
	var fs: Array = []
	for t in range(1,53):
		var action := C.PLACE if t==place_tick else 0
		var move_y := lure_y if t in [2,3,4,5,6] else 0
		fs.append(frame(t,action,1 if action==C.PLACE else -1,0,0,move_y))
	return fs

func damage(replay: Dictionary, id: String) -> int:
	var hp := 0
	for tick: Dictionary in replay.trace:
		for e: Dictionary in tick.events:
			if e.kind=="damage" and e.skill_id==id:
				hp+=e.amount
	return hp

func first(replay: Dictionary, skill: String, kind: String) -> Dictionary:
	for tick: Dictionary in replay.trace:
		for e: Dictionary in tick.events:
			if e.kind==kind and e.skill_id==skill:
				return e
	return {}

func pair(origin: String, fs: Array, threat: int, kits: Dictionary) -> Dictionary:
	var returns := {}
	for slot in ["neutral","pulse","fan"]:
		returns[slot]=C.replay(origin,fs,"quarry_boss",threat,kits[slot].rule_ids)
		check(returns[slot].ok and returns[slot].trace.size()==fs.size(),"all matched policies share valid InputFrames")
	var wrong := "fan" if origin=="counter" else "pulse"
	check(returns[wrong]==returns.neutral and C.replay(origin,fs,"quarry_boss",threat)==returns.neutral,
		"wrong class and neutral relic are exactly the empty-rule trace")
	return returns

func _initialize() -> void:
	var raw := ItemResource.copy_v1()
	var neutral := Items.roll(raw,23,"cache03","wayfarer_token","neutral_run").item as Dictionary
	var pulse := Items.roll(raw,23,"cache03","echo_seal","pulse_run").item as Dictionary
	var fan := Items.roll(raw,23,"cache03","angle_lens","fan_run").item as Dictionary
	var owned := {}
	var limits := {"relic_capacity":4,"soft_knee":10,"ceiling":12}
	for relic in [neutral,pulse,fan]:
		owned[relic.instance_id]=relic
	var kits := {}
	for key in {"neutral":neutral,"pulse":pulse,"fan":fan}:
		var instance: Dictionary = {"neutral":neutral,"pulse":pulse,"fan":fan}[key]
		kits[key]=Items.select_loadout(raw,owned,{"relic_1":instance.instance_id},limits)
		check(kits[key].ok and kits[key].rating==8 and kits[key].base_stats=={"vitality":3,"strike":2,"guard":2,"speed":1}
			and kits[key].capacity_used==2 and instance.explicit_rolls==neutral.explicit_rolls,
			"same rating, base, capacity and affix rolls: "+key)
	check(kits.neutral.rule_ids==[] and kits.pulse.rule_ids==[S.COUNTER] and kits.fan.rule_ids==[S.TRAP],
		"rule inputs come from selected validated Items loadouts, not HUD")
	for bad in [true,0,"counterpulse",{"counterpulse":true},[true],["unknown"],["CounterPulse"],[S.COUNTER,S.COUNTER],[S.COUNTER,S.TRAP,"other"]]:
		check(C.initial_state("counter","fixture",0,bad).is_empty() and not C.replay("counter",[],"fixture",0,bad).ok,
			"reject malformed rule vector")
	for who in ["counter","trapper"]:
		var profile:=C.initial_state(who,"fixture",0,[S.COUNTER,S.TRAP])
		check(profile==C.initial_state(who,"fixture",0,[S.TRAP,S.COUNTER])
			and profile.active_signature==(S.COUNTER if who=="counter" else S.TRAP),"detached normalization picks one applicable rule")
		profile.active_signature=S.TRAP if who=="counter" else S.COUNTER
		check(not C.step(profile,frame(1)).ok,"snapshot foreign rule rejected")
	check(S.pulse_contains(352,0,1,0) and not S.pulse_contains(353,0,1,0) and S.pulse_contains(100,50,1,0)
		and not S.pulse_contains(100,51,1,0) and not S.pulse_contains(-1,0,1,0),"pulse inclusive range and narrow sides")
	check(S.fan_contains(100,50,1,0) and S.fan_contains(100,-50,1,0) and not S.fan_contains(100,49,1,0)
		and not S.fan_contains(100,0,1,0) and not S.fan_contains(-100,50,1,0),"two forward lobes, central hole and signed aim")
	check(S.pulse_contains(87,29,1,1) and not S.pulse_contains(88,29,1,1)
		and S.fan_contains(87,29,1,1) and not S.fan_contains(86,29,1,1),"diagonal dot/cross boundaries remain integer and inclusive")

	for tier in [0,1]:
		var full := pair("counter",expert_prefix(tier,"long"),tier,kits)
		var side := pair("counter",expert_prefix(tier,"side"),tier,kits)
		var basic := pair("counter",expert_prefix(tier,"ordinary"),tier,kits)
		check(damage(full.neutral,"riposte")==0 and damage(full.pulse,"riposte")==6
			and S.COUNTER in first(full.pulse,"riposte","damage").get("tags",[]),"ranged frontal follow-up granted on real parry, unchanged damage")
		check(damage(side.neutral,"riposte")==6 and damage(side.pulse,"riposte")==0
			and not first(side.pulse,"riposte","miss").is_empty(),"give up ordinary side coverage on the very same legal action")
		check(damage(basic.neutral,"light")==1 and damage(basic.pulse,"light")==1 and basic.neutral.trace[-1].events==basic.pulse.trace[-1].events,
			"ordinary attack untouched: cannot gain free range/bonus")
		var mouth := pair("trapper",mine_path(0),tier,kits)
		var lobe := pair("trapper",mine_path(1),tier,kits)
		var other_lobe := pair("trapper",mine_path(-1),tier,kits)
		var rushed := pair("trapper",mine_path(1,21),tier,kits)
		check(damage(mouth.neutral,"mine")==6 and damage(mouth.fan,"mine")==0,"unchanged bait centre is lost to the signature")
		var e := first(lobe.fan,"mine","damage")
		check(damage(lobe.neutral,"mine")==0 and damage(lobe.fan,"mine")==6 and damage(other_lobe.fan,"mine")==6
			and S.TRAP in e.get("tags",[]) and "prearmed" in e.get("tags",[]),"two new lure paths without extra mine HP damage")
		var armed := first(lobe.fan,"mine","armed")
		var made := first(lobe.fan,"mine","place")
		var late := first(rushed.fan,"mine","armed")
		check(armed.tick==19 and made.mine_zone==armed.mine_zone and armed.mine_zone==e.mine_zone and e.tick>armed.tick
			and late.tick==39 and damage(rushed.fan,"mine")==0,"longer setup; frozen advertised lobe, no late planting workaround")
		check(lobe.fan==C.replay("trapper",mine_path(1),"quarry_boss",tier,kits.fan.rule_ids)
			and full.pulse==C.replay("counter",expert_prefix(tier,"long"),"quarry_boss",tier,kits.pulse.rule_ids),"exact replay with selected signature")
		print("SIGNATURE PAIRS tier=",tier," pulse-front=",damage(full.neutral,"riposte"),"/",damage(full.pulse,"riposte"),
			" pulse-side=",damage(side.neutral,"riposte"),"/",damage(side.pulse,"riposte"),
			" mine-centre=",damage(mouth.neutral,"mine"),"/",damage(mouth.fan,"mine"),
			" mine-lobe=",damage(lobe.neutral,"mine"),"/",damage(lobe.fan,"mine"))
	if failures==0:
		print("COMBAT SIGNATURES PASS checks=",checks)
	quit(0 if failures==0 else 1)
