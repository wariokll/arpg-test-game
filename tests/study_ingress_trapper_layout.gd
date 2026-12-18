extends "./study_ingress_trapper.gd"
## Real viewport size, unchanged projection and consecutive mine events.
func _open(room:String,origin:String,dims:Vector2i)->Control:
	root.content_scale_size=Vector2i.ZERO
	root.size=dims
	host=Trial.new()
	root.add_child(host)
	await process_frame
	if not pick("origin_"+origin) or not pick("launch") or not pick("room_"+room) or not pick("fight"):
		return null
	var duel:Control=host.active_duel
	if not is_instance_valid(duel):return null
	duel.set_physics_process(false)
	await process_frame
	await process_frame
	return duel
func _key_hint()->void:
	var input:=InputEventKey.new()
	input.keycode=KEY_T
	input.pressed=true
	root.push_input(input,true)
func _mine_x(duel:Control)->int:
	return duel.arena.art_commands().filter(func(op:Dictionary)->bool:return op.get("private_motion")=="mine_blocked").size()
func _projection(duel:Control)->bool:
	var p:=Vector2(duel.snapshot.x,duel.snapshot.y)
	var q:=p+Vector2(112,-27)
	return duel.arena.pointer_world_at(duel.arena.screen_point(q),p).distance_to(q)<0.001
func _layout_fits(duel:Control,dims:Vector2i)->bool:
	var rect:=Rect2(Vector2.ZERO,Vector2(dims))
	return duel.size==Vector2(dims) and rect.encloses(duel.arena.get_global_rect()) \
		and rect.encloses(duel.instruction.get_global_rect()) and rect.encloses(duel.hud.cards[2].frame.get_global_rect()) \
		and _projection(duel)
func _case_layout(room:String,dims:Vector2i)->bool:
	var c:Control=await _open(room,"counter",dims)
	if not is_instance_valid(c):return false
	check(_layout_fits(c,dims),"ordinary private Counter fits "+room+str(dims))
	var accepted:Rect2=c.arena.get_global_rect()
	host.free()
	var t:Control=await _open(room,"trapper",dims)
	if not is_instance_valid(t):return false
	axis(JOY_AXIS_RIGHT_X,1)
	if t.advance_seconds(t.DT)!=1:return false # real controller hint, committed t1
	await process_frame
	await process_frame
	var hint:=t.find_child("PrivateMinePlacementHint",true,false) as Label
	var gallery:=room=="gallery"
	var mark:=Rect2(Vector2.ZERO,Vector2(dims))
	print("TRAPPER VIEW ",room," ",dims," counter=",accepted," trapper=",t.arena.get_global_rect()," pad=",t.hud.pad_mode)
	check(t.hud.pad_mode and t.arena.get_global_rect()==accepted and _layout_fits(t,dims) and hint!=null and hint.is_visible_in_tree()
		and mark.encloses(hint.get_global_rect()) and hint.size.x>=hint.get_minimum_size().x,
		"controller hint is independently visible without changing accepted Counter viewport")
	_key_hint()
	if t.advance_seconds(t.DT)!=1:return false # keyboard neutral for size check; rebuild t0 next.
	await process_frame
	await process_frame
	check(not t.hud.pad_mode and t.arena.get_global_rect()==accepted and _layout_fits(t,dims),"keyboard instructions do not resize or clip")
	host.free()
	t=await _open(room,"trapper",dims)
	if not is_instance_valid(t):return false
	axis(JOY_AXIS_RIGHT_X,1 if gallery else 0)
	axis(JOY_AXIS_RIGHT_Y,0 if gallery else -1)
	button(JOY_BUTTON_Y)
	if t.advance_seconds(t.DT)!=1:return false
	var refused:=t.last_events.duplicate(true) as Array
	check(t.snapshot.tick==1 and event(refused,"mine_blocked","mine") and _mine_x(t)==2 and t.snapshot.mine_ready==1,
		"real blocked Y shows X without spending")
	if t.advance_seconds(t.DT)!=1:return false
	check(t.snapshot.tick==2 and _mine_x(t)==2 and t.snapshot.mine_placed==-1,"blocked cue survives quiet release until real placement or expiry")
	axis(JOY_AXIS_RIGHT_X,0 if gallery else 1)
	axis(JOY_AXIS_RIGHT_Y,-1 if gallery else 0)
	button(JOY_BUTTON_Y)
	if t.advance_seconds(t.DT)!=1:return false
	print("TRAPPER MARK ",room," ",dims," t=",t.snapshot.tick," at=",[t.snapshot.mine_x,t.snapshot.mine_y]," old_x=",_mine_x(t),
		" status=",t.hud.cards[2].ready.text)
	check(event(t.last_events,"place","mine") and [t.snapshot.tick,t.snapshot.mine_placed,t.snapshot.mine_ready,
			t.snapshot.mine_x,t.snapshot.mine_y]==[3,3,27,0 if gallery else 128,-128 if gallery else 0]
		and "Установлена" in t.hud.cards[2].ready.text and _mine_x(t)==0 and _projection(t),
		"actual accepted t3 plant clears its own stale blocked mark before raising Installed")
	t.arena.observe_snapshot(t.snapshot,refused,t.last_frame)
	check(_mine_x(t)==0,"repaint with old refusal cannot resurrect blocked cue")
	axis(JOY_AXIS_RIGHT_X,1)
	axis(JOY_AXIS_RIGHT_Y,0 if gallery else -1)
	button(JOY_BUTTON_B)
	if t.advance_seconds(t.DT)!=1:return false
	var tag:="dash_blocked" if gallery else "dash_slide"
	check(t.arena.art_commands().filter(func(op:Dictionary)->bool:return op.get("private_motion")==tag).size()==2 and
		t.snapshot.mine_placed==3,"later Dash retains its own boundary presentation")
	host.free()
	return true
func _main()->void:
	for dims:Vector2i in [Vector2i(800,600),Vector2i(1024,720)]:
		for room:String in ["gallery","floodgate"]:
			if not await _case_layout(room,dims):
				printerr("No full layout probe ",room," ",dims)
				quit(1)
				return
	print("TRAPPER VIEWPORT checks=",count," failures=",bad)
	quit(int(bad!=0))
