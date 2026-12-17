extends SceneTree
const R := preload("res://training/expedition_v2_route/route_trial.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const V := preload("res://core/skills/skill_frames_v2.gd")
const W := preload("res://core/world/expedition_graph.gd")
var checks:=0
var failures:=0

func expect(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",what)

func make_base(scope:Dictionary)->Dictionary:
	var context:={"profile_id":scope.profile_id,"origin":scope.origin,"ticket_scope":scope.challenge,
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":scope.manifest_sha}
	var lock:=V.validate_lock(scope.stamp,context,scope.stamp.sha)
	var s:=C.initial_state(scope.origin,scope.encounter)
	var raw:=PackedByteArray()
	var held:=0
	while s.outcome=="running" and s.tick<720:
		var tick:int=s.tick+1
		var bits:=0
		if scope.origin=="counter":
			var zone:=C.hazard(s)
			if s.phase=="warning" and tick==zone.from_tick:
				bits=C.GUARD
			elif tick<s.riposte_until:
				bits=C.LIGHT
		elif s.phase=="approach" and s.mine_placed<0 and s.enemy_x>500 and tick>=s.mine_ready:
			bits=C.PLACE
		var desired:int={0:0,C.LIGHT:1,C.GUARD:4,C.PLACE:4}[bits]
		var slot:=desired if held==0 else held
		var edge:=V.NONE
		var actual:=0
		if held==0 and desired!=0:
			edge=V.PRESS
			actual=bits
		elif held!=0:
			if held==desired:
				edge=V.HOLD
				actual=C.LIGHT if held==V.SHARED_LIGHT else 0
			else:
				edge=V.RELEASE
		var wire:={"version":2,"tick":tick,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,
			"action_slot":slot,"edge":edge}
		var payload:=V.encode(wire,lock,tick,held)
		if payload.is_empty():
			expect(false,"control frame invalid")
			break
		raw.append_array(payload)
		held=0 if edge==V.RELEASE else slot
		s=C.step(s,{"tick":tick,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":actual}).state
	return {"tape":raw,"state":s}

func raw_hash(data:PackedByteArray)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(data)
	return h.finish().hex_encode()

func route(origin:String,seed_value:int)->void:
	var instance:=R.new()
	var slots:=["","guard","","stone_debt"] if origin=="counter" else ["","mine","","return_thread"]
	var profile:="draft_"+origin
	expect(instance.initial_launch("expedition_journal_v2",profile,"quarry-v2-golden",seed_value,origin,slots,
		"explicit_fixture_no_gear").get("error")=="launch_contract","no old schema admitted")
	expect(instance.initial_launch(R.FORMAT,profile,"quarry-v2-golden",seed_value,origin,slots,"real_equipped").get("error")=="launch_contract","no implicit gear downgrade")
	var started:=instance.initial_launch(R.FORMAT,profile,"quarry-v2-golden",seed_value,origin,slots,"explicit_fixture_no_gear")
	expect(started.get("ok",false),"fresh explicit lab launch")
	if not started.ok: return
	var first:String=started.next[0].id
	var graph:=W.for_run("quarry-v2-golden",seed_value)
	expect(started.node==graph.start and first==graph.nodes.landing.next[0],"real generated route")
	expect(instance.enter(started.route_head,"breach").get("error")=="route_edge" and instance.view()==started,"no direct jump")
	var battle:=instance.enter(started.route_head,first)
	expect(battle.get("ok",false) and battle.phase=="battle","ingress begins authoritative fixture: " + str(battle))
	if not battle.ok: return
	for target:String in [first,"spillway"]:
		if target!=first:
			if not graph.nodes.has(target):
				break
			var prev:=instance.view()
			battle=instance.enter(prev.route_head,target)
			expect(battle.get("ok",false),"enabled crossing")
		if not battle.ok: return
		var scope:Dictionary=battle.scope
		expect(scope.encounter=="fixture" and scope.slots==["",slots[1],"",""] and battle.slots==slots,"route freezes ordinals, boss ability masked before boss")
		var badslot:=PackedByteArray([2,1,0,1,49,6,1])
		expect(instance.settle(scope,badslot).get("error")=="empty_slot" and instance.view()==battle,"not yet enabled")
		var base:=make_base(scope)
		expect(base.state.outcome=="victory","independent base control wins")
		var raw:PackedByteArray=base.tape
		expect(instance.observe(scope,raw).get("state")==base.state,"identical V2 and core snapshots")
		var bogus:=scope.duplicate(true)
		bogus["outcome"]="victory"
		expect(instance.settle(bogus,raw).get("error")=="wrong_attempt" and instance.view()==battle,"UI cannot claim outcome")
		expect(instance.settle(scope,raw.slice(0,7)).get("error")=="nonterminal" and instance.view()==battle,"nonterminal no route move")
		var settled:=instance.settle(scope,raw)
		expect(settled.get("ok",false) and settled.receipt.outcome=="victory","route follows verified terminal")
		var after:=instance.view()
		var again:=instance.settle(scope,raw)
		expect(again.get("duplicate",false) and again.receipt==settled.receipt and instance.view()==after,"identical retry same result and head")
		if target==first:
			var beacon:=instance.enter(after.route_head,"beacon")
			expect(beacon.get("phase")=="beacon_no_rewards","real landmark but no economy")
			expect(instance.settle({},raw).get("error")=="wrong_attempt" and instance.view()==beacon,"empty landmark scope does not disclose prior receipt by submit")
			expect(instance.settle(scope,raw).get("error")=="wrong_attempt" and instance.view()==beacon,"prior battle scope cannot settle at landmark")
			expect(instance.enter(beacon.route_head,"breach").get("error")=="route_edge","explicit exit of fixture landmark")
			expect(instance.leave_beacon(beacon.route_head).get("phase")=="choose","continues from real landmark")
	var prev:=instance.view()
	var boss:=instance.enter(prev.route_head,"breach")
	expect(boss.get("ok",false) and boss.scope.slots==slots and boss.scope.encounter=="quarry_boss","same kit active at real boss")
	if not boss.ok: return
	var label:="debt" if origin=="counter" else "thread"
	var path: String=get_script().resource_path.get_base_dir().path_join("fixtures/staged_route/"+label+".hex")
	var raw:=FileAccess.get_file_as_string(path).strip_edges().hex_decode()
	var expected_sha:="1a6e96b7b1e3da555fc9dabff3a3c8db8e473bb26b3056cb47cccf47b0398291" if origin=="counter" \
		else "45662af30ecebb894ef7c514c3cdb946f376e5aad65ff18015c42776f5ba6f27"
	expect(raw_hash(raw)==expected_sha,"unchanged independently accepted scoped frame fixture")
	expect(instance.settle(boss.scope,raw.slice(0,raw.size()-7)).get("error")=="nonterminal","can't settle before terminal")
	var final:=instance.settle(boss.scope,raw)
	expect(final.get("ok",false) and final.receipt.outcome=="victory" and final.receipt.tick==(607 if origin=="counter" else 599),"real boss result")
	expect(instance.view().phase=="victory_no_rewards","no economic side effect")
	expect(instance.enter(instance.view().route_head,"lift").get("error")=="route_edge","terminal route immutable")
	print("ROUTE V2 ",origin," ", seed_value," ",instance.view().phase," ",final.get("receipt",{}).get("tick",-1))

func idle(leave_disk:bool,max_ticks:int)->PackedByteArray:
	var state:=C.initial_state("counter")
	var raw:=PackedByteArray()
	for t in range(1,max_ticks+1):
		if state.outcome!="running": break
		var zone:=C.hazard(state)
		var mx:=0
		if leave_disk and not zone.is_empty() and C.contains(zone,state.x,state.y):
			mx=1 if zone.x<0 else -1
		var axes:=40 if mx==0 else (41 if mx>0 else 39)
		raw.append_array(PackedByteArray([2,t&255,t>>8,1,axes,0,0]))
		state=C.step(state,{"tick":t,"actor_id":1,"move_x":mx,"move_y":0,"aim_x":0,"aim_y":0,"action_bits":0}).state
	return raw

func no_reward_paths()->void:
	var slots:=["","guard","","stone_debt"]
	var r:=R.new()
	var a:=r.initial_launch(R.FORMAT,"draw_draft","quarry-v2-golden",0,"counter",slots,"explicit_fixture_no_gear")
	var b:=r.enter(a.route_head,a.next[0].id)
	var draw_tape:=idle(true,3600)
	var drawn:=r.settle(b.scope,draw_tape)
	expect(drawn.get("receipt",{}).get("outcome")=="draw" and drawn.receipt.tick==3600 and r.view().phase=="draw_no_rewards","full genuine draw is not victory")
	var retry:=r.retry_draw(r.view().route_head)
	expect(retry.get("ok",false) and retry.scope.attempt==2 and retry.scope.challenge!=b.scope.challenge,"draw allocates fresh challenge")
	if retry.ok:
		var old:=r.view()
		expect(r.settle(b.scope,draw_tape).get("error")=="wrong_attempt" and r.view()==old,"old terminal tape cannot settle new attempt")
		var died:=r.settle(retry.scope,idle(false,3600))
		expect(died.get("receipt",{}).get("outcome")=="death" and r.view().phase=="dead_no_rewards","a death closes without loot")
		expect(r.retry_draw(r.view().route_head).get("error")=="no_draw","no retry-as-draw after death")

func evac_no_replay()->void:
	var r:=R.new()
	var a:=r.initial_launch(R.FORMAT,"evac_draft","quarry-v2-golden",0,"counter",["","guard","","stone_debt"],"explicit_fixture_no_gear")
	var b:=r.enter(a.route_head,a.next[0].id)
	var raw:PackedByteArray=make_base(b.scope).tape
	expect(r.settle(b.scope,raw).get("receipt",{}).get("outcome")=="victory","evac setup")
	var beacon:=r.enter(r.view().route_head,"beacon")
	var after:=r.leave_beacon(beacon.route_head)
	var end:=r.enter(after.route_head,"lift")
	expect(end.get("phase")=="evacuated_no_rewards","real lift closes without rewards")
	expect(r.settle({},raw).get("error")=="wrong_attempt" and r.view()==end,"empty scope invalid after evacuation")
	expect(r.settle(b.scope,raw).get("error")=="wrong_attempt" and r.view()==end,"old scope invalid after evacuation")

func _initialize()->void:
	route("counter",0)
	route("trapper",1)
	no_reward_paths()
	evac_no_replay()
	print("V2 ROUTE REHEARSAL checks=%d failures=%d"%[checks,failures])
	quit(0 if failures==0 else 1)
