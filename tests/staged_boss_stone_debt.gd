extends SceneTree
const D:=preload("res://training/boss_debt/debt_replay.gd")
const B:=preload("res://training/expedition_v2_stage/boundary.gd")
const Old:=preload("res://training/expedition_v2_stage/boss_replay.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
var checks:=0
var failed:=0

func expect(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL: ",why)
func _initialize()->void: call_deferred("_test")
func ticket(tier:int, kit:Array=["","guard","","stone_debt"], manifest:String="")->Array:
	if manifest=="": manifest=D.manifest()
	var mark:Dictionary=B.new_profile("debt_gate",B.CREATE_MODE).marker
	var entitled:={"profile_id":"debt_gate","origin":"counter","manifest_sha":manifest,
		"graph_sha":"c".repeat(64),"eligible_ids":V.REGISTRY_WHITELIST.counter}
	var launch:=B.freeze_launch(mark,entitled,{"run_id":"quarry_debt","slots":kit})
	var attempt:={"run_id":"quarry_debt","node":"heart","attempt":1,"route_head_sha":"a".repeat(64),
		"encounter":"quarry_boss","threat":tier}
	var issued:=B.issue(mark,launch.launch,launch.launch_sha,manifest,attempt)
	return [mark,launch.launch,launch.launch_sha,attempt,issued.ticket]

class Sim:
	var args:Array
	var lock:V.Lock
	var s:Dictionary
	var data:=PackedByteArray()
	var effects:Array=[]
	var events:Array=[]
	var error:=""
	func _init(packet:Array):
		args=packet
		var opened:=D.start(args[0],args[1],args[2],args[3],args[4])
		if not opened.ok:
			error=opened.error
			return
		lock=opened.lock
		s=opened.state
	func tick(command:=0, move:=Vector2i.ZERO, aim:=Vector2i.RIGHT)->bool:
		var f:Dictionary={"version":2,"tick":s.boss.tick+1,"actor_id":1,"move_x":move.x,"move_y":move.y,
			"aim_x":aim.x,"aim_y":aim.y,"action_slot":command,"edge":V.PRESS if command else V.NONE}
		if s.pressed:
			f.action_slot=s.pressed
			f.edge=V.HOLD if command==s.pressed else V.RELEASE
		var raw:=V.encode(f,lock,f.tick,s.pressed)
		var next:=D.advance(s,lock,raw)
		if not next.ok:
			error=next.error
			return false
		s=next.state
		data.append_array(raw)
		for e in next.effects: effects.append([s.boss.tick,e])
		events=next.events
		return true
	func clone()->Sim:
		var out:=Sim.new(args)
		out.s=s.duplicate(true)
		out.data=data.duplicate()
		out.effects=effects.duplicate(true)
		out.events=events.duplicate(true)
		return out

func verify(r:Sim,terminal_only:=false)->Dictionary:
	return D.replay(r.args[0],r.args[1],r.args[2],r.args[3],r.args[4],r.data,terminal_only)

func wait_phase(s:Sim,phase:String,limit:=145)->bool:
	for i in limit:
		if s.s.boss.phase==phase: return true
		if not s.tick(): return false
	return false

func policy(a:Sim, attack:=true)->bool:
	var s:Dictionary=a.s.boss
	var zone:=C.hazard(s)
	var next:int=s.tick+1
	var intended:=0
	if s.phase=="warning" and next==zone.from_tick and C.contains(zone,s.x,s.y):
		intended=4
	elif attack and next<s.riposte_until and s.phase!="active":
		intended=V.SHARED_LIGHT
	var aim:=Vector2i(signi(s.enemy_x-s.x),signi(s.enemy_y-s.y))
	if aim==Vector2i.ZERO: aim=Vector2i.RIGHT
	return a.tick(intended,Vector2i.ZERO,aim)

func original_parry(tier:int)->Sim:
	var a:=Sim.new(ticket(tier))
	if not wait_phase(a,"warning"): return a
	var z:=C.hazard(a.s.boss)
	while a.s.boss.tick<z.from_tick-1: a.tick()
	if a.tick(4): a.tick()
	return a

func proof_case(tier:int)->void:
	var debt:=original_parry(tier)
	var trade:=debt.clone()
	var before:=debt.s.duplicate(true)
	var plan:=D.preview(debt.s)
	expect(debt.s==before and plan.available and plan.mode=="bank" and plan.cost==2,
		"read-only preview needs actual successful parry and its unspent reply")
	expect(debt.tick(6) and trade.tick(V.SHARED_LIGHT),"same safe frame chooses bank or original melee follow-up")
	expect(debt.s.boss.enemy_hp==30 and trade.s.boss.enemy_hp==24 and debt.s.energy==4 and debt.s.boss.riposte_until==0,
		"bank forfeits six actual boss damage and pays two charge")
	expect(debt.tick(6) and debt.s.energy==4 and debt.effects.size()==1,"HOLD keeps single bank edge")
	debt.tick()
	var failed_spend:=debt.clone()
	var declined:=debt.clone()
	var denied:=D.preview(failed_spend.s)
	expect(not denied.available and denied.reason=="already_committed","locked-active/recovery attack cannot be delayed")
	expect(failed_spend.tick(6,Vector2i.DOWN) and declined.tick(0,Vector2i.DOWN)
		and failed_spend.s.boss==declined.s.boss and failed_spend.s.boss.y==24 and failed_spend.s.bank_until>0
		and failed_spend.effects.back()[1]=="debt_unavailable","unavailable spend keeps movement, debt and boss geometry")

	var approached:=wait_phase(debt,"approach")
	expect(approached,"original recovery finishes before delayed approach")
	if not approached:return
	expect(D.preview(debt.s).reason=="out_of_reach","cannot freeze a farther boss")
	for i in 40:
		if D.preview(debt.s).available: break
		debt.tick()
	var candidate:=D.preview(debt.s)
	expect(candidate.available and candidate.mode=="spend" and candidate.cost==0,"existing paid debt is now eligible at radius boundary")
	if not candidate.available:return
	var control:=debt.clone()
	var start_pos:=Vector2i(debt.s.boss.enemy_x,debt.s.boss.enemy_y)
	var at:int=debt.s.boss.tick+1
	expect(debt.tick(6) and control.tick() and debt.s.hold_until==at+D.Hold
		and debt.s.energy==4 and debt.s.bank_until==0,"one spend creates an exact elapsed hold, no second fee")
	for i in range(D.Hold-1):
		debt.tick()
		control.tick()
		expect(Vector2i(debt.s.boss.enemy_x,debt.s.boss.enemy_y)==start_pos,"actual motion frozen during approach")
	debt.tick()
	control.tick()
	expect(Vector2i(debt.s.boss.enemy_x,debt.s.boss.enemy_y)!=start_pos,"enemy resumes exactly at the exclusive end")
	expect(wait_phase(debt,"warning"),"delayed real boss still warns")
	while control.s.boss.tick<debt.s.boss.tick:control.tick()
	var slow:=C.hazard(debt.s.boss)
	var usual:=C.hazard(control.s.boss)
	var d0:=slow.duplicate()
	var d1:=usual.duplicate()
	for x in ["from_tick","until_tick"]:
		d0.erase(x); d1.erase(x)
	expect(d0==d1 and slow.from_tick==usual.from_tick+D.Hold and slow.until_tick==usual.until_tick+D.Hold and debt.s.boss.pattern==control.s.boss.pattern,
		"actual threat geometry and phase identical; duration unchanged, exactly ten more ticks")
	while debt.s.boss.tick<usual.from_tick-1:
		debt.tick()
		control.tick()
	expect(debt.tick() and control.tick() and debt.s.boss.hp==12 and control.s.boss.hp==6,
		"at original hit time staged delay buys a real turn window; unchanged attack costs six")
	var away:=Vector2i.LEFT if slow.shape=="strip" and slow.half_x<slow.half_y else Vector2i.DOWN
	for i in 10: debt.tick(0,away)
	expect(debt.s.boss.hp==12,"using the extra time to leave the exact telegraph actually avoids damage")
	var prefix:=verify(debt)
	expect(prefix.ok and prefix.state==debt.s and prefix==verify(debt),"paid path replays the fixed V2 prefix")
	print("STONE DEBT TIER %d bank_cost_damage=6 original_hit=%d delayed_hit=%d no_spend=%d spend=%d"%
		[tier,usual.from_tick,slow.from_tick,control.s.boss.hp,debt.s.boss.hp])
	while debt.s.boss.outcome=="running" and debt.s.boss.tick<1600:
		if not policy(debt): break
	var proof:=verify(debt,true)
	expect(proof.ok and proof.state==debt.s and proof.state.boss.outcome=="victory","original core and boss still finish into real victory")
	if proof.ok:
		var h:=HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(debt.data)
		var wire:=h.finish().hex_encode()
		expect(proof.state.boss.tick==[607,606][tier]
			and proof.proof_sha==["755e7055272e4eaae67b701b1cf5b96bc47c22755dd4e5100dafd9b25c095328",
				"5ebf8ca8ac9cadcab38917d41a5ff69f720a35f46ade9bc3123845fc2cc032bc"][tier]
			and wire==["1a6e96b7b1e3da555fc9dabff3a3c8db8e473bb26b3056cb47cccf47b0398291",
				"8f6e3705d4d991f23a2503b35e98514b94bb56ab6eaaa6083d8c9b58fb64bf20"][tier],
			"frozen proof and canonical seven-byte framed action tape")
		print("STONE DEBT TERMINAL tier=%d tick=%d proof=%s wire=%s"%[tier,proof.state.boss.tick,proof.proof_sha,wire])
	expect(D.replay(debt.args[0],debt.args[1],debt.args[2],debt.args[3],debt.args[4],
		debt.data+PackedByteArray([2,0,0,1,40,0,0])).error=="post_terminal_frame","post-terminal input rejected")

func edges(tier:int)->void:
	var unearned:=Sim.new(ticket(tier))
	var normal:=unearned.clone()
	var readonly:=unearned.s.duplicate(true)
	var early:=D.preview(unearned.s)
	expect(early.reason=="requires_live_riposte" and unearned.s==readonly,"press-time without parry cannot reserve control")
	expect(unearned.tick(6,Vector2i.DOWN) and normal.tick(0,Vector2i.DOWN) and unearned.s.boss==normal.s.boss
		and unearned.s.energy==6,"failed PRESS doesn't remove normal movement")
	var raw:=original_parry(tier)
	var deadline:int=raw.s.earned_until
	while raw.s.boss.tick<deadline-2: raw.tick()
	expect(D.preview(raw.s).available and D.preview(raw.s).tick==deadline-1,"last legal actual riposte tick")
	raw.tick()
	expect(not D.preview(raw.s).available and D.preview(raw.s).tick==deadline and D.preview(raw.s).reason=="requires_live_riposte",
		"expired earned status is not free")
	var banked:=original_parry(tier)
	banked.tick(6)
	var expires:int=banked.s.bank_until
	banked.tick()
	while banked.s.boss.tick<expires-2:
		if not policy(banked,false):break
	var before:=banked.s.duplicate(true)
	var last:=D.preview(banked.s)
	expect(last.tick==expires-1 and last.mode=="spend" and not last.expired and banked.s==before,"last tick still projects the stored debt")
	policy(banked,false)
	before=banked.s.duplicate(true)
	var expired:=D.preview(banked.s)
	expect(expired.tick==expires and expired.expired and expired.mode=="bank" and expired.reason=="cooldown"
		and expired.ready_at==expires+D.Cooldown and banked.s==before,"exact expiry has the same next-tick blocked cooldown projection")
	var without:=banked.clone()
	expect(banked.tick(6,Vector2i.DOWN) and without.tick(0,Vector2i.DOWN) and banked.s.boss==without.s.boss
		and banked.s.bank_until==0 and banked.s.ready_at==expired.ready_at and banked.effects[-2]==[expires,"debt_expired"],
		"expiry commit equals projection and never eats movement")
	banked.tick()
	while banked.s.boss.tick<expired.ready_at-2:
		if not policy(banked,false):break
	var terminal_cooldown:=D.preview(banked.s)
	expect(terminal_cooldown.tick==expired.ready_at-1 and terminal_cooldown.reason=="cooldown","last cooldown tick is closed")
	policy(banked,false)
	var ready:=D.preview(banked.s)
	expect(ready.tick==expired.ready_at and ready.reason!="cooldown" and ready.ready_at==expired.ready_at,"ready is inclusive, still must earn riposte")
	expect(verify(banked,true).error=="nonterminal","test prefix never acts as final proof")

func _test()->void:
	if OS.get_cmdline_user_args().has("--catalog-must-fail"):
		expect(D.manifest()=="" and D.start({}, {}, "", {}, {}).error=="rules_or_catalog_unavailable",
			"semantically changed mounted catalog fails before binding")
		print("STAGED BOSS DEBT CATALOG REJECTION checks=%d failures=%d"%[checks,failed])
		quit(1 if failed else 0)
		return
	expect(D.manifest().length()==64 and D.manifest()!=Old.MANIFEST_SHA,"phase-pinned new manifest")
	var args:=ticket(0)
	var old:=ticket(0,["","guard","",""],Old.MANIFEST_SHA)
	expect(D.start(old[0],old[1],old[2],old[3],old[4]).error=="manifest_unavailable","old manifest cannot enable debt")
	var forged:=args.duplicate(true)
	forged[1].slots=["","stone_debt","","guard"]
	expect(D.start(forged[0],forged[1],forged[2],forged[3],forged[4]).error=="frozen_launch_mismatch","changed frozen slot order rejected")
	var unrelated:=ticket(0,["","guard","","shoulder_vault"])
	expect(D.start(unrelated[0],unrelated[1],unrelated[2],unrelated[3],unrelated[4]).error=="unsupported_boss_skill","unrelated lab action rejected")
	var no_skill:=Sim.new(args)
	var original:=C.initial_state("counter","quarry_boss",0)
	for i in range(1,31):
		no_skill.tick()
		original=C.step(original,{"tick":i,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}).state
	expect(var_to_bytes(no_skill.s.boss)==var_to_bytes(original),"neutral V1 state and V2 integration prefix match bytes")
	for tier in [0,1]:
		proof_case(tier)
		edges(tier)
	print("STAGED BOSS DEBT checks=%d failures=%d"%[checks,failed])
	quit(1 if failed else 0)
