extends SceneTree
const C:=preload("res://core/combat/fixture_combat.gd")
const Pair:=preload("res://training/skill_pair/pair.gd")
const Scene:=preload("res://training/skill_pair/lab.tscn")
var n:=0
var bad:=0

func ck(ok:bool,msg:String):
	n+=1
	if not ok:
		printerr("FAIL: ",msg)
		bad+=1

func frame(s:Dictionary, mx:=0,my:=0,a:=0,ax:=1,ay:=0)->Dictionary:
	return {"tick":s.duel.tick+1,"actor_id":C.PLAYER,"move_x":mx,"move_y":my,"action_bits":a,"aim_x":ax,"aim_y":ay}

func step(s:Dictionary,mx:=0,my:=0,a:=0,use:=false,ax:=1,ay:=0)->Dictionary:
	var r:=Pair.step(s,frame(s,mx,my,a,ax,ay),use)
	ck(r.ok,"valid fixture frame "+str(s.duel.tick))
	return r.state

func _initialize():
	call_deferred("_test")

func _test():
	var s:=Pair.init("counter")
	var neutral:=C.initial_state("counter")
	for t in 30:
		var f:=frame(s)
		neutral=C.step(neutral,f).state
		s=step(s)
	ck(var_to_bytes(neutral)==var_to_bytes(s.duel),"no lab events is binary-neutral")
	var before:=s.duplicate(true)
	var preview:=Pair.shape(s,Vector2i.RIGHT)
	ck(s==before and preview.contact and preview.to.x-preview.from.x==300,"pure displacement forecast")
	var shove:=step(s,0,0,0,true)
	var ordinary:=step(s,0,0,C.LIGHT)
	ck(shove.duel.enemy_hp==12 and ordinary.duel.enemy_hp==11,"space costs immediate damage")
	ck(shove.duel.enemy_x-ordinary.duel.enemy_x==300 and shove.charge==0,"pushed actual enemy and spent real charge")
	shove=step(shove,0,0,C.LIGHT)
	ck(shove.duel.enemy_hp==12,"losing next close hit")
	var follow:=ordinary
	while follow.duel.phase!="warning":
		follow=step(follow)
	var unpinned:=step(follow,0,0,0,true)
	ck(unpinned.duel.enemy_x==follow.duel.enemy_x and unpinned.duel.warn_tick==follow.duel.warn_tick,"committed warning is not cancelled")
	while shove.duel.phase!="warning":
		shove=step(shove)
	ck(shove.duel.warn_tick>follow.duel.warn_tick+8,"buys time to reposition")
	var backward:=Pair.step(s,frame(s,0,0,0,-1),true)
	ck(backward.lab=="whiff" and backward.state.charge==0,"bad angle spends charge")
	var invalid:=frame(s);invalid.tick+=1
	ck(not Pair.step(s,invalid,true).ok and s==before,"invalid input cannot spend charge")
	# A genuine parry recharges a spent charge, just holding it does not.
	while shove.duel.tick < shove.duel.warn_tick+17:
		shove=step(shove)
	shove=step(shove,0,0,C.GUARD)
	ck(shove.charge==3,"verified parry restores shove")

	for enter_warning_from_move in [true,false]:
		s=step(Pair.init("trapper"),0,0,0,true)
		var too_early:=Pair.step(s,frame(s),true)
		ck(too_early.lab=="unavailable" and too_early.state.anchor_tick==s.anchor_tick,"minimum recast interval")
		while s.duel.phase!="warning":
			s=step(s,1 if enter_warning_from_move else 0)
		var zone:=C.hazard(s.duel)
		var active:int=zone.from_tick
		if not enter_warning_from_move:
			for i in 9:
				s=step(s,0,1)
		while s.duel.tick<active-1:
			s=step(s)
		var prev:=s.duplicate(true)
		preview=Pair.shape(s,Vector2i.RIGHT)
		var recall:=Pair.step(s,frame(s),true)
		var wait:=Pair.step(s,frame(s),false)
		ck(s==prev and preview.marked and preview.to==Vector2i.ZERO,"preview states return point, no mutation")
		ck(recall.lab=="recalled" and recall.state.duel.x==0 and recall.state.duel.y==0 and recall.state.anchor_tick==-1,"actual return to planted position")
		ck(recall.state.duel.hp==(12 if enter_warning_from_move else 6) and wait.state.duel.hp==(6 if enter_warning_from_move else 12),"same frame/attack both helps elsewhere and hurts inside original hazard")
		ck(recall.state.duel.dash_until==wait.state.duel.dash_until and not Pair.shape(recall.state,Vector2i.RIGHT).usable,"recall never grants iframes or rapid reuse")
		var repeat_result:=Pair.step(prev,frame(prev),true)
		ck(var_to_bytes(recall)==var_to_bytes(repeat_result),"same replay exact on recall")
	s=step(Pair.init("trapper"),0,0,0,true)
	while s.duel.tick<78: s=step(s)
	ck(not Pair.shape(s,Vector2i.RIGHT).marked and not Pair.shape(s,Vector2i.RIGHT).usable,"expiry forecast is exclusive and no same-tick renewal")
	var expired:=Pair.step(s,frame(s),false)
	ck(expired.lab=="expired" and expired.state.anchor_tick==-1 and expired.state.ready==154,"expired mark removed on time")
	# Presentation is an actual opt-in scene, not menu placeholders or a ticket endpoint.
	var d=Scene.instantiate()
	root.add_child(d); d.set_physics_process(false)
	var k:=InputEventKey.new(); k.physical_keycode=KEY_2; k.pressed=true;d.route_event(k)
	var key:=InputEventKey.new(); key.physical_keycode=KEY_C; key.pressed=true;d.route_event(key)
	d.advance_seconds(1.0/60)
	ck(d.last_lab=="planted" and d.layer.descriptor.marked and d.guide.text.contains("Возвратная нить"),"real keyboard, class UI and actual marker")
	for i in 9: d.advance_seconds(1.0/60)
	ck(d.lab.anchor_tick==1,"held key never repeats recast")
	key.pressed=false;d.route_event(key)
	var pad:=InputEventJoypadButton.new();pad.button_index=JOY_BUTTON_RIGHT_SHOULDER;pad.pressed=true;d.route_event(pad)
	d.advance_seconds(1.0/60)
	ck(d.last_lab=="recalled" and not d.layer.descriptor.marked,"actual gamepad recast and clear")
	var recorder := func(_frame: Dictionary) -> Dictionary: return {"ok": true}
	ck(not d.begin_challenge({}, [{}], recorder) and d._frames.is_empty(),
		"no expedition ticket, checkpoint recorder, or route log")
	d.queue_free()
	await process_frame
	print("SKILL PAIR LAB checks=%d failures=%d"%[n,bad])
	quit(1 if bad else 0)
