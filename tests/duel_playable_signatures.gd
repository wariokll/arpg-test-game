extends SceneTree
const Duel := preload("res://ui/duel/duel.tscn")
const Core := preload("res://core/combat/fixture_combat.gd")
const S := preload("res://core/combat/signature_rules.gd")
const V := preload("res://ui/duel/signature_view.gd")
var checks := 0
var failures := 0

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func _initialize() -> void:
	call_deferred("_test")

func deliver(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode=k
	e.pressed=down
	deliver(e)

func axis(a: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis=a
	e.axis_value=v
	deliver(e)

func button(b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index=b
	e.pressed=down
	deliver(e)

func init_duel(size: Vector2i, origin: String, signature: String) -> Control:
	root.size=size
	var d: Control=Duel.instantiate()
	root.add_child(d)
	d.set_physics_process(false)
	# Test-only fixture: initialize via the real reducer. No UI command can equip it.
	d._start_from(Core.initial_state(origin,"quarry_boss",0,[signature]))
	return d

func tagged(ops: Array, marker: String) -> Array:
	return ops.filter(func(op: Dictionary) -> bool: return op.get("signature_visual")==marker)

func verify_hulls() -> void:
	var radius:=S.FAN_RANGE
	for heading in [Vector2i.RIGHT,Vector2i(1,1),Vector2i.LEFT,Vector2i(-1,1)]:
		var h:=V.fan_hulls(heading,radius)
		expect(h.size()==2,"distinct lobes in canonical and rotated cases")
		var mismatches: int = 0
		for x in range(-radius-1,radius+2):
			for y in range(-radius-1,radius+2):
				var at:=Vector2(x,y)
				var inside:=Geometry2D.is_point_in_polygon(at,h[0]) or Geometry2D.is_point_in_polygon(at,h[1])
				if S.fan_contains(x,y,heading.x,heading.y)!=inside: mismatches+=1
		expect(mismatches==0,"exact world lattice occupancy for heading "+str(heading)+": "+str(mismatches)+" disagreements")

func fan_case(dims: Vector2i) -> void:
	var d:=init_duel(dims,"trapper",S.TRAP)
	await process_frame
	await process_frame
	expect(root.size==dims and d.arena.size.x>650,"laid out at actual window "+str(dims))
	axis(JOY_AXIS_RIGHT_X,1)
	button(JOY_BUTTON_Y,true)
	button(JOY_BUTTON_Y,false)
	var frozen := {}
	var active_seen := false
	var fired := false
	for i in range(1,48):
		if i==2:
			axis(JOY_AXIS_LEFT_Y,1)
			axis(JOY_AXIS_RIGHT_X,-1) # Cannot steer already placed trap.
		if i==7: axis(JOY_AXIS_LEFT_Y,0)
		d.advance_seconds(1.0/Core.HZ)
		var view: Dictionary=d.arena.signature_mine_view()
		var proof: Array=d.arena.art_commands()
		var fills:=tagged(proof,"fan_lobe")
		if i==1:
			frozen=view.zone
			expect(frozen.heading_x==1 and frozen.armed_tick==19 and view.warmup_left==18 and fills.is_empty(),
				"actual placement opens outline-only warmup with published heading")
		if not view.is_empty():
			expect(view.zone==frozen,"snapshot view stays tied to placement")
			expect(view.eligible==(i>19) and fills.size()==(2 if i>19 else 0),
				"only eligible activation fills the two lobes")
			expect(d.arena._mine_ops().all(func(op: Dictionary) -> bool: return op.type!="fill" or op.get("signature_visual")=="fan_lobe"),
				"mine draws no center disk or accidental filled hardware")
			var c:=Vector2(frozen.x,frozen.y)
			var pos: Vector2=d.arena.screen_point(c+Vector2(88,0))
			var origin: Vector2=d.arena.screen_point(c)
			expect(not Geometry2D.is_point_in_polygon(pos,view.panels[0]) and not Geometry2D.is_point_in_polygon(pos,view.panels[1])
				and not Geometry2D.is_point_in_polygon(origin,view.panels[0]) and not Geometry2D.is_point_in_polygon(origin,view.panels[1]),
				"projected centre stays visibly empty")
		if i==19:
			expect(view.warmup_left==0 and view.first_entry_tick==20 and view.progress==1.0 and fills.is_empty(),
				"armed edge completes timer without falsely showing an eligible trigger yet")
		if i==20:
			active_seen=fills.size()==2 and fills[0].points==view.panels[0] and fills[1].points==view.panels[1]
			var rims:=tagged(proof,"fan_rim")
			var actors:=proof.filter(func(op: Dictionary) -> bool: return String(op.get("key","")).begins_with("heart_phase"))
			expect(rims.size()==4 and actors.size()==1 and proof.find(fills[0])<proof.find(actors[0])
				and proof.find(rims[0])>proof.find(actors[0]),"lobe fill remains on ground; border readable over the sprite")
		for e in d.last_events:
			if e.kind=="damage" and S.TRAP in e.tags:
				fired=e.amount==6 and e.mine_zone==frozen and i>19
				expect(view.is_empty() and fills.is_empty(),"spent fan disappears in the same tick")
	expect(active_seen and fired,"live path crossed a displayed eligible lobe")
	root.remove_child(d)
	d.queue_free()
	await process_frame

func pulse_case(dims: Vector2i, forwards: bool) -> void:
	var d:=init_duel(dims,"counter",S.COUNTER)
	await process_frame
	await process_frame
	var armed := false
	for i in 90:
		var s: Dictionary=d.snapshot
		var z:=Core.hazard(s)
		if s.phase=="warning" and s.tick+1==z.from_tick:
			key(KEY_Q,true)
			key(KEY_Q,false)
		d.advance_seconds(1.0/Core.HZ)
		expect(d.arena.signature_pulse_ops().is_empty(),"guard and windup do not paint outgoing pulse")
		if d.snapshot.riposte_until>0:
			armed=true
			break
	expect(armed,"received legal parry window")
	if forwards:
		key(KEY_A,true)
		for i in 4:
			d.advance_seconds(1.0/Core.HZ)
		key(KEY_A,false)
		axis(JOY_AXIS_RIGHT_X,1)
	else:
		axis(JOY_AXIS_RIGHT_Y,1)
	button(JOY_BUTTON_A,true)
	button(JOY_BUTTON_A,false)
	d.advance_seconds(1.0/Core.HZ)
	var marker:=tagged(d.arena.art_commands(),"pulse_direction")
	var out: Array=d.last_events.filter(func(e: Dictionary) -> bool: return S.COUNTER in e.tags)
	expect(marker.size()==4 and marker.all(func(op: Dictionary) -> bool: return op.type=="line") and out.size()==1,
		"only an authoritative Counterpulse attempt emits a direction marker, never a filled range")
	if marker.size()==4:
		var pts: PackedVector2Array=marker[2].points
		var p:=Vector2(d.snapshot.x,d.snapshot.y)
		var tip: Vector2=d.arena.pointer_world_at(pts[-1],p)-d.arena.pointer_world_at(pts[0],p)
		var target:=Vector2(48,0) if forwards else Vector2(0,48)
		expect(tip.distance_to(target)<0.01 and marker[2].points[0].distance_to(pts[-1])<70,
			"projected arrow follows accepted InputFrame and short symbolic length")
	if out.size()==1:
		expect(out[0].kind==("damage" if forwards else "miss"),"direction matches actual narrow eligibility")
	var shot_snapshot: Dictionary = d.snapshot.duplicate(true)
	var shot_events: Array = d.last_events.duplicate(true)
	var shot_frame: Dictionary = d.last_frame.duplicate()
	d.arena.observe_snapshot(shot_snapshot,[])
	expect(d.arena.signature_pulse_ops()==marker,"same-tick repaint without events preserves the cue")
	for i in range(1,V.PULSE_TICKS+1):
		d.advance_seconds(1.0/Core.HZ)
		d.arena.observe_snapshot(d.snapshot,shot_events,shot_frame)
		if i==V.PULSE_TICKS:
			d.arena.observe_snapshot(d.snapshot,shot_events,shot_frame)
			expect(d.arena.signature_pulse_ops().is_empty(),"replayed visual metadata cannot extend cue lifetime")
		expect((not d.arena.signature_pulse_ops().is_empty())==(i<V.PULSE_TICKS),"bounded tick-driven accent lifetime")
	# Reset while the cue is live, not just after it expires.
	d.arena.observe_snapshot(shot_snapshot,shot_events,shot_frame)
	expect(not d.arena.signature_pulse_ops().is_empty(),"rewound visual capture has its own confirmed event")
	d._start_from(Core.initial_state("counter","quarry_boss",0,[S.COUNTER]))
	expect(d.arena.signature_pulse_ops().is_empty(),"real new battle clears cue")
	root.remove_child(d)
	d.queue_free()
	await process_frame

func _test() -> void:
	root.content_scale_size=Vector2i.ZERO
	verify_hulls()
	await fan_case(Vector2i(800,600))
	await fan_case(Vector2i(960,640))
	await pulse_case(Vector2i(800,600),true)
	await pulse_case(Vector2i(960,640),false)
	if failures==0: print("DUEL SIGNATURE ART PASS checks=",checks)
	quit(0 if failures==0 else 1)
