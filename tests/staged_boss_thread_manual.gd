extends SceneTree
const T := preload("res://training/boss_thread/thread_replay.gd")
const V := preload("res://core/skills/skill_frames_v2.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const Manual := preload("res://training/boss_thread/manual.tscn")
var checked := 0
var failures := 0
var desk
func _initialize()->void: call_deferred("_run")
func expect(ok:bool, label:String)->void:
	checked+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func key(code:Key, down:bool, repeated:=false)->void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=code
	ev.keycode=code
	ev.pressed=down
	ev.echo=repeated
	root.push_input(ev,true)
func button(code:JoyButton, down:bool)->void:
	var ev:=InputEventJoypadButton.new()
	ev.button_index=code
	ev.pressed=down
	root.push_input(ev,true)
func axis(which:JoyAxis, value:float)->void:
	var ev:=InputEventJoypadMotion.new()
	ev.axis=which
	ev.axis_value=value
	root.push_input(ev,true)
func tap_key(code:Key)->void:
	key(code,true)
	key(code,false)
func tap_button(code:JoyButton)->void:
	button(code,true)
	button(code,false)
func ticks(n:=1)->void:
	for i in n:
		expect(desk.advance_seconds(1.0/C.HZ)==1,"one real clock tick")
func viewport_at(dims:Vector2i)->void:
	root.content_scale_size=Vector2i.ZERO
	root.size=dims
	await process_frame
	await process_frame
	var frame:=Rect2(Vector2.ZERO,Vector2(dims))
	for ui in [desk._arena,desk._status,desk._charge,desk._thread,desk._controls,desk._start if desk._start.visible else desk._exit]:
		expect(frame.encloses(ui.get_global_rect()),"layout "+str(dims)+" "+str(ui.get_class()))
	expect(desk._arena.size.y>=225,"boss arena not compressed")
func proof(state:Dictionary, tape:PackedByteArray)->void:
	var p:Array=desk._packet
	var verified:=T.replay(p[0],p[1],p[2],p[3],p[4],tape,false)
	expect(verified.ok and verified.state==state,"accepted input bytes replay through actual boss and match HUD state")

func witness(pad:bool)->void:
	if pad: tap_button(JOY_BUTTON_START)
	else: tap_key(KEY_ENTER)
	if desk._state.is_empty():
		expect(false,"explicit keyboard/pad entrance")
		return
	expect(desk._state.boss.encounter=="quarry_boss" and desk._state.energy==T.Charge and desk._state.boss.tick==0,"real stage, initial state only on entrance")
	expect(desk._charge.text.contains("6 / 6") and desk._thread.text=="Поставить  /  Готово","initial readiness from stage")
	if pad: tap_button(JOY_BUTTON_RIGHT_SHOULDER)
	else: tap_key(KEY_Q)
	ticks()
	expect(desk._effects==["thread_planted"] and desk._charge.text.contains("4 / 6") and desk._thread.text.contains("закрепляется"),"physical quick tap survives and costs two charges")
	if pad: axis(JOY_AXIS_LEFT_Y,1.0)
	else: key(KEY_S,true)
	ticks(7)
	if pad: axis(JOY_AXIS_LEFT_Y,0.0)
	else: key(KEY_S,false)
	expect(desk._state.boss.y!=0 and desk._state.anchor.at==Vector2i.ZERO and desk._thread.text.begins_with("Вернуть"),"physical input moves the actual character away from the anchor")
	var cap:int=desk._state.boss.tick+65
	while desk._state.boss.phase!="warning" and desk._state.boss.tick<cap:
		ticks()
	var zone:=C.hazard(desk._state.boss)
	expect(not zone.is_empty() and desk._status.text.contains("предупреждение"),"native arena warning, not a drill impostor")
	if zone.is_empty():
		desk._discard()
		return
	var held: Dictionary=desk._state.duplicate(true)
	var tape: PackedByteArray=desk._tape.duplicate()
	if pad: tap_button(JOY_BUTTON_START)
	else: tap_key(KEY_ESCAPE)
	expect(desk._paused and desk.advance_seconds(0.12)==0 and desk._state==held and desk._tape==tape,"pause freezes boss and evidence")
	if pad: tap_button(JOY_BUTTON_START)
	else: tap_key(KEY_ESCAPE)
	expect(not desk._paused,"resume keeps encounter")
	while desk._state.boss.tick<zone.from_tick-1:
		ticks()
	var before: Dictionary=desk._state.duplicate(true)
	var q:=T.preview(before)
	expect(q.available and q.mode=="recall" and not C.contains(zone,q.landing.x,q.landing.y)
		and C.contains(zone,before.boss.x,before.boss.y),"same committed hazard: safe anchor and threatened current location")
	var f:Dictionary={"version":2,"tick":zone.from_tick,"actor_id":V.ACTOR,"move_x":0,"move_y":0,
		"aim_x":1,"aim_y":0,"action_slot":0,"edge":0}
	var neutral:=T.advance(before,desk._lock,V.encode(f,desk._lock,zone.from_tick,0))
	if pad: tap_button(JOY_BUTTON_RIGHT_SHOULDER)
	else: tap_key(KEY_Q)
	ticks()
	expect(neutral.ok and neutral.state.boss.hp<before.boss.hp and desk._state.boss.hp==before.boss.hp,"recall avoids actual boss damage on locked active frame")
	expect(C.hazard(desk._state.boss)==C.hazard(neutral.state.boss) and desk._effects==["thread_recalled"] and desk._state.anchor.is_empty(),"no change to attack pattern, only real recall")
	expect(desk._charge.text.contains("4 / 6") and desk._thread.text.contains("Перезарядка"),"HUD reads no second cost and true cooldown")
	proof(desk._state,desk._tape)
	print("STAGED BOSS INPUT device=%s tick=%d avoided=%d" % ["synthetic joypad" if pad else "keyboard",desk._state.boss.tick,before.boss.hp-neutral.state.boss.hp])
	desk._discard()
	expect(desk._tape.is_empty() and desk._state.is_empty() and desk._packet.is_empty(),"leave forgets the encounter")

func other_controls()->void:
	tap_button(JOY_BUTTON_START)
	tap_button(JOY_BUTTON_Y)
	ticks()
	expect(desk._state.boss.mine_placed==1,"Y plants the native mine")
	ticks()
	axis(JOY_AXIS_RIGHT_X,-1.0)
	tap_button(JOY_BUTTON_B)
	ticks()
	expect(desk._state.boss.dash_until>desk._state.boss.tick and desk._state.boss.x<0,"B dashes toward right-stick aim")
	desk._discard()

func edge_count(slot:int, edge:int)->int:
	var data:PackedByteArray=desk._tape
	var hits:=0
	var held:=V.NONE
	var tick:=1
	for i in range(0,data.size(),V.WIDTH):
		var valid:=V.decode(data.slice(i,i+V.WIDTH),desk._lock,tick,held)
		expect(valid.ok,"physically produced tape has valid V2 edge")
		if not valid.ok: return -1
		held=valid.frame.next_pressed
		tick+=1
		if valid.frame.action_slot==slot and valid.frame.edge==edge: hits+=1
	return hits

func interleave(pad:bool, slot:int)->void:
	var keycode:Key={6:KEY_Q,4:KEY_E,2:KEY_SPACE}[slot]
	var padcode:JoyButton={6:JOY_BUTTON_RIGHT_SHOULDER,4:JOY_BUTTON_Y,2:JOY_BUTTON_B}[slot]
	tap_key(KEY_ENTER)
	if pad: button(padcode,true)
	else: key(keycode,true)
	ticks()
	while desk._state.boss.tick<(8 if slot==6 else 30):
		if pad: button(padcode,true) # repeated reports, no physical up edge
		else: key(keycode,true,true) # keyboard autorepeat
		ticks()
	var before:Dictionary=desk._state.duplicate(true)
	if pad: tap_button(JOY_BUTTON_A)
	else: tap_key(KEY_F)
	ticks(4)
	expect(edge_count(slot,V.PRESS)==1,"no repeated one-shot PRESS after a competing action: %s / %d"%["pad" if pad else "key",slot])
	expect(edge_count(V.SHARED_LIGHT,V.PRESS)==1,"interleaved light was actually accepted")
	if slot==6:
		expect(desk._state.anchor==before.anchor and desk._state.energy==4,"ready anchor was not accidentally recalled")
	elif slot==2:
		expect(desk._state.boss.dash_until==before.boss.dash_until,"ready dash did not restart")
	elif slot==4:
		expect(desk._state.boss.mine_ready==before.boss.mine_ready,"mine lifecycle was not altered")
	if pad:
		button(padcode,false)
		button(padcode,true)
	else:
		key(keycode,false)
		key(keycode,true)
	ticks()
	expect(edge_count(slot,V.PRESS)==2,"fresh front rearms one-shot")
	if slot==6: expect(desk._effects==["thread_recalled"],"explicit second front recalls the previously held anchor")
	proof(desk._state,desk._tape)
	# These cases model independent physical presses. If a case ends held,
	# release it at the gate before the next case starts a different fight.
	desk._discard()
	if pad: button(padcode,false)
	else: key(keycode,false)

func pause_edges(pad:bool)->void:
	tap_key(KEY_ENTER)
	if pad:
		button(JOY_BUTTON_RIGHT_SHOULDER,true)
		axis(JOY_AXIS_LEFT_Y,1.0)
	else:
		key(KEY_Q,true)
		key(KEY_S,true)
	ticks(9)
	var y: int=desk._state.boss.y
	var tape:PackedByteArray=desk._tape.duplicate()
	# Drop one pending queued tap and pause with a held Thread in authority.
	if pad: tap_button(JOY_BUTTON_B)
	else: tap_key(KEY_SPACE)
	desk.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	expect(desk._paused and desk.advance_seconds(1)==0 and desk._state.boss.tick==9 and desk._tape==tape,"OS focus loss suspends at last confirmed tick")
	if pad:
		button(JOY_BUTTON_Y,true)
		button(JOY_BUTTON_START,true)
		button(JOY_BUTTON_START,true)
		button(JOY_BUTTON_START,false)
		button(JOY_BUTTON_RIGHT_SHOULDER,true)
		button(JOY_BUTTON_Y,true)
	else:
		key(KEY_E,true)
		key(KEY_ESCAPE,true)
		key(KEY_ESCAPE,true,true)
		key(KEY_ESCAPE,false)
		key(KEY_Q,true)
		key(KEY_E,true)
	expect(not desk._paused,"duplicate pause control does not toggle twice")
	ticks(5)
	expect(edge_count(6,V.PRESS)==1 and edge_count(4,V.PRESS)==0 and edge_count(2,V.PRESS)==0
		and not desk._state.anchor.is_empty() and desk._state.boss.y==y,"pause cleared dash, movement and held/paused inputs until release")
	expect(edge_count(6,V.RELEASE)==1,"resume writes exactly one legal release of the old press")
	if pad:
		button(JOY_BUTTON_RIGHT_SHOULDER,false)
		button(JOY_BUTTON_Y,false)
		tap_button(JOY_BUTTON_RIGHT_SHOULDER)
		tap_button(JOY_BUTTON_Y)
	else:
		key(KEY_Q,false)
		key(KEY_E,false)
		tap_key(KEY_Q)
		tap_key(KEY_E)
	ticks(3)
	expect(edge_count(6,V.PRESS)==2 and edge_count(4,V.PRESS)==1 and desk._state.anchor.is_empty(),"release while live rearms both previously blocked bindings")
	proof(desk._state,desk._tape)
	desk._discard()

func release_during_pause()->void:
	tap_button(JOY_BUTTON_START)
	button(JOY_BUTTON_RIGHT_SHOULDER,true)
	ticks(9)
	tap_button(JOY_BUTTON_START)
	button(JOY_BUTTON_RIGHT_SHOULDER,false)
	tap_button(JOY_BUTTON_START)
	tap_button(JOY_BUTTON_RIGHT_SHOULDER)
	ticks(2)
	expect(desk._effects==["thread_recalled"] and edge_count(6,V.PRESS)==2,
		"release during pause is observed, but a fresh front afterward still required")
	proof(desk._state,desk._tape)
	desk._discard()

func light_release()->void:
	tap_key(KEY_ENTER)
	key(KEY_F,true)
	ticks()
	tap_key(KEY_E)
	ticks(5)
	expect(edge_count(V.SHARED_LIGHT,V.PRESS)==2 and edge_count(4,V.PRESS)==1,"held shared light may continue; mine remains one-shot")
	key(KEY_F,false)
	proof(desk._state,desk._tape)
	desk._discard()

func _run()->void:
	desk=Manual.instantiate()
	root.add_child(desk)
	desk.set_physics_process(false)
	expect(desk._state.is_empty() and desk.advance_seconds(1)==0 and desk.SCOPE.contains("НЕ ОСНОВНОЙ ВЫЛЕТ"),"no auto start or default handoff")
	await viewport_at(Vector2i(800,600))
	witness(false)
	await viewport_at(Vector2i(960,640))
	witness(true)
	other_controls()
	for pad in [false,true]:
		for slot in [6,4,2]:
			interleave(pad,slot)
		pause_edges(pad)
	release_during_pause()
	light_release()
	await viewport_at(Vector2i(800,600))
	tap_key(KEY_ENTER)
	key(KEY_F,true)
	ticks()
	tap_key(KEY_Q) # capture short thread tap while light is still physically held
	ticks(2)
	key(KEY_F,false)
	expect(desk._effects==["thread_planted"] and desk._state.energy==4,"queued thread tap survives V2 release of a previous skill")
	var p:Array=desk._packet
	while desk._state.boss.outcome=="running" and desk._state.boss.tick<800:
		if desk.advance_seconds(1.0/C.HZ)!=1: break
	expect(desk._state.boss.outcome=="death" and desk._status.text.contains("Наград нет"),"manual encounter can end natively and never awards loot")
	var final:=T.replay(p[0],p[1],p[2],p[3],p[4],desk._tape)
	expect(final.ok and final.state.boss.outcome=="death","native terminal recording replays independently")
	expect(desk.advance_seconds(1)==0 and desk._exit.has_focus(),"terminal state freezes and return has focus")
	print("STAGED BOSS MANUAL checks=%d failures=%d"%[checked,failures])
	quit(1 if failures else 0)
