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
						check(A.ASSETS[op.key].get_width()>0, "imported sprite in execution target")
						sprites[op.key] = op
				var actor_key := "ward" if hero=="counter" else "trapper"
				var actor: Dictionary = sprites[actor_key]
				var player: Vector2 = arena.screen_point(Vector2(s.x,s.y))
				var ram: Dictionary = sprites.ram
				check(actor.pivot == player and actor.rect.position.is_equal_approx(player-Vector2(50,99)*actor.rect.size.x/100.0),
					"player art has exact foot registration")
				check(ram.pivot == arena.screen_point(Vector2(s.enemy_x,s.enemy_y)),"enemy art has exact foot registration")
				check(sprites.has("hollow"),"art backdrop actually drawn")
				check(sprites.has("slab_0") and sprites.has("slab_1") and sprites.has("slab_2"),"three tiles actually drawn")
				var v: Dictionary = arena.threat_view()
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
						check(ops.find(stripe)>=0 and ops.find(stripe)<ops.find(actor) and ops.find(stripe)<ops.find(ram),
							"hazard hatch stays on ground, not on characters")
				var fill_index := ops.find(expected[0])
				check(fill_index>=0 and fill_index<ops.find(actor) and fill_index<ops.find(ram), "danger fill is below both actors")
				for p: Vector2 in boundary:
					var wp: Vector2 = arena.pointer_world_at(p,Vector2(s.x,s.y))
					check(absf(wp.distance_to(Vector2(v.zone.x,v.zone.y))-v.zone.radius)<0.003,
						"visible footprint inverse-maps to original exact rim")
				arena.art_enabled = false
				check(arena.art_commands().slice(-surface_count)==expected.slice(1,1+surface_count),
					"debug art fallback never changes footprint geometry")
				arena.art_enabled = true
				if hero=="counter" and s.phase=="warning" or hero=="trapper" and s.phase=="active":
					for arg in OS.get_cmdline_user_args():
						if arg.begins_with("--proof-dir="):
							write_proof(d,dims,ops,arg.trim_prefix("--proof-dir="),s.phase)
			check(saw.has("warning") and saw.has("active") and saw.has("recover"),"real timed phase changes in duel")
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
	if failures == 0:
		print("DUEL QUARRY PASS checks=%d" % checks)
	quit(1 if failures else 0)

func _pos(p: Vector2) -> String:
	return "%.3f,%.3f" % [p.x,p.y]

func _rect(r: Rect2) -> String:
	return 'x="%s" y="%s" width="%s" height="%s"' % [r.position.x,r.position.y,r.size.x,r.size.y]

func _rule(out: PackedStringArray, r: Rect2, color: String) -> void:
	out.append('<rect %s fill="%s"/>'%[_rect(r),color])

func _text(out: PackedStringArray, p: Vector2, s: String, px: int, color: String="#f0eee3") -> void:
	out.append('<text x="%s" y="%s" fill="%s" font-family="DejaVu Sans" font-size="%d">%s</text>'%[p.x,p.y,color,px,s.xml_escape()])

func write_proof(d: Control, dims: Vector2i, ops: Array, path: String, phase: String) -> void:
	var out := PackedStringArray(['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">'%[dims.x,dims.y,dims.x,dims.y]])
	var frame: Rect2 = d.arena.get_global_rect()
	_rule(out,Rect2(Vector2.ZERO,Vector2(dims)),"#132024")
	out.append('<defs><clipPath id="field"><rect %s/></clipPath></defs><g clip-path="url(#field)"><g transform="translate(%d %d)">'%[_rect(frame),frame.position.x,frame.position.y])
	for op: Dictionary in ops:
		if op.type=="sprite":
			var path_svg: String = A.ART_ROOT+op.key+".svg"
			var body := FileAccess.get_file_as_string(path_svg)
			var tex: Texture2D = A.ASSETS[op.key]
			var rect: Rect2 = op.rect
			var col: Color = op.color
			var tint := ""
			if col.r < 1.0 or col.g < 1.0 or col.b < 1.0:
				var id := "tint_%d" % out.size()
				out.append('<defs><filter id="%s" color-interpolation-filters="sRGB"><feColorMatrix type="matrix" values="%s 0 0 0 0  0 %s 0 0 0  0 0 %s 0 0  0 0 0 1 0"/></filter></defs>'%[id,col.r,col.g,col.b])
				tint = ' filter="url(#%s)"'%id
			out.append('<g%s opacity="%s" transform="translate(%s %s) scale(%s %s)">'%[tint,col.a,rect.position.x,rect.position.y,rect.size.x/tex.get_width(),rect.size.y/tex.get_height()])
			out.append(body.substr(body.find(">")+1).strip_edges().trim_suffix("</svg>"))
			out.append("</g>")
		else:
			var points := PackedStringArray()
			for p: Vector2 in op.points:
				points.append(_pos(p))
			var col: Color = op.color
			if op.type=="line":
				out.append('<polyline points="%s" fill="none" stroke="#%s" stroke-opacity="%s" stroke-width="%s"/>'%[" ".join(points),col.to_html(false),col.a,op.width])
			else:
				out.append('<polygon points="%s" fill="#%s" fill-opacity="%s"/>'%[" ".join(points),col.to_html(false),col.a])
	out.append("</g></g>")
	# HUD controls are a layout reconstruction from scene nodes, not Godot-drawn pixels.
	for item in [d.counter_button,d.trapper_button,d.repeat_button]:
		var r: Rect2 = item.get_global_rect()
		_rule(out,r,"#293940" if item.disabled else "#34434a")
		_text(out,r.position+Vector2(8,25),item.text,15,"#a7b4b6" if item.disabled else "#f0eee3")
	_text(out,d.title_label.get_global_rect().position+Vector2(0,26),d.title_label.text,20)
	_text(out,d.state_label.get_global_rect().position+Vector2(0,18),d.state_label.text,18)
	for bar in [d.player_hp,d.enemy_hp]:
		var r: Rect2 = bar.get_global_rect()
		_rule(out,r,"#293940")
		var value: float = bar.value/bar.max_value
		_rule(out,Rect2(r.position,Vector2(r.size.x*value,r.size.y)),"#75ddc7" if bar==d.player_hp else "#ff9c8b")
		_text(out,r.position+Vector2(-25 if bar==d.player_hp else -67,12),"Вы" if bar==d.player_hp else "Часовой",14)
	var pos: Vector2 = d.instruction.get_global_rect().position
	for line: String in d.instruction.text.split("\n"):
		pos += Vector2(0,17)
		_text(out,pos,line,13)
	out.append("</svg>")
	var file := FileAccess.open(path.path_join("duel-quarry-%dx%d-%s.svg"%[dims.x,dims.y,phase]),FileAccess.WRITE)
	check(file!=null,"write visual proof")
	if file:
		file.store_string("\n".join(out))
