extends SceneTree
## Separate Godot processes exercise the already-durable per-tick tape and the
## authority, not a local mock. The shell kills the prefix producer.
const C := preload("res://core/combat/fixture_combat.gd")
const S := preload("res://core/combat/signature_rules.gd")
const Co := preload("res://core/expedition/coordinator.gd")
const Items := preload("res://core/items/items.gd")
const ResourceItems := preload("res://core/items/item_resource.gd")
const Duel := preload("res://ui/duel/duel.tscn")
var checks:=0
var failures:=0
var raw:=ResourceItems.copy_v1()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",label)

func _initialize() -> void:
	call_deferred("_test")

func frame_for(t: int) -> Dictionary:
	return {"tick":t,"actor_id":C.PLAYER,"move_x":0,"move_y":1 if t in [2,3,4,5,6] else 0,
		"aim_x":1,"aim_y":0,"action_bits":C.PLACE if t==1 else 0}

func terminal(c: RefCounted, ticket: Dictionary, frames: Array) -> Dictionary:
	return c.dispatch({"kind":"battle","run_id":ticket.run_id,"node":ticket.node,
		"challenge":ticket.challenge,"frames":frames})

func old_finish_or_prefix(c: RefCounted, dir: String, mode: String) -> void:
	var lens:=Items.roll(raw,23,"cache03","angle_lens","earned_earlier").item as Dictionary
	var p: Dictionary=c.open_session(dir,raw,"signature_runner",[lens])
	check(p.ok,"new isolated profile")
	var legacy := mode in ["legacy_fixture","historical_write"]
	var base:={"kind":"launch","run_id":"equipped_run","seed":59,"archetype":"trapper","selection":{"relic_1":lens.instance_id},"insured":""}
	var forged:=base.duplicate(true)
	forged["signature_stamp"]={"policy":"signature_geometry_v1"}
	if mode!="historical_write":
		check(not c.dispatch(forged).ok,"private stamp cannot enter through client dispatch")
	var original := base.duplicate(true)
	base.boss_rules="quarry_boss_v1"
	var v: Dictionary=c._locked(base,false) if mode=="legacy_fixture" else c.dispatch(original)
	check(v.ok and v.phase=="choose" and v.loadout.rule_ids==[S.TRAP] and v.loadout.rating==8,"real item was selected and committed")
	if not v.ok: return
	var launch_event: Variant=bytes_to_var(FileAccess.get_file_as_bytes(dir.path_join("000001.event")))
	check((launch_event.data.command.has("signature_stamp"))!=legacy,"only new compatible launch carries private stamp")
	var retry: Dictionary=c.dispatch(original)
	check(retry.ok and retry.retry,"raw application launch retries the original immutable intent")
	v=c.dispatch({"kind":"enter","run_id":v.run_id,"from":v.node,"to":v.choices[0].id})
	check(v.ok and v.phase=="battle","accepted opening route")
	if not v.ok: return
	var ticket: Dictionary=c.challenge_ticket()
	check(ticket.has("combat_rules")!=legacy,"only new genuine selection has a profile in ticket")
	if not legacy:
		check(ticket.combat_rules=={"version":"signature_geometry_v1","ids":[S.TRAP]},"exact pinned companion")
		var counterfeit:=ticket.duplicate(true)
		counterfeit.combat_rules.ids=["counterpulse"]
		check(c.resume_battle(counterfeit).get("error")=="wrong_challenge","server refuses client-substituted rule ID")
		counterfeit=ticket.duplicate(true)
		counterfeit.erase("combat_rules")
		check(c.resume_battle(counterfeit).get("error")=="wrong_challenge","server refuses tempting downgrade")
	var session: Dictionary=c.resume_battle(ticket)
	check(session.ok and session.frames.is_empty(),"durable real battle opening")
	for t in range(1,16):
		check(c.record_battle_frame(frame_for(t),ticket).ok,"checkpoint accepted real prefix")
	var resumed: Dictionary=c.resume_battle(ticket)
	var ref:=C.replay("trapper",resumed.frames,ticket.encounter,0,[] if legacy else [S.TRAP])
	check(resumed.ok and resumed.frames.size()==15 and resumed.state==ref.state,"prefix checkpoint matches reducer")
	if legacy:
		check(not resumed.state.has("active_signature") and C.mine_geometry(resumed.state).shape=="disk","old selected item remains neutral")
	else:
		var g:=C.mine_geometry(resumed.state)
		check(resumed.state.active_signature==S.TRAP and g.shape=="fan" and g.armed_tick==19 and resumed.state.hp==12
			and resumed.state.enemy_hp==12,"recorded signature changes shape without damage or HP bonus")
	print("SIGNATURE TAPE ",ticket.challenge," ",Co.A.digest(resumed.frames)," ",Co.A.digest(resumed.state))
	if mode=="prefix":
		if failures != 0:
			return
		print("SIGNATURE PREFIX READY checks=",checks," failures=",failures)
		# Execute no Godot flush/exit handler once the durable prefix is written.
		while true:
			OS.delay_msec(1000)

func recover(c: RefCounted, dir: String, legacy: bool) -> void:
	var before:=FileAccess.get_sha256(dir.path_join("000001.event"))
	var opened: Dictionary=c.open_session(dir,raw,"signature_runner")
	check(opened.ok and opened.phase=="battle" and opened.battle_resumable,"new process opens prior journal without migration")
	if not opened.ok: return
	var ticket: Dictionary=c.challenge_ticket()
	var actual: Dictionary=c.resume_battle(ticket)
	if not actual.ok:
		check(false,"resume tape: "+actual.error)
		return
	var reference:=C.replay("trapper",actual.frames,ticket.encounter,0,[] if legacy else [S.TRAP])
	check(actual.frames.size()==15 and reference.ok and actual.state==reference.state,"exact prefix re-evaluated in new process")
	print("SIGNATURE TAPE ",ticket.challenge," ",Co.A.digest(actual.frames)," ",Co.A.digest(actual.state))
	if legacy:
		check(not ticket.has("combat_rules") and before==FileAccess.get_sha256(dir.path_join("000001.event")),"legacy challenge/command retain original bytes")
		return
	var duel: Control=Duel.instantiate()
	check(duel.begin_challenge(ticket,actual.frames,func(f: Dictionary) -> Dictionary: return c.record_battle_frame(f,ticket)),"Duel accepts server-certified signature and tape")
	# The component receives an immutable copy, not a shared caller dictionary.
	var exposed: Dictionary=c.challenge_ticket()
	exposed.combat_rules.ids.clear()
	check(c.challenge_ticket().combat_rules.ids==[S.TRAP],"caller cannot mutate authoritative companion")
	root.add_child(duel)
	duel.set_physics_process(false)
	check(duel.snapshot==actual.state and duel.arena.signature_mine_view().warmup_left==4,"resumed Duel displays remaining warmup")
	var next_for_t16:=frame_for(16)
	var next_state: Dictionary=C.step(actual.state,next_for_t16).state
	check(duel.advance_seconds(1.0/C.HZ)==1 and duel.last_frame==next_for_t16 and duel.snapshot==next_state,
		"next accepted UI tick extends precisely the same state")
	var known: Dictionary=c.resume_battle(ticket)
	check(known.ok and known.frames.size()==16 and known.state==duel.snapshot,"authority and resumed UI agree after new disk write")
	var recovery: Dictionary=c.resume_battle(ticket)
	var cur: Dictionary=recovery.state
	var all: Array=recovery.frames
	var fan_damage:=0
	while cur.outcome=="running" and cur.tick<300:
		var f:=frame_for(cur.tick+1)
		var tested:=C.step(cur,f)
		check(c.record_battle_frame(f,ticket).ok,"append exact legal frame without rewriting the prefix")
		for e: Dictionary in tested.events:
			if e.kind=="damage" and S.TRAP in e.tags:
				fan_damage+=e.amount
		all.append(f)
		cur=tested.state
	check(fan_damage==6 and cur.outcome=="death","genuine new lobe hits once for unchanged six HP; passive outcome remains death")
	var wrong: Array=all.duplicate(true)
	wrong[2].aim_x=-1
	check(terminal(c,ticket,wrong).get("error")=="battle_progress_mismatch","mismatched client transcript cannot settle")
	var claimed:=terminal(c,ticket,all)
	check(claimed.ok and claimed.outcome=="dead" and claimed.contract_wins.is_empty(),"exact verified replay alone settles")
	duel.queue_free()
	await process_frame

func _test() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(2)
		return
	var c:=Co.new()
	if args[1] in ["prefix","legacy_fixture","historical_write"]:
		old_finish_or_prefix(c,args[0],args[1])
	else:
		await recover(c,args[0],args[1] in ["legacy_reopen","historical_read"])
	print("EXPEDITION SIGNATURE LIVE ",args[1]," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
