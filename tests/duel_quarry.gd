extends SceneTree
## Verify the actual playable arena, not the isolated art study. Works as an external PCK test.
const C := preload("res://core/combat/fixture_combat.gd")
const F := preload("res://art/quarry/footprint.gd")
const A := preload("res://ui/duel/duel_arena.gd")
const Duel := preload("res://ui/duel/duel.tscn")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func _initialize() -> void:
	call_deferred("_test")

func _key(d: Control, code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = pressed
	d.route_event(ev)

func _test() -> void:
	var d := Duel.instantiate()
	root.add_child(d)
	d.set_physics_process(false)
	for dims in [Vector2i(960,640),Vector2i(800,600)]:
		root.content_scale_size = Vector2i.ZERO
		root.size = dims
		await process_frame
		await process_frame
		var arena: Control = d.arena
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(arena.get_global_rect()),"actual arena in viewport")
		check(arena.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST,"nearest-native art filtering")
		for hero in ["counter","trapper"]:
			d.start(hero)
			var now := 0
			var saw := {}
			while d.snapshot.phase != "recover" and now < 180:
				d.advance_seconds(1.0/60.0)
				now += 1
				var s: Dictionary = d.snapshot
				if saw.has(s.phase):
					continue
				saw[s.phase] = true
				var copy := s.duplicate(true)
				var ops: Array = arena.art_commands()
				check(s==copy,"art never mutates reducer snapshot")
				var sprites := {}
				for i in ops.size():
					var op: Dictionary = ops[i]
					if op.type=="sprite":
						check(arena.pixel_texture(op.key).get_width()>0, "imported sprite in execution target")
						sprites[op.key] = op
				var actor_key := "guardian" if hero=="counter" else "trapper"
				var actor: Dictionary = sprites.get(actor_key,{})
				check(not actor.is_empty(),"player is a native pixel asset")
				if actor.is_empty():
					continue
				var player: Vector2 = arena.screen_point(Vector2(s.x,s.y))
				var enemy_sprite: Dictionary = sprites.get("sentinel_attack" if s.phase=="active" else "sentinel",{})
				check(not enemy_sprite.is_empty(),"sentinel is a native pixel asset")
				if enemy_sprite.is_empty():
					continue
				check(actor.pivot == player and actor.rect.position.is_equal_approx(player-Vector2(24,44)*2.0),
					"player art has exact foot registration")
				check(enemy_sprite.pivot == arena.screen_point(Vector2(s.enemy_x,s.enemy_y)),"enemy art has exact foot registration")
				check(sprites.has("cavern") and sprites.has("set_bench"),"backdrop and main slab are both native pixel art")
				check(sprites.has("set_furnace") and sprites.has("set_fissure"),"paired local accents visible in camera")
				check(sprites.has("slab_0") and sprites.has("slab_1") and sprites.has("slab_2"),"three pixel tile motifs drawn")
				var v: Dictionary = arena.threat_view()
				if hero=="counter" and s.phase in ["approach","active"]:
					for arg in OS.get_cmdline_user_args():
						if arg.begins_with("--proof-dir="):
							write_proof(d,dims,ops,arg.trim_prefix("--proof-dir="),s.phase)
				if s.phase=="active":
					check(sprites.has("hurt_0"),"short pixel burst on real incoming damage")
				if s.phase not in ["warning","active"]:
					check(v.is_empty(),"no fake telegraph outside danger")
					continue
				check(v.zone==C.hazard(s) and v.outline.size()==49,"original reducer hazard used")
				var phase := F.Phase.WINDUP if s.phase=="warning" else F.Phase.ACTIVE
				var boundary: PackedVector2Array = v.outline.duplicate()
				boundary.remove_at(48)
				var expected := F.commands(boundary,phase)
				var surface_count := 2 if phase==F.Phase.ACTIVE else expected.size()-1
				check(ops.slice(-surface_count)==expected.slice(1,1+surface_count),"post-occlusion rim and phase match palette")
				if phase==F.Phase.ACTIVE:
					for stripe in expected.slice(3):
						check(ops.find(stripe)>=0 and ops.find(stripe)<ops.find(actor) and ops.find(stripe)<ops.find(enemy_sprite),
							"hazard hatch stays on ground, not on characters")
				var fill_index := ops.find(expected[0])
				check(fill_index>=0 and fill_index<ops.find(actor) and fill_index<ops.find(enemy_sprite), "danger fill is below both actors")
				for p: Vector2 in boundary:
					var wp: Vector2 = arena.pointer_world_at(p,Vector2(s.x,s.y))
					check(absf(wp.distance_to(Vector2(v.zone.x,v.zone.y))-v.zone.radius)<0.003,
						"visible footprint inverse-maps to original exact rim")
				arena.art_enabled = false
				check(arena.art_commands().slice(-surface_count)==expected.slice(1,1+surface_count),
					"debug art fallback never changes footprint geometry")
				arena.art_enabled = true
			check(saw.has("warning") and saw.has("active") and saw.has("recover"),"real timed phase changes in duel")
			for i in 9:
				d.advance_seconds(1.0/60.0)
			check(arena._impact_ops().is_empty(),"impact burst is gone after nine deterministic ticks")
		d.start("trapper")
		_key(d,KEY_E,true)
		_key(d,KEY_E,false)
		d.advance_seconds(1.0/60.0)
		check(d.snapshot.mine_placed>=0,"keyboard places real mine")
		var mine_at := Vector2(d.snapshot.mine_x,d.snapshot.mine_y)
		var primed_ops: Array = arena._mine_ops()
		for i in C.MINE_ARM:
			d.advance_seconds(1.0/60.0)
		var armed_ops: Array = arena._mine_ops()
		check(primed_ops[0].points==armed_ops[0].points and primed_ops[-1].type=="line" and armed_ops[-1].type=="fill",
			"mine arming changes symbol but not region")
		for p: Vector2 in armed_ops[0].points:
			var wp: Vector2 = arena.pointer_world_at(p,Vector2(d.snapshot.x,d.snapshot.y))
			check(absf(wp.distance_to(mine_at)-C.MINE_RADIUS)<0.003,"mine rendering uses actual reducer radius")
		_key(d,KEY_A,true)
		for i in 105:
			d.advance_seconds(1.0/60.0)
		_key(d,KEY_A,false)
		check(d.snapshot.x == -C.LIMIT,"keyboard reaches unchanged fixture wall")
		var arena_edge: Array = arena._field_ops()
		var wall: PackedVector2Array = arena_edge[-1].points
		check(wall[0]==arena.screen_point(Vector2(-C.LIMIT,-C.LIMIT)) and wall[3]==arena.screen_point(Vector2(-C.LIMIT,C.LIMIT)),
			"visible wall matches reducer clamp exactly")
		_boss_test(d,arena,dims)
	if failures == 0:
		print("DUEL QUARRY PASS checks=%d" % checks)
	quit(1 if failures else 0)

func _boss_test(d: Control, arena: Control, dims: Vector2i) -> void:
	check(d.start("counter","quarry_boss"),"load real Quarry boss")
	for base in ["guardian","trapper","sentinel","elite","heart_phase1","heart_phase2"]:
		for key in [base,base+"_attack"]:
			var tex: Texture2D = arena.pixel_texture(key)
			var dim := 72 if base.begins_with("heart") else 48
			check(tex!=null and tex.get_size()==Vector2(dim,dim),"pack contains native pose "+key)
			if tex==null:
				return
			var im := tex.get_image()
			var all_binary := true
			for y in im.get_height():
				for x in im.get_width():
					var alpha := im.get_pixel(x,y).a
					if alpha!=0.0 and alpha!=1.0:
						all_binary=false
			check(all_binary,"pose has binary alpha "+key)
	var seen := {}
	var attacks := {}
	var lunge_x := {}
	while d.snapshot.outcome=="running" and d.snapshot.tick<1500:
		var s: Dictionary = d.snapshot
		var z := C.hazard(s)
		var input := {"tick":s.tick+1,"actor_id":C.PLAYER,"move_x":0,"move_y":0,
			"aim_x":signi(s.enemy_x-s.x),"aim_y":signi(s.enemy_y-s.y),"action_bits":0}
		if input.aim_x==0 and input.aim_y==0:
			input.aim_x = 1
		if s.phase=="warning" and input.tick==z.from_tick:
			input.action_bits=C.GUARD
		elif s.phase!="active" and input.tick<s.riposte_until:
			input.action_bits=C.LIGHT
		var r := C.step(s,input)
		check(r.ok,"real fixture reducer advances")
		if not r.ok:
			break
		d.snapshot=r.state
		d._sync_view()
		s=d.snapshot
		z=C.hazard(s)
		var shape: String = z.get("behavior",z.get("shape","none"))
		var branch := "%s-%s-%s"%[s.boss_phase,s.phase,shape]
		var first := not seen.has(branch)
		seen[branch]=true
		if shape=="lunge" and s.phase=="active":
			lunge_x[Vector2i(s.enemy_x,s.enemy_y)]=true
		if not first and shape!="lunge":
			continue
		var ops: Array=arena.art_commands()
		var expected := "heart_phase%d%s"%[s.boss_phase+1,"_attack" if s.phase=="active" and s.enemy_hp>0 else ""]
		var boss := {}
		for op: Dictionary in ops:
			if op.get("key")==expected:
				boss=op
		check(not boss.is_empty(),"correct phase and action texture")
		if boss.is_empty():
			continue
		var p: Vector2 = arena.screen_point(Vector2(s.enemy_x,s.enemy_y))
		check(boss.pivot==p and boss.rect.position.distance_to(p-Vector2(36,68)*2.0)<0.001,
			"pixel boss's invariant foot follows the authoritative world point")
		if z.is_empty():
			check(arena.threat_view().is_empty(),"phase transition never draws fake area")
			continue
		var v: Dictionary=arena.threat_view()
		check(v.zone==z,"heart uses actual C.hazard")
		var poly: PackedVector2Array=v.outline.duplicate()
		poly.remove_at(poly.size()-1)
		var edges := F.commands(poly,F.Phase.ACTIVE if s.phase=="active" else F.Phase.WINDUP)
		check(ops.find(edges[0])>=0 and ops.find(edges[0])<ops.find(boss) and ops.find(edges[2])>ops.find(boss),
			"the boss sprite cannot hide the announced boundary")
		for q: Vector2 in poly:
			var at: Vector2=arena.pointer_world_at(q,Vector2(s.x,s.y))-Vector2(z.x,z.y)
			var error := absf(at.length()-z.get("radius",0)) if z.shape=="disk" else maxf(absf(absf(at.x)-z.half_x),absf(absf(at.y)-z.half_y))
			check(error<0.005,"telegraph maps back to exact reducer geometry")
		if shape=="lunge":
			for op in arena._lunge_marker(z):
				check(ops.find(op)>ops.find(boss),"same directional arrow rendered above the new boss")
		attacks[shape] = true
		if first and s.phase=="active" and (shape=="strip" or shape=="lunge"):
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--proof-dir="):
					write_proof(d,dims,ops,arg.trim_prefix("--proof-dir="),"boss-phase%d-%s"%[s.boss_phase+1,shape])
	check(d.snapshot.outcome=="victory" and attacks.has("disk") and attacks.has("strip") and attacks.has("lunge")
		and lunge_x.size()>1,"real boss exercises both phases, three footprints and movement")

func _vec(v: Vector2) -> Array:
	return [v.x,v.y]

func _rect(r: Rect2) -> Array:
	return [r.position.x,r.position.y,r.size.x,r.size.y]

func write_proof(d: Control, dims: Vector2i, ops: Array, path: String, phase: String) -> void:
	var rows: Array = []
	var hud: Array = []
	for op: Dictionary in ops:
		var col: Color = op.color
		var color := [col.r,col.g,col.b,col.a]
		if op.type=="sprite":
			rows.append({"type":"sprite", "path":d.arena.pixel_texture(op.key).resource_path.trim_prefix("res://"),
				"rect":_rect(op.rect), "color":color})
		else:
			var points: Array = []
			for p: Vector2 in op.points:
				points.append(_vec(p))
			rows.append({"type":op.type, "points":points, "width":op.get("width",1), "color":color})
	for item in [d.title_label,d.state_label,d.instruction,d.counter_button,d.trapper_button,d.repeat_button]:
		hud.append({"text":item.text,"rect":_rect(item.get_global_rect()),"button":item is Button,
			"disabled":item is Button and item.disabled})
	var hp := []
	for bar in [d.player_hp,d.enemy_hp]:
		hp.append({"rect":_rect(bar.get_global_rect()),"fraction":bar.value/bar.max_value})
	var data := {"size":[dims.x,dims.y], "arena":_rect(d.arena.get_global_rect()),"ops":rows,"hud":hud,"bars":hp}
	var file := FileAccess.open(path.path_join("pixel-duel-%dx%d-%s.json"%[dims.x,dims.y,phase]),FileAccess.WRITE)
	check(file!=null,"write visual proof")
	if file:
		file.store_string(JSON.stringify(data))
