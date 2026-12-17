extends SceneTree
const C:=preload("res://core/combat/fixture_combat.gd")
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")
const Desk:=preload("res://training/expedition_trial/desk.gd")
const PROFILE:="range_local"
const KIT:=["guard","break_stride","stone_debt","shove"]
var n:=0
var bad:=0

func ck(ok:bool,what:String)->void:
	n+=1
	if not ok:
		bad+=1
		printerr("FAIL: ",what)
func _initialize()->void: call_deferred("_test")
func frame(tick:int,slot:int,edge:int)->Dictionary:
	return {"version":2,"tick":tick,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_slot":slot,"edge":edge}

func fight(opened:Dictionary,ticket:Dictionary,try_win:bool)->Dictionary:
	var lock:=R.bind(ticket.stamp,opened.context,opened.expected_stamp)
	var state:Dictionary=opened.preview
	var frames:Array=[]
	var emitted:Array=[]
	while state.duel.outcome=="running" and state.duel.tick<500:
		var s:Dictionary=state.duel
		var t:int=s.tick+1
		var slot:int=state.pressed
		var edge:int=V.RELEASE if slot!=0 else V.NONE
		if try_win and slot==0:
			if t==31:
				slot=6 # explicitly the frozen RB choice, not a hard-coded skill ID on wire
			elif s.phase=="warning" and t==C.hazard(s).from_tick:
				slot=3
			elif t<s.riposte_until:
				slot=V.SHARED_LIGHT
			if slot!=0: edge=V.PRESS
		var bytes:=V.encode(frame(t,slot,edge),lock,t,state.pressed)
		var step:=R.advance(state,lock,bytes)
		if not step.ok:
			return {"state":state,"frames":frames,"effects":emitted,"error":step.error}
		state=step.state
		frames.append(bytes)
		emitted.append_array(step.effects)
	return {"state":state,"frames":frames,"effects":emitted,"error":""}

func _test()->void:
	ck(Desk.create("invalid/profile",3)==null and Desk.create(PROFILE,0)==null,"trusted fixture identifiers validated")
	var desk=Desk.create(PROFILE,17)
	if desk==null:
		ck(false,"desk created")
		quit(1)
		return
	ck(desk.view().phase=="selection" and not desk.issue().ok,"cannot issue before a valid loadout")
	var intended:Array=KIT.duplicate()
	ck(desk.select("counter",intended).ok,"user selected four ordered compatible skills")
	intended[3]="guard"
	ck(desk.view().slots==KIT and not desk.select("counter",intended).ok,"copy is frozen from caller aliases, invalid duplicate cannot replace it")
	ck(not desk.select("counter",["guard","shove","return_thread","ward_post"]).ok and desk.view().slots==KIT,
		"wrong origin skill not entitled in this lab")
	var issued:Dictionary=desk.issue()
	ck(issued.ok and not desk.issue().ok and not desk.select("counter",["shove","guard","stone_debt","break_stride"]).ok,"one issuance, no loadout edit after issuance")
	var ticket:Dictionary=issued.ticket
	var forged:Dictionary=ticket.duplicate(true)
	var untrusted_context:Dictionary={}
	for k in V.CONTEXT_KEYS: untrusted_context[k]=forged.stamp[k]
	forged.stamp=V.make_stamp(untrusted_context,["shove","break_stride","stone_debt","guard"])
	forged.challenge=Desk._challenge(forged.stamp)
	ck(not desk.open(forged).ok and desk.view().phase=="issued","fully rehashed slot substitution rejected before combat")
	var almost:Dictionary=forged.duplicate(true)
	almost.challenge=ticket.challenge
	ck(not desk.open(almost).ok and desk.view().phase=="issued","substituted rehashed map cannot use the original challenge either")
	var mark:Dictionary=ticket.duplicate(true)
	mark.stamp.slots[3]="ward_post"
	ck(not desk.open(mark).ok,"raw slot mutation rejected")
	var extra:Dictionary=ticket.duplicate(true)
	extra["threat"]=1
	ck(not desk.open(extra).ok,"campaign-only added field is not recognized in this exercise")
	var opened:Dictionary=desk.open(ticket)
	ck(opened.ok and desk.view().phase=="combat" and not desk.open(ticket).ok,"real battle initial state starts once")
	if not opened.ok:
		quit(1)
		return
	var good:=fight(opened,ticket,true)
	ck(good.error=="" and good.state.duel.outcome=="victory" and good.effects.has("pushed") and good.state.duel.hp==12,
		"selected RB shove executed in the actual battle before a win")
	ck(good.frames[30]==PackedByteArray([2,31,0,1,49,6,1]),"battle exercised the expected actual encoded ordinal")
	ck(desk.submit(ticket,good.frames.slice(0,20)).error=="non_terminal" and desk.view().accepted==0,"a nonterminal trace cannot settle")
	var broken:Array=good.frames.duplicate()
	broken[31]=broken[30]
	ck(desk.submit(ticket,broken).error.begins_with("invalid_replay:") and desk.view().accepted==0,
		"repeated frame/tick can't fabricate a result")
	ck(desk.submit(forged,good.frames).error=="ticket_mismatch" and desk.view().accepted==0,"cannot settle under a substituted map")
	var other=Desk.create(PROFILE,18)
	other.select("counter",KIT)
	var other_issued:Dictionary=other.issue()
	ck(desk.submit(other_issued.ticket,good.frames).error=="ticket_mismatch","other ticket with identical class/choices still rejected")
	var found:Dictionary=desk.submit(ticket,good.frames)
	ck(found.ok and found.receipt.outcome=="victory" and found.receipt.training_credit==1 and found.receipt.tick==good.state.duel.tick,
		"only an authoritative replay can emit the training receipt")
	ck(desk.view().accepted==1 and desk.submit(ticket,good.frames).error=="already_settled" and desk.view().accepted==1,
		"terminal acceptance cannot run twice")
	var captured:String=found.receipt.receipt_id
	found.receipt.effects.clear()
	ck(desk.view().receipt.effects.has("pushed"),"client cannot mutate committed receipt")
	var same=Desk.create(PROFILE,17)
	same.select("counter",KIT)
	var repeat_ticket:Dictionary=same.issue().ticket
	same.open(repeat_ticket)
	var repeat_receipt:Dictionary=same.submit(repeat_ticket,good.frames)
	ck(repeat_receipt.ok and repeat_receipt.receipt.receipt_id==captured,"fixed-scope trace creates deterministic receipt")
	var failed=Desk.create(PROFILE,19)
	failed.select("counter",KIT)
	var doomed_ticket:Dictionary=failed.issue().ticket
	var doomed:=fight(failed.open(doomed_ticket),doomed_ticket,false)
	var loss:Dictionary=failed.submit(doomed_ticket,doomed.frames)
	ck(loss.ok and loss.receipt.outcome=="death" and loss.receipt.training_credit==0,"honest terminal loss has no training credit")
	if found.ok:
		print("TRIAL outcome=%s tick=%d effects=%s receipt=%s"%[desk.view().receipt.outcome,desk.view().receipt.tick,
			desk.view().receipt.effects,desk.view().receipt.receipt_id])
	print("EXPEDITION TRIAL V2 checks=%d failures=%d"%[n,bad])
	quit(1 if bad else 0)
