extends SceneTree
const B := preload("res://training/expedition_v2_stage/boundary.gd")
const R := preload("res://training/expedition_v2_stage/boss_replay.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const V := preload("res://core/skills/skill_frames_v2.gd")
var checks := 0
var errors := 0

func expect(result: bool, name: String) -> void:
	checks += 1
	if not result:
		errors += 1
		printerr("FAIL ",name)

func start(origin: String, slots: Array, threat := 0, manifest := R.MANIFEST_SHA) -> Array:
	var mark: Dictionary = B.new_profile("local_gate", B.CREATE_MODE).marker
	var entitlement := {"profile_id":"local_gate","origin":origin,"eligible_ids":V.REGISTRY_WHITELIST[origin],
		"manifest_sha":manifest,"graph_sha":"c".repeat(64)}
	var fixed := B.freeze_launch(mark,entitlement,{"run_id":"quarry","slots":slots})
	var attempt := {"run_id":"quarry","node":"boss","attempt":1,"route_head_sha":"a".repeat(64),
		"encounter":"quarry_boss","threat":threat}
	var ticket := B.issue(mark,fixed.launch,fixed.launch_sha,manifest,attempt)
	return [mark,fixed.launch,fixed.launch_sha,attempt,ticket.ticket]

func run(args: Array, raw: Variant, final := true) -> Dictionary:
	return R.replay(args[0],args[1],args[2],args[3],args[4],raw,final)

func _initialize() -> void:
	var fixtures := [
		["counter",["","","","guard"],"02010001280601020200012806020203000128060302040001280000020500013101010206000131010202070001280103","f1b4a626af09aacdf2f08d7c53977a6df4ff4be1ff6953d3da0594a03383c3df",0],
		["trapper",["","mine","",""],"02010001310401020200012804020203000128040302040001280000020500013102010206000128020202070001280203","99579f63087d7746d1788ab76090f6055399e3368b527a57522ba586a2ef23fd",276]]
	for q in fixtures:
		var a := start(q[0],q[1])
		var wire: PackedByteArray = q[2].hex_decode()
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(wire)
		expect(hash.finish().hex_encode() == q[3], "independent vector hash")
		var prefix := run(a,wire,false)
		expect(prefix.get("ok",false) and prefix.state.tick == 7 and prefix.state.x == q[4]
			and prefix.state.enemy_x == 792 and prefix.pressed == 0,"baseline prefix")
		expect(run(a,wire).get("error") == "nonterminal","no nonterminal proof")
		for probe in [[0,1],[2,1],[3,2],[4,81],[5,7],[6,2],[13,1]]:
			var mutated := wire.duplicate()
			mutated[probe[0]] = probe[1]
			expect(not run(a,mutated,false).ok,"malformed frame")
		var tampered := a.duplicate(true)
		tampered[4].threat = 1
		expect(run(tampered,wire,false).get("error") == "ticket_mismatch","fake ticket")
		tampered = a.duplicate(true)
		tampered[3].attempt = 2
		expect(run(tampered,wire,false).get("error") == "ticket_mismatch","stale attempt")
	var raw := "02010001280601".hex_decode()
	expect(run(start("counter",["","","","shove"]),raw,false).get("error") == "unsupported_boss_skill","training skill refused")
	expect(run(start("counter",["","","","guard"],0,"d".repeat(64)),raw,false).get("error") == "manifest_unavailable","unknown manifest")
	expect(run(start("counter",["","","","guard"]),[1,2,3]).get("error") == "frame_tape_size","no array coercion")
	for origin in ["counter","trapper"]:
		for threat in [0,1]:
			_terminal(origin,threat,false)
			_terminal(origin,threat,true)
	print("STAGED BOSS REPLAY checks=%d failures=%d" % [checks,errors])
	quit(0 if errors == 0 else 1)

func _winner_policy(s: Dictionary, behavior: String) -> Dictionary:
	var f := {"tick":s.tick+1,"actor_id":C.PLAYER,"move_x":0,"move_y":0,
		"aim_x":signi(s.enemy_x-s.x),"aim_y":signi(s.enemy_y-s.y),"action_bits":0}
	if f.aim_x == 0 and f.aim_y == 0:
		f.aim_x = 1
	var zone := C.hazard(s)
	match behavior:
		"counter":
			if s.phase == "warning" and f.tick == zone.from_tick:
				f.action_bits = C.GUARD
			elif f.tick < s.riposte_until and s.phase != "active":
				# Aim at the actual position after a committed lunge, not at its old marker.
				f.action_bits = C.LIGHT
		"mine":
			var span := maxi(absi(s.enemy_x-s.x), absi(s.enemy_y-s.y))
			if s.phase == "approach" and s.mine_placed < 0 and span > 340 and f.tick >= s.mine_ready:
				f.action_bits = C.PLACE
			if s.phase in ["recover", "relocate"]:
				f.move_x = -signi(s.x)
				f.move_y = -signi(s.y)
			elif not zone.is_empty() and C.contains(zone, s.x, s.y):
				if zone.shape == "strip" and zone.half_x < zone.half_y:
					f.move_x = -1
				else:
					f.move_y = 1
		"old_walk_light":
			# The independent control that beat the training fixture.
			f.action_bits = C.LIGHT
			f.move_x = signi(s.enemy_x - s.x) if absi(s.enemy_x - s.x) > 160 else 0
			if s.phase in ["warning","active"]:
				f.move_x = 0
				f.move_y = 1 if s.y < s.strike_y + 129 else 0
			else:
				f.move_y = -signi(s.y)
	return f

func _terminal(origin: String, threat: int, skilled: bool) -> void:
	var args := start(origin,["","","","guard" if origin == "counter" else "mine"],threat)
	var bound := B.bind(args[0],args[1],args[2],R.MANIFEST_SHA,args[3],args[4])
	var lock: V.Lock = bound.lock
	var state := C.initial_state(origin,"quarry_boss",threat)
	var tape := PackedByteArray()
	var prior := 0
	while state.outcome == "running":
		var behavior := ("counter" if origin == "counter" else "mine") if skilled else "old_walk_light"
		var control := _winner_policy(state,behavior)
		var intended: int = {0:0,C.LIGHT:1,C.DASH:2,C.GUARD:6,C.PLACE:6}[control.action_bits]
		var slot := intended if prior == 0 else prior
		var edge := V.NONE
		var actual := 0
		if prior == 0 and intended != 0:
			edge = V.PRESS
			actual = control.action_bits
		elif prior != 0:
			if prior == intended:
				edge = V.HOLD
				actual = C.LIGHT if prior == 1 else 0
			else:
				edge = V.RELEASE
		if intended == 6 and edge == V.PRESS and control.aim_x == 0 and control.aim_y == 0:
			control.aim_x = 1
		var f := {"version":2,"tick":control.tick,"actor_id":1,
			"move_x":control.move_x,"move_y":control.move_y,"aim_x":control.aim_x,"aim_y":control.aim_y,
			"action_slot":slot,"edge":edge}
		var encoded := V.encode(f,lock,f.tick,prior)
		if encoded.is_empty():
			expect(false,"independent fixture attempted invalid frame")
			return
		tape.append_array(encoded)
		prior=0 if edge == V.RELEASE else slot
		control.action_bits=actual
		state=C.step(state,control).state
	var proof := run(args,tape)
	expect(proof.ok and proof.state == state and state.outcome == ("victory" if skilled else "death"),"terminal parity")
	expect(run(args,tape) == proof,"same tape same outcome and digest")
	tape.append_array(PackedByteArray([0,0,0,0,0,0,0]))
	expect(run(args,tape).get("error") == "post_terminal_frame","reject append after terminal")
