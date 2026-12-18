extends SceneTree
const Trial:=preload("res://training/ingress_split/host.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
var host:Trial
func _initialize()->void: call_deferred("_main")
func button(code:int)->void:
	for down:bool in [true,false]:
		var e:=InputEventJoypadButton.new()
		e.pressed=down
		e.button_index=code
		root.push_input(e,true)
func axis(code:int,val:int)->void:
	var e:=InputEventJoypadMotion.new()
	e.axis=code
	e.axis_value=val
	root.push_input(e,true)
func pick(id:String)->bool:
	var b:Button=host.desk._buttons.get(id)
	if not is_instance_valid(b) or b.disabled:
		printerr("Missing live button ",id);return false
	b.grab_focus();button(JOY_BUTTON_A)
	return true
func _lane(room:String,policy:String)->bool:
	host=Trial.new();root.add_child(host);await process_frame
	if not pick("origin_counter") or not pick("launch") or not pick("room_"+room) or not pick("fight"):return false
	var duel:Control=host.active_duel
	if not is_instance_valid(duel):
		printerr("No live arena ",host.session.view());return false
	duel.set_physics_process(false)
	await process_frame
	var geometry:Array=duel.arena.art_commands().filter(func(op:Dictionary)->bool: return op.has("private_boundary"))
	if geometry.size()!=(1 if room=="gallery" else 2):
		printerr("Missing shared collision geometry"); return false
	var capture:Dictionary={}
	var final:Dictionary={}
	for t:int in range(1,241):
		if not is_instance_valid(host.active_duel):break
		var s:Dictionary=duel.snapshot
		var z:=C.hazard(s)
		var aim_x:=signi(s.enemy_x-s.x)
		var aim_y:=signi(s.enemy_y-s.y)
		var move_y:=-1 if policy=="cover" and t in [53,54,55] else 0
		axis(JOY_AXIS_LEFT_X,0);axis(JOY_AXIS_LEFT_Y,move_y)
		axis(JOY_AXIS_RIGHT_X,aim_x);axis(JOY_AXIS_RIGHT_Y,aim_y)
		if policy=="cover" and t<=55:
			if t==55:button(JOY_BUTTON_A)
		elif not z.is_empty() and s.phase=="warning" and t==z.from_tick and C.contains(z,s.x,s.y) and s.guard_ready<=t:
			button(JOY_BUTTON_X)
		elif s.riposte_until>t and s.light_ready<=t:
			button(JOY_BUTTON_A)
		if duel.advance_seconds(duel.DT)!=1:
			printerr("simulation did not advance ",t);return false
		final=duel.snapshot
		if t in [52,55]:capture[str(t)]={"hp":final.hp,"enemy":final.enemy_hp,"x":final.x,"y":final.y,"events":duel.last_events}
		if final.outcome!="running":break
	print("ROOM PROBE ",JSON.stringify({"room":room,"policy":policy,"tick":final.get("tick"),"hp":final.get("hp"),"enemy":final.get("enemy_hp"),"outcome":final.get("outcome"),"capture":capture}))
	var expected:Array={"gallery:cover":[217,12,0,"victory","cover_stops_contact"],"gallery:hold":[240,12,12,"running","cover_stops_contact"],"floodgate:cover":[217,6,0,"victory","damage"],"floodgate:hold":[134,12,0,"victory","parry"]}[room+":"+policy]
	if [final.tick,final.hp,final.enemy_hp,final.outcome]!=expected.slice(0,4) or not capture["52"].events.any(func(event:Dictionary)->bool: return event.kind==expected[4]):
		return false
	if final.outcome=="victory":
		if not host.last_submission.get("ok",false) or not pick("room_beacon"):return false
		var offers:Array=host.session.view().offers
		if offers.size()!=2 or not pick("item_"+str(offers[0].instance_id)) or not pick("accept"):return false
		if offers[0].instance_id!="b4475db2bf5b2e38016cca01d2083984627d33022efdc411ca4d944c96ca2555" or offers[1].instance_id!="5b54f9d4064c6e139cabd2dd818a8df632251e55938ec7c349774f2ee332cf1b":return false
		if host.session.dispatch({"kind":"secure","run_id":host.session.view().run_id,"node":"beacon","choice":offers[0].instance_id}).ok:return false
		print("BEACON ",room," ",policy," ",offers[0].instance_id," ",offers[1].instance_id)
	host.free()
	return true
func _main()->void:
	root.size=Vector2i(1024,720)
	for r:String in ["gallery","floodgate"]:
		for p:String in ["cover","hold"]:
			if not await _lane(r,p):quit(1);return
	quit()
