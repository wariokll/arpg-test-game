extends SceneTree
const P := preload("res://core/expedition/signature_policy.gd")
const R := preload("res://core/items/item_resource.gd")
const I := preload("res://core/items/items.gd")
const M := preload("res://core/meta/expedition.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const D := preload("res://core/expedition/authority.gd")
var checks:=0
var failures:=0
var raw:=R.copy_v1()

func check(ok: bool,label:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",label)

func relic(base:String, run_id:String) -> Dictionary:
	return I.roll(raw,23,"cache03",base,run_id).item

func launch(owned:Array, choice:String) -> Dictionary:
	var p:=M.new_pair(raw,"signature_scout",owned)
	var body:={"seed":7,"selection":{} if choice=="" else {"relic_1":choice},"insured":""}
	var op:={"id":"launch_signature","kind":"launch","profile_id":"signature_scout","run_id":"last_expedition",
		"profile_rev":p.profile.revision,"run_rev":p.run.revision,"body":body}
	return M.propose(raw,p.profile,p.run,op)

func resolve_pair(p: Dictionary, origin: String, stamp: Variant = null) -> Dictionary:
	return P.resolve(raw,p.profile.payload.owned,p.run.payload.loadout,origin,stamp)

func history_digest(resolution: Dictionary) -> String:
	var unchanged: Array = ["v1","expedition","challenge",7]
	unchanged.append_array(resolution.challenge_suffix)
	return D.digest(unchanged)

func _initialize() -> void:
	var pulse:=relic("echo_seal","earlier_pulse")
	var fan:=relic("angle_lens","earlier_fan")
	var neutral:=relic("wayfarer_token","earlier_neutral")
	var stash: Array=[pulse,fan,neutral]
	var zero:=launch(stash,"")
	var worn:=launch(stash,neutral.instance_id)
	var with_pulse:=launch(stash,pulse.instance_id)
	var with_fan:=launch(stash,fan.instance_id)
	for accepted in [zero,worn,with_pulse,with_fan]:
		check(accepted.ok and accepted.run.payload.loadout.ok,"actual Meta deployment accepted")
	var stamp:=P.stamp()
	var historical:=resolve_pair(with_pulse,"counter")
	for inert in [historical,resolve_pair(zero,"counter",stamp),resolve_pair(worn,"counter",stamp),
		resolve_pair(with_pulse,"trapper",stamp),resolve_pair(with_fan,"counter",stamp)]:
		check(inert.ok and inert.rule_ids.is_empty() and inert.ticket_extension.is_empty() and
			history_digest(inert)==D.digest(["v1","expedition","challenge",7]),"historical, neutral, off-origin or unequipped is exactly inert")
		check(C.initial_state("counter","quarry_boss",1,inert.rule_ids)==C.initial_state("counter","quarry_boss",1),
			"such attempts retain the old threat-aware snapshot")
	var good_counter:=resolve_pair(with_pulse,"counter",stamp)
	var good_fan:=resolve_pair(with_fan,"trapper",stamp)
	for pair in [[good_counter,"counter","counterpulse"],[good_fan,"trapper","trap_fan"]]:
		var got: Dictionary=pair[0]
		var active: String=pair[2]
		check(got.ok and got.rule_ids==[active] and got.challenge_suffix==[P.VERSION,[active]]
			and got.ticket_extension=={"combat_rules":{"version":P.VERSION,"ids":[active]}},
			"one actual selected compatible relic yields committed extension")
		var decode := P.decode_companion(pair[1],got.ticket_extension.combat_rules)
		check(decode.ok and decode.rule_ids==[active] and C.initial_state(pair[1],"quarry_boss",1,decode.rule_ids).active_signature==active,
			"consumer gets exactly one rule; no threat/geometry mismatch")
		check(history_digest(got)!=history_digest(historical),"real signature changes challenge domain")
		got.ticket_extension.combat_rules.ids.clear()
		check(got.rule_ids==[active] and got.challenge_suffix==[P.VERSION,[active]] and decode.rule_ids==[active],
			"ticket copy cannot alter pinned replay domain")
	var forged: Dictionary=worn.run.payload.loadout.duplicate(true)
	forged.rule_ids=["counterpulse"]
	check(not P.resolve(raw,worn.profile.payload.owned,forged,"counter",stamp).ok,"stash possession plus forged rule list does not grant signature")
	forged=with_pulse.run.payload.loadout.duplicate(true)
	forged.equipped.relic_1.rule_ids=["trap_fan"]
	forged.rule_ids=["trap_fan"]
	check(not P.resolve(raw,with_pulse.profile.payload.owned,forged,"trapper",stamp).ok,"forged embedded item companion fails even with a matching rule list")
	forged=with_pulse.run.payload.loadout.duplicate(true)
	forged.signature_stamp=stamp
	check(not P.resolve(raw,with_pulse.profile.payload.owned,forged,"counter",stamp).ok,"loadout cannot inject a policy field")
	var unowned: Dictionary =with_pulse.profile.payload.owned.duplicate(true)
	unowned.erase(pulse.instance_id)
	check(not P.resolve(raw,unowned,with_pulse.run.payload.loadout,"counter",stamp).ok,"perfectly replayable drop still requires ownership")
	var wrong_slot: Dictionary =with_pulse.run.payload.loadout.duplicate(true)
	wrong_slot.equipped={"main_hand":pulse}
	check(not P.resolve(raw,with_pulse.profile.payload.owned,wrong_slot,"counter",stamp).ok,"valid instance in wrong slot is not equipped")
	var paired: Dictionary =with_pulse.run.payload.loadout.duplicate(true)
	paired.equipped.relic_2=fan
	paired.rule_ids=["counterpulse","trap_fan"]
	check(not P.resolve(raw,with_pulse.profile.payload.owned,paired,"counter",stamp).ok,"rule companion cannot bypass total capacity")
	for bad in [true,"signature_geometry_v1",{},{"policy":true},{"policy":"signature_geometry_v2"},{"policy":P.VERSION,"ids":["counterpulse"]}]:
		check(not resolve_pair(with_pulse,"counter",bad).ok,"reject noncanonical private stamp")
	expect_invalid_companions()
	if failures==0:
		print("EXPEDITION SIGNATURE RESOLUTION PASS checks=",checks)
	quit(0 if failures==0 else 1)

func expect_invalid_companions() -> void:
	check(P.decode_ticket("counter",{}).rule_ids.is_empty(),"no companion leaves old reader neutral")
	check(not P.decode_ticket("counter",{"combat_rules":null}).ok,"explicit null is not an absent optional field")
	for bad in [true,{},{"version":"future","ids":["counterpulse"]},{"version":P.VERSION,"ids":[]},
		{"version":P.VERSION,"ids":["trap_fan"]},{"version":P.VERSION,"ids":["counterpulse","trap_fan"]},
		{"version":P.VERSION,"ids":["counterpulse","counterpulse"]},{"version":P.VERSION,"ids":["counterpulse"],"rating":1},
		{"version":P.VERSION,"ids":"counterpulse"}]:
		check(not P.decode_companion("counter",bad).ok,"reject forged companion without simulation")
