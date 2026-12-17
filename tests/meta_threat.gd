extends SceneTree

const T := preload("res://core/meta/threat_policy.gd")
const A := preload("res://core/expedition/authority.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const Co := preload("res://core/expedition/coordinator.gd")
const Store := preload("res://core/meta/checkpoint_store.gd")
const Catalog := preload("res://core/items/item_resource.gd")
const I := preload("res://core/items/items.gd")
const M := preload("res://core/meta/expedition.gd")
var raw: Dictionary
var starters: Array
var checks := 0
var failures := 0

func check(result: bool, label: String) -> void:
	checks += 1
	if not result:
		failures += 1
		printerr("FAIL: ",label)

func heads(s: Dictionary) -> Array:
	return [s.profile.content_id,s.run.content_id]

func fixture() -> Dictionary:
	return {"state":A.blank(M.new_pair(raw,"scout",starters)),"commands":[]}

func advance(seq: Dictionary, cmd: Dictionary) -> bool:
	var next := A.reduce(raw,seq.state,cmd)
	if not next.ok:
		check(false, "real fixture command rejected: " + str(cmd.get("kind")) + "/" + next.error)
		return false
	seq.state = next.state
	seq.commands.append(cmd)
	return true

func edge(seq: Dictionary, to: String) -> bool:
	var s: Dictionary = seq.state
	return advance(seq,{"kind":"enter","run_id":s.graph.run_id,"from":s.node,"to":to})

func winning_frames(encounter: String, tier := 0) -> Array:
	return winning_frames_from(encounter,C.initial_state("counter",encounter,tier))

func winning_frames_from(encounter: String, initial: Dictionary) -> Array:
	var s:=initial
	var frames := []
	while s.outcome=="running":
		var tick: int = s.tick+1
		var bits := 0
		var zone := C.hazard(s)
		if s.phase=="warning" and tick==zone.from_tick:
			bits = C.GUARD
		elif tick<s.riposte_until and (encounter!="quarry_boss" or s.phase!="active"):
			bits = C.LIGHT
		var x := signi(s.enemy_x-s.x) if encounter=="quarry_boss" else 1
		var y := signi(s.enemy_y-s.y) if encounter=="quarry_boss" else 0
		var frame := {"tick":tick,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1 if x==0 and y==0 else x,"aim_y":y,"action_bits":bits}
		var result := C.step(s,frame)
		if not result.ok:
			return []
		s = result.state
		frames.append(frame)
	return frames if s.outcome=="victory" else []

func fight(seq: Dictionary) -> bool:
	var s: Dictionary = seq.state
	return advance(seq,{"kind":"battle","run_id":s.graph.run_id,"node":s.node,
		"challenge":s.challenge,"frames":winning_frames(A.encounter(s))})

func record_route(seq: Dictionary, legacy: bool, stop_early: bool) -> bool:
	var launch := {"kind":"launch","run_id":"route1","seed":59,"archetype":"counter","selection":{},"insured":""}
	if not legacy:
		launch.boss_rules=A.BOSS_RULES
	if not advance(seq,launch) or not edge(seq,A.view(seq.state).choices[0].id) or not fight(seq) or not edge(seq,"beacon"):
		return false
	if not advance(seq,{"kind":"secure","node":"beacon","run_id":"route1","choice":seq.state.items[0].instance_id}):
		return false
	if stop_early:
		return edge(seq,"lift")
	return edge(seq,"gate") and fight(seq) and edge(seq,"breach") and fight(seq)

func probe(seq: Dictionary, selection: Variant, threat: Variant) -> Dictionary:
	return T.evaluate(raw,"scout",starters,seq.commands,heads(seq.state),selection,threat)

func _initialize() -> void:
	raw = Catalog.copy_v1()
	var staff: Dictionary = I.roll(raw,5,"tool","trail_staff","start").item
	var neutral: Dictionary = I.roll(raw,5,"plain","wayfarer_token","start").item
	var relic: Dictionary = I.roll(raw,5,"echo","echo_seal","start").item
	var trap: Dictionary = I.roll(raw,5,"trap","angle_lens","start").item
	starters = [staff,neutral,relic,trap]
	var only_staff := {"main_hand":staff.instance_id}
	var strong := {"main_hand":staff.instance_id,"relic_1":neutral.instance_id,"relic_2":relic.instance_id}
	var genesis := fixture()
	var empty := probe(genesis,{},0)
	check(empty.ok and empty.allowed and empty.gear.rating==0 and empty.pattern.tier==0,"zero tier, zero gear, no prior contract")
	check(empty.scaling_proposal.player_max_hp_bonus==0,"only equipped contributes, not stash")
	var denied := probe(genesis,strong,1)
	check(denied.ok and not denied.allowed and denied.pattern.is_empty() and denied.capability.voluntary.reason=="first_contract_not_cleared","plenty of gear cannot replace a victory")
	check(probe(genesis,{},2).get("error")=="unknown_threat" and probe(genesis,{},1.0).get("error")=="unknown_threat" and probe(genesis,{},true).get("error")=="unknown_threat","strict discrete supported tiers")
	check(not probe(genesis,{"main_hand":"made_up"},0).ok,"selected IDs must be actually owned")
	check(not probe(genesis,{"main_hand":relic.instance_id},0).ok,"wrong slot does not earn rating")
	check(not probe(genesis,{"relic_1":relic.instance_id,"relic_2":trap.instance_id},0).ok,"Items' signature-pair capacity surcharge remains in force")

	var early := fixture()
	var legacy := fixture()
	var clear := fixture()
	if not record_route(early,false,true) or not record_route(legacy,true,false) or not record_route(clear,false,false):
		quit(1)
		return
	check(early.state.outcome=="evacuated" and early.state.profile.payload.knowledge.has("first_landmark"),"actual early evacuation with secured milestone")
	check(not probe(early,strong,1).allowed,"first milestone and loot are not a first contract clear")
	check(legacy.state.outcome=="boss_victory" and legacy.state.contract_wins.has("route1"),"historical placeholder really recorded a legacy boss label")
	var old := probe(legacy,strong,1)
	check(old.ok and not old.allowed,"legacy label without Quarry-Boss rule does not unlock threat")
	check(probe(legacy,{},0).allowed,"legacy saves keep the base tier")
	check(clear.state.outcome=="boss_victory" and clear.state.graph.contract_id=="close_sluice","actual final boss replay is verified")
	var gear_missing := probe(clear,{},1)
	check(gear_missing.ok and not gear_missing.allowed and gear_missing.capability.voluntary.reason=="equipped_rating_too_low","no gear cannot choose voluntary threat even after win")
	var staff_ready := probe(clear,only_staff,1)
	check(staff_ready.ok and staff_ready.allowed and staff_ready.gear.rating==5,"ordinary staff meets exact minimum")
	check(staff_ready.pattern.tier==1 and not staff_ready.pattern.schedule.is_empty() and staff_ready.pattern.other_encounters_tier==0,"threat maps to existing Core boss tier only")
	var same_base := probe(clear,only_staff,0)
	check(same_base.allowed and same_base.pattern.schedule!=staff_ready.pattern.schedule and same_base.pattern.key!=staff_ready.pattern.key,"higher tier changes real order, remains opt-in")
	check(C.initial_state("counter","quarry_boss",staff_ready.pattern.tier).threat==1 and C.initial_state("counter","quarry_elite",1).is_empty(),"Core consumes index only for boss")
	var above_knee := probe(clear,{"main_hand":staff.instance_id,"relic_1":relic.instance_id},1)
	check(above_knee.gear.raw_rating==13 and above_knee.gear.rating==11 and above_knee.scaling_proposal.player_max_hp_bonus==2,"half marginal rating above knee before cap")
	var capped := probe(clear,strong,1)
	check(capped.gear.raw_rating>capped.gear.rating_ceiling and capped.gear.rating==capped.gear.rating_ceiling,"upstream soft knee plus finite cap")
	check(capped.scaling_proposal.player_max_hp_bonus==3 and staff_ready.scaling_proposal.player_max_hp_bonus==1,"noticeable bounded proposal for strong gear")
	check(capped.scaling_proposal.player_damage_bonus==0 and capped.scaling_proposal.enemy_hp_bonus==0 and capped.scaling_proposal.enemy_damage_bonus==0,"no proportional treadmill or attack immunity contract")
	check(capped==probe(clear,strong,1),"repeat is deterministic with no state writes")
	capped.pattern.schedule[0][0]="forged_pattern"
	check(probe(clear,strong,1).pattern.schedule[0][0]!="forged_pattern","pattern output is isolated")
	var reordered := {"relic_2":relic.instance_id,"relic_1":neutral.instance_id,"main_hand":staff.instance_id}
	check(probe(clear,reordered,1).gear.selection_digest==probe(clear,strong,1).gear.selection_digest,"slot insertion order cannot change signature")

	var active := fixture()
	var full: Array = clear.commands
	for cmd in full.slice(0,full.size()-1):
		advance(active,cmd)
	check(probe(active,strong,1).get("error")=="run_active","cannot preflight mid-battle")
	check(T.evaluate(raw,"scout",starters,full,heads(active.state),strong,1).get("error")=="unconfirmed_heads","winning plan not yet committed")
	check(T.evaluate(raw,"scout",starters,full,heads(early.state),strong,1).get("error")=="unconfirmed_heads","different historical head rejected")
	check(T.evaluate(raw,"impostor",starters,full,heads(clear.state),strong,1).get("error")=="unconfirmed_heads","different profile head rejected")
	var forged := full.duplicate(true)
	forged.back().erase("frames")
	forged.back().won = true
	check(T.evaluate(raw,"scout",starters,forged,heads(clear.state),strong,1).get("error")=="history_rejected","caller result boolean not accepted")
	var cut := full.duplicate(true)
	cut.back().frames.pop_back()
	check(T.evaluate(raw,"scout",starters,cut,heads(clear.state),strong,1).get("error")=="history_rejected","incomplete final fight cannot unlock")
	var metadata_injection := full.duplicate(true)
	metadata_injection.back().rating = 9999
	check(T.evaluate(raw,"scout",starters,metadata_injection,heads(clear.state),strong,1).get("error")=="history_rejected","rating cannot come from command metadata")

	# Existing Coordinator writes an actual journal and Store projection;
	# preflight uses exactly its replay envelopes, not a fictional win record.
	var process_args := OS.get_cmdline_user_args()
	if process_args.size()!=1:
		check(false,"pass one pre-created private temporary directory")
	else:
		var root: String = process_args[0]
		var co := Co.new()
		check(co.open_session(root,raw,"scout",starters).ok,"open actual coordinator")
		for index in full.size():
			var live: Dictionary = full[index].duplicate(true)
			live.erase("boss_rules") # Live dispatch, not caller, seals the boss rules.
			check(co.dispatch(live).ok,"persist route command %d" % index)
		var read := Store.load(root.path_join("ledger"))
		var records := []
		for i in range(1,full.size()+1):
			var event: Dictionary = bytes_to_var(FileAccess.get_file_as_bytes(root.path_join("%06d.event" % i)))
			records.append(event.data.command)
		var reopened := Co.new().open_session(root,raw,"scout")
		check(reopened.ok and reopened.outcome=="boss_victory","native journal reopens after verified victory")
		var actual := T.evaluate(raw,"scout",starters,records,read.head,strong,1)
		check(actual.ok and actual.allowed and actual.evidence==probe(clear,strong,1).evidence,"existing durable events and real checkpoint unlock next threat")

	print("THREAT POLICY: %d checks, %d failures" % [checks,failures])
	quit(0 if failures==0 else 1)
