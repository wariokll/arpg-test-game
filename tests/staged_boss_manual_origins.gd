extends "./staged_boss_thread_manual.gd"
## Two real freeze-and-replay contracts driven through the same Viewport.
const D:=preload("res://training/boss_debt/debt_replay.gd")

func frames()->Array:
	var out:Array=[]
	var held:=0
	var step:=1
	for offset:int in range(0,desk._tape.size(),V.WIDTH):
		var valid:=V.decode(desk._tape.slice(offset,offset+V.WIDTH),desk._lock,step,held)
		if not valid.ok:
			expect(false,"invalid physical V2 frame: "+valid.error)
			break
		held=valid.frame.next_pressed
		step+=1
		out.append(valid.frame)
	return out

func setup(dims:Vector2i)->void:
	root.content_scale_size=Vector2i.ZERO
	root.size=dims
	await process_frame
	await process_frame
	var screen:=Rect2(Vector2.ZERO,Vector2(dims))
	for item:Control in [desk._origins.counter,desk._origins.trapper,desk._start,desk._controls]:
		expect(screen.encloses(item.get_global_rect()),"two-origin gate inside "+str(dims))

func native_replay(terminal:=false)->Dictionary:
	var p:Array=desk._packet
	return D.replay(p[0],p[1],p[2],p[3],p[4],desk._tape,terminal)

func act(pad:bool, code:Key, b:JoyButton)->void:
	if pad: tap_button(b)
	else: tap_key(code)

func bank_and_spend(pad:bool)->void:
	expect(desk._origin=="trapper","fresh gate initially offers the original trapper")
	act(pad,KEY_2,JOY_BUTTON_X)
	expect(desk._origin=="counter" and desk._origins.counter.button_pressed and desk._start.has_focus(),"role choice is local and focus reaches the entrance")
	act(pad,KEY_ENTER,JOY_BUTTON_START)
	if desk._state.is_empty():
		expect(false,"frozen counter entrance failed")
		return
	expect(desk._state.boss.archetype=="counter" and desk._state.boss.encounter=="quarry_boss" and not desk._origin_row.visible,
		"same scene opens real counter boss and hides origin switch")
	expect(desk._lock.skill_at(1)=="guard" and desk._lock.skill_at(3)=="stone_debt"
		and desk._lock.ruleset_sha()==D.manifest(),"counter skills come from accepted frozen loadout")
	expect(desk._thread.text.contains("Нужно парирование") and desk._charge.text.contains("6 / 6") and desk._charge.text.contains("0 / 1")
		and desk._controls.text.contains("E / Y: защита"),"HUD and input hints only announce counter's current state")
	act(pad,KEY_Q,JOY_BUTTON_RIGHT_SHOULDER)
	ticks(2)
	expect(desk._state.energy==6 and desk._state.bank_until==0 and desk._state.earned_until==0,"press without success or actual parry cannot bank")
	while desk._state.boss.phase!="warning" and desk._state.boss.tick<100: ticks()
	var z:=C.hazard(desk._state.boss)
	expect(not z.is_empty(),"actual native boss reaches telegraph")
	if z.is_empty(): return
	while desk._state.boss.tick<z.from_tick-1: ticks()
	act(pad,KEY_E,JOY_BUTTON_Y)
	ticks()
	expect(desk._state.boss.hp==12 and desk._state.earned_until==desk._state.boss.riposte_until and desk._state.earned_until>desk._state.boss.tick,
		"physical E / Y parries the actual committed hit")
	expect(desk._charge.text.contains("Контратака открыта") and desk._thread.text.contains("Можно сохранить"),"only real parry opens the displayed choice")
	ticks()
	act(pad,KEY_Q,JOY_BUTTON_RIGHT_SHOULDER)
	ticks()
	expect(desk._effects==["debt_banked"] and desk._state.boss.riposte_until==0 and desk._state.boss.enemy_hp==30
		and desk._state.energy==4 and desk._state.bank_until>desk._state.boss.tick,"physical Q / RB banks instead of dealing riposte damage")
	expect(desk._charge.text.contains("4 / 6") and desk._charge.text.contains("1 / 1") and desk._thread.text.contains("до телеграфа")
		and not desk._charge.text.contains("Контратака открыта"),"HUD shows reserve, unavailable spend, spent riposte")
	ticks()
	act(pad,KEY_Q,JOY_BUTTON_RIGHT_SHOULDER)
	ticks()
	expect(desk._effects==["debt_unavailable"] and desk._state.bank_until>desk._state.boss.tick and desk._state.hold_until==0,
		"busy committed/recovering boss cannot be delayed")
	for i in 100:
		if desk._state.boss.phase=="approach": break
		ticks()
	expect(D.preview(desk._state).reason=="out_of_reach" and desk._thread.text.contains("вне досягаемости"),"only current distance shown, not a future strike")
	for i in 50:
		if D.preview(desk._state).available: break
		ticks()
	expect(D.preview(desk._state).available and desk._thread.text.contains("Можно потратить"),"ready precisely at current valid phase/range")
	var position:=Vector2i(desk._state.boss.enemy_x,desk._state.boss.enemy_y)
	# An active-expedition start gate cannot replace the accepted origin lock.
	var frozen:Dictionary=desk._state.duplicate(true)
	tap_key(KEY_1)
	tap_button(JOY_BUTTON_X)
	expect(desk._state==frozen and desk._lock.origin_id()=="counter","role shortcuts cannot replace a live frozen kit")
	act(pad,KEY_Q,JOY_BUTTON_RIGHT_SHOULDER)
	ticks()
	expect(desk._effects==["debt_spent"] and desk._state.energy==4 and desk._state.bank_until==0
		and desk._thread.text.contains("сближение задержано"),"physical spend applies genuine hold once without charging twice")
	var elapsed:=D.Hold-1
	ticks(elapsed)
	expect(Vector2i(desk._state.boss.enemy_x,desk._state.boss.enemy_y)==position,"boss stays on original coordinates during actual held approach")
	ticks()
	expect(Vector2i(desk._state.boss.enemy_x,desk._state.boss.enemy_y)!=position,"original boss moves again at the exclusive hold boundary")
	expect(not desk._arena.art_commands().any(func(op): return op.type=="thread_cue"),"counter never paints trapper's thread effect")
	var fs:=frames()
	expect(fs.any(func(f): return f.skill_id=="guard" and f.edge==V.PRESS)
		and fs.any(func(f): return f.skill_id=="stone_debt" and f.edge==V.PRESS),"physical accepted tape contains the selected origin's specific skills")
	var verified:=native_replay()
	expect(verified.ok and verified.state==desk._state,"native debt adapter reproduces the canonical keyboard/pad bytes")
	var p:Array=desk._packet
	expect(not T.replay(p[0],p[1],p[2],p[3],p[4],desk._tape,false).ok,"debt tape cannot enter the other ruleset")
	print("STAGED BOSS DEBT INPUT %s tick=%d/%d advanced after hold"%["synthetic joypad" if pad else "keyboard",z.from_tick,desk._state.boss.tick])
	desk._discard()
	expect(desk._state.is_empty() and desk._tape.is_empty() and desk._packet.is_empty(),"leave discards local fight, not a saved profile")
	act(pad,KEY_1,JOY_BUTTON_X)
	expect(desk._origin=="trapper" and desk._origins.trapper.button_pressed,"return allows explicit choice of the other role")
	act(pad,KEY_ENTER,JOY_BUTTON_START)
	expect(desk._lock.skill_at(1)=="mine" and desk._lock.skill_at(3)=="return_thread"
		and desk._lock.ruleset_sha()==T.manifest() and desk._controls.text.contains("E / Y: мина"),
		"other role has separate accepted rules and input hints, no carried state")
	act(pad,KEY_Q,JOY_BUTTON_RIGHT_SHOULDER)
	ticks()
	expect(desk._effects==["thread_planted"] and desk._state.energy==4,"same input triggers only the chosen trapper skill")
	desk._discard()

func riposte_trade()->void:
	tap_key(KEY_2)
	tap_key(KEY_ENTER)
	expect(desk._state.boss.archetype=="counter","second counter practice uses the same staged view")
	var data_before:PackedByteArray=desk._tape.duplicate()
	var before:Dictionary=desk._state.duplicate(true)
	desk._reduced.grab_focus()
	tap_key(KEY_SPACE)
	expect(desk._reduced.button_pressed and desk._tape==data_before and desk._state==before
		and desk._input_state._queued.is_empty(),"focused reduced control has no counter combat side effect")
	ticks()
	expect(desk._state.boss.x==0 and desk._state.pressed==0,"FX toggle did not issue the inherited dash even on counter")
	desk._arena.grab_focus()
	while desk._state.boss.phase!="warning" and desk._state.boss.tick<100: ticks()
	var z:=C.hazard(desk._state.boss)
	if z.is_empty():
		expect(false,"no warning in the second independent counter attempt")
		return
	while desk._state.boss.tick<z.from_tick-1: ticks()
	tap_key(KEY_E)
	ticks(2)
	expect(desk._state.boss.riposte_until>desk._state.boss.tick,"one real counter window")
	tap_key(KEY_F)
	ticks()
	expect(desk._state.boss.enemy_hp==24 and desk._state.energy==6 and desk._state.bank_until==0
		and desk._state.boss.riposte_until==0 and not desk._charge.text.contains("Контратака открыта"),
		"alternative actual riposte deals six; retains charges and cannot also bank")
	ticks()
	tap_key(KEY_Q)
	ticks()
	expect(desk._effects==["debt_unavailable"] and desk._state.bank_until==0,"spent original riposte never earns a second reward")
	expect(native_replay().state==desk._state,"original counter follow-up is also reproducible")
	desk._discard()

func live_geometry(dims:Vector2i)->void:
	tap_key(KEY_2)
	tap_key(KEY_ENTER)
	await process_frame
	await process_frame
	var screen:=Rect2(Vector2.ZERO,Vector2(dims))
	for ui:Control in [desk._arena,desk._status,desk._charge,desk._thread,desk._controls,desk._exit,desk._reduced]:
		expect(screen.encloses(ui.get_global_rect()),"counter fight usable at "+str(dims)+" "+str(ui.get_class()))
	expect(desk._arena.size.y>=225,"arena remains at usable height")
	desk._discard()
	tap_key(KEY_1)

func _run()->void:
	desk=Manual.instantiate()
	root.add_child(desk)
	desk.set_physics_process(false)
	await setup(Vector2i(800,600))
	await live_geometry(Vector2i(800,600))
	bank_and_spend(false)
	await setup(Vector2i(960,640))
	await live_geometry(Vector2i(960,640))
	bank_and_spend(true)
	riposte_trade()
	print("STAGED BOSS MANUAL ORIGINS checks=%d failures=%d"%[checked,failures])
	quit(1 if failures else 0)
