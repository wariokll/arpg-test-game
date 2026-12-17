extends SceneTree

const Meta := preload("res://core/meta/expedition.gd")
const Items := preload("res://core/items/items.gd")
var raw: Dictionary
var failures := 0
var checks := 0

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		printerr("FAIL: ",label)
		failures += 1

func item(run_id: String, seed_value: int, drop: String, base: String) -> Dictionary:
	return Items.roll(raw,seed_value,drop,base,run_id).item

func cmd(pair: Dictionary, run_id: String, id: String, kind: String, body := {}) -> Dictionary:
	return {"id":id,"profile_id":pair.profile.payload.id,"run_id":run_id,
		"profile_rev":pair.profile.revision,"run_rev":pair.run.revision,"kind":kind,"body":body}

func attempt(pair: Dictionary, op: Dictionary) -> Dictionary:
	return Meta.propose(raw,pair.profile,pair.run,op)

func reject(pair: Dictionary, op: Dictionary, reason: String) -> void:
	var result := attempt(pair,op)
	expect(not result.ok and result.get("error") == reason and not result.has("profile"),reason)

func _initialize() -> void:
	raw = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../data/items/catalog_v1.json")))
	var tool := item("stash",2,"alpha","trail_staff")
	var relic := item("stash",2,"beta","echo_seal")
	var start := Meta.new_pair(raw,"tester",[tool,relic])
	expect(start.ok and start.profile.schema != start.run.schema,"separate versioned slots")
	expect(not Meta.new_pair(raw,"tester",[tool,tool]).ok,"duplicate starter rejected")
	var plan := {"seed":21,"selection":{"main_hand":tool.instance_id,"relic_1":relic.instance_id},"insured":tool.instance_id}
	var preview := Meta.preview(raw,start.profile,plan)
	expect(preview.ok and preview.risk.instance_id == relic.instance_id,"insured item excluded")
	var illegal := plan.duplicate(true)
	illegal.insured = "some_other_item"
	expect(not Meta.preview(raw,start.profile,illegal).ok,"insurance must be deployed")
	var launch := cmd(start,"sortie1","start1","launch",plan)
	var a := attempt(start,launch)
	expect(a.ok and a.receipt.outcome.risk == preview.risk and start.run.payload.stage == "hub","preview matches launch; input unchanged")
	var repeat_launch := attempt(a,launch)
	expect(repeat_launch.retry and repeat_launch.run == a.run and repeat_launch.receipt == a.receipt,"retry no new revision")
	var reroll := launch.duplicate(true)
	reroll.body.seed += 1
	reject(a,reroll,"op_id_conflict")
	reject(a,cmd(start,"sortie1","wrong-revision","evacuate"),"stale_revision")
	reject(a,cmd(a,"another","wrong-run","evacuate"),"wrong_run")
	var wrong_profile := cmd(a,"sortie1","cross-profile","evacuate")
	wrong_profile.profile_id = "outsider"
	reject(a,wrong_profile,"op_identity")
	var outsiders := Meta.new_pair(raw,"outsider")
	expect(not Meta.propose(raw,outsiders.profile,a.run,wrong_profile).ok,"foreign snapshot pair")
	expect(not Meta.propose(raw,start.profile,a.run,launch).ok,"mixed checkpoint")
	var damaged: Dictionary = a.profile.duplicate(true)
	damaged.payload.repair_charges = 999
	expect(not Meta.propose(raw,damaged,a.run,launch).ok,"altered envelope rejected")
	reject(a,cmd(a,"sortie2","concurrent","launch",plan),"run_busy_or_reused")
	var first := item("sortie1",21,"left","angle_lens")
	var second := item("sortie1",21,"right","echo_seal")
	var landmark := cmd(a,"sortie1","landmark1","landmark",{"options":[first,second],"choice":first.instance_id})
	var dup: Dictionary = landmark.duplicate(true)
	dup.body.options[1] = first
	reject(a,dup,"claimed_drop")
	expect(not a.run.payload.seen.has(first.instance_id),"failed operation has no effects")
	var m := attempt(a,landmark)
	expect(m.ok and m.profile.payload.owned.has(first.instance_id) and not m.profile.payload.owned.has(second.instance_id),"exactly chosen reward")
	expect(m.profile.payload.knowledge == {"first_landmark":true} and m.run.payload.stage == "beyond_landmark","knowledge secured immediately without boss")
	expect(m.profile.payload.owned.size()==3 and a.profile.payload.owned.size()==2,"collection immutable")
	reject(m,cmd(m,"sortie1","reclaim","found",{"item":second}),"claimed_drop")
	reject(m,cmd(m,"sortie1","repeat-land","landmark",landmark.body),"landmark_shape_or_stage")
	var extra := item("sortie1",21,"elite","wayfarer_token")
	var foreign := item("sortie2",21,"elite","wayfarer_token")
	reject(m,cmd(m,"sortie1","foreign-loot","found",{"item":foreign}),"foreign_drop")
	reject(m,cmd(m,"sortie1","wrong-seed","found",{"item":item("sortie1",2,"elite","wayfarer_token")}),"foreign_drop")
	var forged: Dictionary = extra.duplicate(true)
	forged.rule_ids = ["counterpulse"]
	expect(not attempt(m,cmd(m,"sortie1","forged","found",{"item":forged})).ok,"item validated by Items")
	var f := attempt(m,cmd(m,"sortie1","beyond","found",{"item":extra}))
	expect(f.ok and f.profile == m.profile and f.run.revision == m.run.revision+1,"found loot modifies run only")
	reject(f,cmd(f,"sortie1","duplicate","found",{"item":extra}),"claimed_drop")
	# Both are legitimate item-domain rolls with one logical drop identity.
	var other_roll := item("sortie1",21,"elite","angle_lens")
	expect(Items.check_instance(raw,other_roll).ok and other_roll.instance_id==extra.instance_id and other_roll!=extra,"valid alternate base shares drop identity")
	reject(f,cmd(f,"sortie1","alt-new-op","found",{"item":other_roll}),"claimed_drop")
	reject(f,cmd(m,"sortie1","beyond","found",{"item":other_roll}),"op_id_conflict")
	expect(f.run.payload.pending[extra.instance_id]==extra,"first accepted roll remains authoritative")
	var competing := attempt(m,cmd(m,"sortie1","competing","found",{"item":other_roll}))
	expect(competing.ok and Meta.matches_base(m.profile,m.run,competing) and not Meta.matches_base(f.profile,f.run,competing),"stale raw pair cannot publish conflicting proposal against newer heads")
	var later_fork := attempt(competing,cmd(competing,"sortie1","fork-exit","evacuate"))
	expect(f.profile.revision==competing.profile.revision and f.run.revision==competing.run.revision and not Meta.matches_base(f.profile,f.run,later_fork),"same revisions but divergent content cannot publish")
	var stale_run := cmd(f,"sortie1","only-run-stale","evacuate")
	stale_run.run_rev -= 1
	reject(f,stale_run,"stale_revision")
	var stale_profile := cmd(f,"sortie1","only-profile-stale","evacuate")
	stale_profile.profile_rev -= 1
	reject(f,stale_profile,"stale_revision")
	var wrong_version: Dictionary = f.run.duplicate(true)
	wrong_version.schema = "run_v99"
	expect(not Meta.propose(raw,f.profile,wrong_version,stale_run).ok,"unknown run schema rejected")
	var before_reordered := launch.duplicate(true)
	before_reordered.body = {"insured":plan.insured,"selection":plan.selection,"seed":21}
	expect(attempt(f,before_reordered).retry,"command key insertion order does not change idempotency")
	var evac := attempt(f,cmd(f,"sortie1","leave","evacuate"))
	expect(evac.run.payload.stage=="evacuated" and evac.receipt.outcome.secured_now==[extra.instance_id] and evac.receipt.outcome.wear.is_empty(),"evacuation secures pending")
	expect(evac.profile.payload.owned.size()==4 and evac.profile.payload.knowledge=={"first_landmark":true},"no unearned boss achievements")
	var die := cmd(f,"sortie1","perish","die")
	var d := attempt(f,die)
	expect(d.receipt.outcome.lost==[extra.instance_id] and d.run.payload.pending.is_empty() and not d.profile.payload.owned.has(extra.instance_id),"death loses unsecured loot")
	expect(d.profile.payload.owned.size()==3 and d.profile.payload.owned[first.instance_id]==first and d.profile.payload.knowledge==m.profile.payload.knowledge,"death preserves trophy, owned collection and knowledge")
	expect(d.profile.payload.wear.size()==1 and d.profile.payload.wear[relic.instance_id]==preview.risk and d.receipt.outcome.wear == preview.risk,"death applies one previewed change")
	var affected: Dictionary = preview.risk
	expect(affected.to == affected.from - 1 and d.profile.payload.owned[relic.instance_id] == relic and relic.rule_ids==["counterpulse"],"one numeric point, no signature mutation")
	var retry := attempt(d,landmark)
	expect(retry.retry and retry.receipt == m.receipt and retry.run == d.run and retry.profile == d.profile,"delayed retry returns original receipt and latest state")
	retry.profile.payload.owned.clear()
	retry.receipt.outcome.clear()
	expect(d.profile.payload.owned.size()==3 and d.run.payload.journal.landmark1.receipt.outcome.has("secured"),"retry response isolated")
	expect(attempt(d,die).retry,"death retry is idempotent")
	reject(d,cmd(d,"sortie1","repeat-death","die"),"not_exploring")
	reject(d,cmd(d,"sortie1","reuse-run","launch",plan),"run_busy_or_reused")
	var worn_plan := Meta.preview(raw,d.profile,plan)
	var differences := 0
	for i in relic.explicit_rolls.size():
		var before: Dictionary = relic.explicit_rolls[i]
		var after: Dictionary = worn_plan.loadout.effective_rolls[relic.instance_id][i]
		if before != after:
			differences += 1
			expect(before.affix_id==affected.affix_id and after.value==affected.to,"effective roll drops only named affix")
	expect(differences==1 and worn_plan.loadout.rule_ids==["counterpulse"] and worn_plan.risk.is_empty(),"worn view preserves rules and no new eligible item")
	var repair_cmd := cmd(d,"sortie1","recover","repair",{"instance_id":relic.instance_id})
	var repaired := attempt(d,repair_cmd)
	expect(repaired.profile.payload.repair_charges==0 and repaired.profile.payload.wear.is_empty(),"hub repair costs one charge")
	expect(attempt(repaired,repair_cmd).retry and Meta.preview(raw,repaired.profile,plan).loadout.effective_rolls[relic.instance_id]==relic.explicit_rolls,"repair no double debit, exact recovery")
	var empty := attempt(d,cmd(d,"empty","training","launch",{"seed":0,"selection":{},"insured":""}))
	expect(empty.ok and empty.receipt.outcome.risk.is_empty(),"empty loadout can launch even after death")
	var empty_death := attempt(empty,cmd(empty,"empty","empty-death","die"))
	expect(empty_death.ok and empty_death.receipt.outcome.wear.is_empty() and empty_death.profile.payload.wear==d.profile.payload.wear,"zero-eligible death creates no artificial loss")
	var early := attempt(a,cmd(a,"sortie1","early","evacuate"))
	expect(early.profile.payload.knowledge.is_empty() and early.receipt.outcome.secured_now.is_empty() and early.profile.payload.repair_charges==1,"first-room exit grants no landmark/boss/repair charge")
	var early_drop := item("sortie1",21,"first-room","wayfarer_token")
	var room := attempt(a,cmd(a,"sortie1","early-drop","found",{"item":early_drop}))
	var flee := attempt(room,cmd(room,"sortie1","chicken","evacuate"))
	expect(flee.profile.payload.owned.has(early_drop.instance_id) and flee.profile.payload.knowledge.is_empty(),"first-room strategy earns actual drop, never fake progress")
	var insured_plan := {"seed":0,"selection":{"main_hand":tool.instance_id},"insured":tool.instance_id}
	var insured := attempt(early,cmd(early,"solo","insured-launch","launch",insured_plan))
	var insured_dead := attempt(insured,cmd(insured,"solo","insured-death","die"))
	expect(insured_dead.ok and insured_dead.profile.payload.wear.is_empty(),"insured-only loadout takes no wear")
	if failures==0:
		print("META PASS checks=%d" % checks)
	quit(1 if failures else 0)
