extends "./staged_boss_thread_manual.gd"
const D:=preload("res://training/boss_debt/debt_replay.gd")

func physical(pad:bool,down:bool,id:int=0)->void:
	var ev:InputEvent
	if pad:
		var button_event:=InputEventJoypadButton.new()
		button_event.button_index=JOY_BUTTON_RIGHT_SHOULDER
		button_event.pressed=down
		ev=button_event
	else:
		var key_event:=InputEventKey.new()
		key_event.keycode=KEY_Q
		key_event.physical_keycode=KEY_Q
		key_event.pressed=down
		ev=key_event
	ev.device=id
	root.push_input(ev,true)

func tail()->Dictionary:
	var data:PackedByteArray=desk._tape.slice(desk._tape.size()-V.WIDTH)
	return {"slot":data[5],"edge":data[6]}

func restart(pad:bool, changed_role:bool, release_in_gate:bool)->void:
	tap_key(KEY_1)
	tap_key(KEY_ENTER)
	physical(pad,true)
	ticks()
	expect(tail()=={"slot":V.LAST_OPTIONAL,"edge":V.PRESS} and desk._effects==["thread_planted"],"initial physical front reaches original fight")
	var old:V.Lock=desk._lock
	if release_in_gate:
		desk.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		expect(desk._paused and desk.advance_seconds(0.1)==0,"focus loss suppresses ticks before restart")
	desk._exit.grab_focus()
	tap_key(KEY_ENTER)
	expect(desk._state.is_empty() and desk._lock==null and desk._tape.is_empty() and desk._packet.is_empty(),
		"leaving a held control discards fight, lock and action history")
	if changed_role:
		if pad: tap_button(JOY_BUTTON_X)
		else: tap_key(KEY_2)
	if release_in_gate:
		physical(pad,false)
	if pad: tap_button(JOY_BUTTON_START)
	else: tap_key(KEY_ENTER)
	expect(desk._lock!=old and desk._lock.origin_id()==("counter" if changed_role else "trapper"),"separate accepted context and new input adapter")
	ticks()
	if not release_in_gate:
		physical(pad,false,1) # the same button on a different device is not a matching release
		physical(pad,true)  # deliberate duplicated raw down, not asserted as hardware behavior
		ticks(2)
		expect(tail()=={"slot":0,"edge":V.NONE} and desk._state.energy==6 and desk._effects.is_empty()
			and desk._state.pressed==0 and desk._state.boss.x==0,"cross-fight duplicate cannot create a canonical edge or effect")
		physical(pad,false)
	physical(pad,true)
	ticks()
	expect(tail()=={"slot":V.LAST_OPTIONAL,"edge":V.PRESS},"one fresh front is unblocked after matching release")
	var effect:String="debt_unavailable" if changed_role else "thread_planted"
	expect(desk._effects==[effect],"fresh front reaches only the new accepted role")
	ticks()
	expect(tail()=={"slot":V.LAST_OPTIONAL,"edge":V.HOLD} and desk._effects.is_empty(),"held fresh front does not repeat")
	physical(pad,false)
	ticks()
	expect(tail()=={"slot":V.LAST_OPTIONAL,"edge":V.RELEASE},"new press has one legal release")
	var p:Array=desk._packet
	var result:Dictionary=D.replay(p[0],p[1],p[2],p[3],p[4],desk._tape,false) if changed_role else T.replay(p[0],p[1],p[2],p[3],p[4],desk._tape,false)
	expect(result.ok and result.state==desk._state,"new legal tape is independently reproducible")
	desk._discard()

func accepted_expiry()->void:
	tap_key(KEY_2)
	tap_key(KEY_ENTER)
	while desk._state.boss.phase!="warning" and desk._state.boss.tick<100: ticks()
	var z:=C.hazard(desk._state.boss)
	if z.is_empty():
		expect(false,"waiting for actual counter parry")
		return
	while desk._state.boss.tick<z.from_tick-1: ticks()
	tap_key(KEY_E)
	ticks(2)
	tap_key(KEY_Q)
	ticks()
	expect(desk._effects==["debt_banked"] and desk._state.bank_until==174,"fixed real debt witness expires on tick 174")
	var edge:int=desk._state.bank_until-1
	if edge<1: return
	while desk._state.boss.tick<edge: ticks()
	expect(desk._state.boss.tick==173 and desk._state.bank_until==174 and D.preview(desk._state).expired,
		"last accepted frame keeps reserve, only preview projects expiry")
	expect(desk._charge.text.contains("Запас: 1 / 1") and desk._thread.text.contains("Следующий кадр"),
		"HUD presents the accepted reserve separately from next-frame availability")
	var before:Dictionary=desk._state.duplicate(true)
	var tape:PackedByteArray=desk._tape.duplicate()
	tap_key(KEY_ESCAPE)
	expect(desk._paused and desk.advance_seconds(1.0)==0 and desk._state==before and desk._tape==tape
		and desk._charge.text.contains("Запас: 1 / 1"),"pause at t173 retains actual reserve and the accepted tape")
	tap_key(KEY_ESCAPE)
	ticks()
	expect(desk._state.boss.tick==174 and desk._effects==["debt_expired"] and desk._state.bank_until==0
		and desk._charge.text.contains("Запас: 0 / 1") and desk._thread.text.contains("Перезарядка"),
		"only accepted expiry removes reserve and enters cooldown")
	var p:Array=desk._packet
	var verified:=D.replay(p[0],p[1],p[2],p[3],p[4],desk._tape,false)
	expect(verified.ok and verified.state==desk._state,"paused HUD never changes canonical debt replay")
	desk._discard()

func _run()->void:
	desk=Manual.instantiate()
	root.add_child(desk)
	desk.set_physics_process(false)
	for pad in [false,true]:
		restart(pad,false,false)
		restart(pad,true,false)
		restart(pad,true,true)
	accepted_expiry()
	print("STAGED ORIGIN PHYSICAL BOUNDARIES checks=%d failures=%d"%[checked,failures])
	quit(1 if failures else 0)
