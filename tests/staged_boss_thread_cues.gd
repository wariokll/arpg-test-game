extends "./staged_boss_thread_manual.gd"
## Compare actual draw commands and export an optional reconstruction sample.
const Cue:=preload("res://art/pixel_quarry/thread_cues/presentation.gd")
const F:=preload("res://art/quarry/footprint.gd")
const Witness:=preload("./staged_boss_return_thread.gd")
var _samples:Array=[]
var _textures:Dictionary={}
var _out:=""
func named(ops:Array)->Array:
	return ops.filter(func(op): return op.type=="thread_cue")
func art()->Array:
	return desk._arena.art_commands()
func cue(stage:String)->Array:
	return named(art()).filter(func(op): return op.key==stage)
func to_xy(p:Vector2)->Array:
	return [p.x,p.y]
func rect(r:Rect2)->Array:
	return [r.position.x,r.position.y,r.size.x,r.size.y]

func collect(tag:String)->void:
	if _out.is_empty(): return
	var recorded:Array=[]
	var protected_ops:=lines(desk._arena.snapshot) if not desk._arena.threat_view().is_empty() else []
	for source:Dictionary in art():
		var op:=source.duplicate()
		if source.type=="line" and source in protected_ops:
			op["protected"]=true
		op.color=[op.color.r8,op.color.g8,op.color.b8,op.color.a8]
		if op.type in ["sprite","thread_cue"]:
			var cue_ink:bool=op.type=="thread_cue"
			var id:String=("thread@"+op.key) if cue_ink else op.key
			if not _textures.has(id):
				var tex:Texture2D=Cue.GLYPHS[id.trim_prefix("thread@")] if cue_ink else desk._arena.pixel_texture(op.key)
				var file:="%02d-texture.png"%_textures.size()
				_textures[id]=file
				expect(tex.get_image().save_png(_out.path_join(file))==OK,"capture source texture, not the GPU")
			op.tex=_textures[id]
			op.rect=rect(op.rect)
			op.erase("pivot")
			if op.has("omit"):
				var points:Array=[]
				for p:Vector2 in op.omit: points.append(to_xy(p))
				op.omit=points
		else:
			var xy:Array=[]
			for p:Vector2 in op.points: xy.append(to_xy(p))
			op.points=xy
		recorded.append(op)
	_samples.append({"title":tag,"ops":recorded,"size":to_xy(desk._arena.size)})

func lines(snapshot:Dictionary)->Array:
	var z:=C.hazard(snapshot)
	var danger:Dictionary=desk._arena.threat_view()
	var p:PackedVector2Array=danger.outline.duplicate()
	p.remove_at(p.size()-1)
	var signals:=F.commands(p,F.Phase.ACTIVE if danger.mode=="active" else F.Phase.WINDUP)
	return signals+desk._arena._lunge_marker(z)

func verify_layer(ops:Array, exact:Array)->void:
	var found:Array=named(ops)
	expect(not found.is_empty(),"there is a real cue drawn")
	var last_cue:=ops.find(found.back())
	for op:Dictionary in exact:
		expect(ops.find(op)>last_cue,"all native hazard operations follow the thread")
	if found.is_empty(): return
	var last:Dictionary=found.back()
	var shift:Vector2=last.rect.position+Vector2(11,12)*Cue.ZOOM
	expect(shift==last.pivot,"texel clipping did not shift the authoritatively projected pivot")

func prove_expiry()->void:
	desk._discard()
	tap_key(KEY_ENTER)
	tap_key(KEY_Q)
	ticks()
	# Wait out the real marker while keeping the original hit harmless.
	key(KEY_S,true)
	ticks(14)
	key(KEY_S,false)
	while desk._state.boss.tick+1<desk._state.anchor.expires: ticks()
	expect(not named(art()).is_empty() and cue("expired").is_empty(),"no expiry shown before its authoritative event")
	ticks()
	expect(desk._effects.has("thread_expired") and cue("expired").size()==1,"single event creates the expired token")
	expect(desk._arena._visual_token.stage=="expired","capture the actual expiry only once")
	desk._arena.set_reduced_effects(true)
	var tick:int=desk._state.boss.tick
	ticks(11)
	expect(desk._state.boss.tick==tick+11 and cue("expired").size()==1 and cue("fray").is_empty(),"reduced token stays static during original lifetime")
	ticks(desk._arena.TOKEN_TICKS-11)
	expect(named(art()).is_empty(),"reduced token disappears at the same fixed expiry")
	proof(desk._state,desk._tape)

func lunge_sample()->void:
	# Fixed phase-II evidence from the existing authoritative replay witness.
	# No synthetic hazard and no editing a snapshot to put cues on the arrow.
	var packet:Array=desk._preview_packet()
	var sim:=Witness.Sim.new(packet)
	while sim.s.boss.outcome=="running" and sim.s.boss.tick<1000:
		var d:Dictionary=sim.s.boss
		if d.boss_phase==1 and d.phase=="relocate" and sim.s.pressed==0: break
		var z:=C.hazard(d)
		var move:=Vector2i.ZERO
		var action:=0
		var aim:=Vector2i(signi(d.enemy_x-d.x),signi(d.enemy_y-d.y))
		if aim==Vector2i.ZERO: aim=Vector2i.RIGHT
		if d.phase=="approach" and d.mine_placed<0 and maxi(absi(d.enemy_x-d.x),absi(d.enemy_y-d.y))>340 and d.tick+1>=d.mine_ready:
			action=4
		if d.phase in ["recover","relocate"]: move=Vector2i(-signi(d.x),-signi(d.y))
		elif not z.is_empty() and C.contains(z,d.x,d.y): move=Vector2i.LEFT if z.shape=="strip" and z.half_x<z.half_y else Vector2i.DOWN
		if not sim.tick(action,move,aim): break
	expect(sim.s.boss.boss_phase==1 and sim.s.boss.phase=="relocate","native mine play reaches the real phase-II relocation")
	if sim.s.boss.boss_phase!=1 or sim.s.boss.phase!="relocate": return
	sim.tick(6)
	for i in 6: sim.tick(0,Vector2i.RIGHT)
	for i in 60:
		if sim.s.boss.phase=="warning" or sim.s.boss.outcome!="running": break
		sim.tick()
	var z:=C.hazard(sim.s.boss)
	expect(z.get("behavior")=="lunge","phase II aims existing strip/lunge")
	if z.get("behavior")!="lunge": return
	while sim.s.boss.tick<z.from_tick-1: sim.tick()
	desk._arena.set_thread_projection({}, {})
	desk._arena.set_reduced_effects(false)
	desk._arena.observe_snapshot(sim.s.boss,[])
	desk._arena.set_thread_projection(sim.s,T.preview(sim.s))
	var arrow:Array=desk._arena._lunge_marker(z)
	expect(arrow.size()==4,"real projected lunge commands in test")
	verify_layer(art(),lines(sim.s.boss))
	collect("Actual phase II lunge warning · ready anchor")
	var previous:=sim.s
	sim.tick(6)
	expect(sim.s.boss.tick==235 and sim.effects.back()==[235,"thread_recalled"],"authoritative lunge replay confirms arrival")
	desk._arena.observe_thread_effect(previous,sim.s,["thread_recalled"])
	desk._arena.observe_snapshot(sim.s.boss,sim.events)
	desk._arena.set_thread_projection(sim.s,T.preview(sim.s))
	verify_layer(art(),lines(sim.s.boss))
	collect("Actual phase II lunge active · recall")
	var proof:=T.replay(packet[0],packet[1],packet[2],packet[3],packet[4],sim.data,false)
	expect(proof.ok and proof.state==sim.s,"integrated lunge frame still verifies with real replay")

func clear_floor_sample()->void:
	desk._discard()
	desk._arena.set_reduced_effects(false)
	tap_key(KEY_ENTER)
	tap_key(KEY_Q)
	ticks()
	key(KEY_S,true)
	key(KEY_A,true)
	ticks(27)
	key(KEY_S,false)
	key(KEY_A,false)
	expect(cue("ready").size()==1,"ready anchor remains on free floor after diagonal movement")
	collect("Actual free floor · ready anchor")
	tap_key(KEY_Q)
	ticks()
	expect(cue("arrival").size()==1 and not cue("stitch").is_empty(),"actual wider recall renders sparse stitches")
	collect("Actual free floor · recall")
	proof(desk._state,desk._tape)

func _checkbox_under(node:Node)->CheckButton:
	if node is CheckButton: return node
	for child:Node in node.get_children():
		var found:=_checkbox_under(child)
		if found!=null: return found
	return null

func confirm_only_ui(checkbox:CheckButton,pad:bool)->void:
	checkbox.grab_focus()
	expect(root.gui_get_focus_owner()==checkbox,"focused actual toggle Control")
	var earlier:Dictionary=desk._state.duplicate(true)
	var tape:PackedByteArray=desk._tape.duplicate()
	var expected:bool=not checkbox.button_pressed
	if pad: tap_button(JOY_BUTTON_A)
	else: tap_key(KEY_SPACE)
	expect(checkbox.button_pressed==expected and desk._arena._reduced_effects==expected,"same native UI activation toggles reduced FX")
	expect(desk._input_state._queued.is_empty() and desk._tape==tape and desk._state==earlier,
		"UI accept queues no move and mutates no live state or tape")
	var step:int=earlier.boss.tick+1
	var neutral:=V.encode({"version":2,"tick":step,"actor_id":V.ACTOR,
		"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_slot":0,"edge":V.NONE},desk._lock,step,0)
	var verified:=T.advance(earlier,desk._lock,neutral)
	ticks()
	expect(verified.ok and desk._state==verified.state and desk._tape.slice(tape.size())==neutral
		and desk._state.boss.x==earlier.boss.x and desk._state.boss.y==earlier.boss.y,
		"next tick contains only the ordinary neutral frame; no lateral step or hidden combat edge")

func hud_routing()->void:
	tap_key(KEY_ENTER)
	var checkbox:=_checkbox_under(desk)
	expect(checkbox!=null,"reduced mode UI exists")
	if checkbox==null: return
	confirm_only_ui(checkbox,false)
	# Default headless mapping lacks gamepad accept. Exercise an overlapping
	# binding through actual GUI input with a temporary test-only mapping.
	var alias:=InputEventJoypadButton.new()
	alias.button_index=JOY_BUTTON_A
	var existing:=InputMap.action_has_event(&"ui_accept",alias)
	if not existing: InputMap.action_add_event(&"ui_accept",alias)
	confirm_only_ui(checkbox,true)
	desk._arena.grab_focus()
	var x:int=desk._state.boss.x
	key(KEY_SPACE,true)
	ticks()
	expect(desk._state.boss.x==x+92 and desk._state.pressed==V.SHARED_DASH,"arena Space still starts one native dash")
	checkbox.grab_focus()
	key(KEY_SPACE,false)
	ticks()
	expect(desk._state.pressed==0 and edge_count(V.SHARED_DASH,V.PRESS)==1
		and edge_count(V.SHARED_DASH,V.RELEASE)==1,"release crosses new UI focus, closing one legal dash edge")
	desk._arena.grab_focus()
	button(JOY_BUTTON_A,true)
	ticks()
	expect(desk._state.pressed==V.SHARED_LIGHT,"arena pad A still starts shared light")
	checkbox.grab_focus()
	button(JOY_BUTTON_A,false)
	ticks()
	expect(desk._state.pressed==0 and edge_count(V.SHARED_LIGHT,V.PRESS)==1
		and edge_count(V.SHARED_LIGHT,V.RELEASE)==1,"pad release reaches adapter despite GUI ownership")
	proof(desk._state,desk._tape)
	if not existing: InputMap.action_erase_event(&"ui_accept",alias)
	desk._discard()
	desk._arena.set_reduced_effects(false)

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-dir="): _out=arg.trim_prefix("--proof-dir=")
	desk=Manual.instantiate()
	root.add_child(desk)
	desk.set_physics_process(false)
	await viewport_at(Vector2i(960,640))
	hud_routing()
	tap_key(KEY_ENTER)
	tap_key(KEY_Q)
	ticks()
	expect(cue("planted").size()==1 and cue("ready").is_empty(),"placed glyph mirrors stamped state")
	ticks()
	tap_key(KEY_Q)
	ticks()
	expect(cue("arrival").is_empty() and desk._arena._visual_token.is_empty()
		and desk._effects==["thread_unavailable"],"refused early recast does not mint a token")
	expect(cue("planted")[0].pivot==desk._arena.screen_point(Vector2(desk._state.anchor.at)),"anchor and ground share projection")
	key(KEY_S,true)
	ticks(7)
	key(KEY_S,false)
	expect(cue("ready").size()==1,"ready mark appears on first authoritative projected recall")
	tap_key(KEY_Q)
	ticks()
	expect(cue("arrival").size()==1 and desk._effects==["thread_recalled"],"accepted second edge creates one arrival")
	# Frozen cue while paused or focus is lost: same operations, state and tape.
	var preserved:Dictionary=desk._state.duplicate(true)
	var recorded:PackedByteArray=desk._tape.duplicate()
	var frozen:=named(art())
	desk.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	expect(desk.advance_seconds(0.25)==0 and desk._state==preserved and desk._tape==recorded and named(art())==frozen,
		"focus/pausing never ages or recreates the token")
	desk._arena.set_reduced_effects(true)
	expect(cue("arrival").size()==1 and cue("stitch").is_empty() and desk._state==preserved and desk._tape==recorded,
		"reduced has one static arrival and no write to state or tape")
	desk._arena.set_reduced_effects(false)
	tap_key(KEY_ESCAPE)
	ticks(desk._arena.TOKEN_TICKS-1)
	expect(cue("arrival").size()==1,"full token remains on penultimate authoritative tick")
	ticks()
	expect(named(art()).is_empty(),"full token removed only on the boundary")
	proof(desk._state,desk._tape)
	prove_expiry()
	clear_floor_sample()
	desk._discard()
	desk._arena.set_reduced_effects(false)
	tap_key(KEY_ENTER)
	tap_key(KEY_Q)
	ticks()
	key(KEY_S,true)
	ticks(7)
	key(KEY_S,false)
	while desk._state.boss.phase!="warning": ticks()
	var z:=C.hazard(desk._state.boss)
	while desk._state.boss.tick<z.from_tick-1: ticks()
	verify_layer(art(),lines(desk._state.boss))
	collect("Actual phase I warning · ready anchor")
	tap_key(KEY_Q)
	ticks()
	expect(desk._state.boss.hp==12 and desk._effects==["thread_recalled"],"cue joins genuine recall on the attack tick")
	verify_layer(art(),lines(desk._state.boss))
	collect("Actual phase I active · recall")
	desk._arena.set_reduced_effects(true)
	collect("Actual phase I active · reduced")
	proof(desk._state,desk._tape)
	lunge_sample()
	if not _out.is_empty():
		var file:=FileAccess.open(_out.path_join("manual-thread-commands.json"),FileAccess.WRITE)
		file.store_string(JSON.stringify(_samples))
	print("STAGED BOSS CUES checks=%d failures=%d"%[checked,failures])
	quit(1 if failures else 0)
