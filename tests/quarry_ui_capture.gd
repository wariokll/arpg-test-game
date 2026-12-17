extends SceneTree
## Collect Control geometry and colors, original UI art and actual Arena commands.
## Output is for external *reconstruction*: this is NOT a native screenshot.
const Desk:=preload("res://ui/hub/hub.tscn")
const Duel:=preload("res://ui/duel/duel.tscn")
const Host:=preload("res://ui/expedition_host/host.gd")
const S:=preload("res://ui/quarry/skin.gd")
var folder: String
var marks:={}
func _initialize():call_deferred("_capture")
func geom(r: Rect2)->Array:return [r.position.x,r.position.y,r.size.x,r.size.y]
func tint(c: Color)->String:return "#"+c.to_html(true)
func style(op: Dictionary,v: StyleBox):
	if v is StyleBoxFlat:
		op.fill=tint(v.bg_color) if v.draw_center else "#00000000"
		op.edge=tint(v.border_color)
		op.border=[v.border_width_left,v.border_width_top,v.border_width_right,v.border_width_bottom]
func pic(tex: Texture2D)->String:
	if tex.resource_path.begins_with("res://"):return tex.resource_path
	for id in S.MARKS:
		if tex==S.icon(id):
			if not marks.has(id): tex.get_image().save_png(folder.path_join("icon_"+id+".png"));marks[id]=true
			return "icon_"+id+".png"
	return ""
func walk(n: Node,rows: Array):
	if n is CanvasItem and not n.is_visible_in_tree():return
	if n is Control:
		var op:={"box":geom(n.get_global_rect())}
		if n.has_method("art_commands") and n.has_method("pixel_texture"):op.kind="arena"
		if n is ColorRect:
			op.kind="fill";op.fill=tint(n.color)
		elif n is PanelContainer:
			op.kind="panel";style(op,n.get_theme_stylebox("panel"))
		elif n is ProgressBar:
			op.kind="bar";style(op,n.get_theme_stylebox("background"))
			var f:={};style(f,n.get_theme_stylebox("fill"));op.ink=f.fill;op.ratio=n.get_as_ratio()
		elif n is TextureRect and n.texture!=null:
			op.kind="picture";op.path=pic(n.texture)
		elif n is Label:
			op.kind="label";op.text=n.text;op.ink=tint(n.get_theme_color("font_color"));op.px=n.get_theme_font_size("font_size")
			op.align=n.horizontal_alignment;op.wrap=n.autowrap_mode!=TextServer.AUTOWRAP_OFF
		elif n is Button:
			op.kind="button";op.text=n.text;op.ink=tint(n.get_theme_color("font_disabled_color" if n.disabled else "font_color"));op.px=n.get_theme_font_size("font_size")
			op.align=n.alignment;op.wrap=n.autowrap_mode!=TextServer.AUTOWRAP_OFF;op.icon=pic(n.icon) if n.icon!=null else ""
			style(op,n.get_theme_stylebox("disabled" if n.disabled else "normal"))
			if n.has_focus():
				style(op,n.get_theme_stylebox("normal"));var ring:={};style(ring,n.get_theme_stylebox("focus"));op.focus=ring.edge
		if op.has("kind"):
			for up in _ancestors(n):
				if up is ScrollContainer:
					op.clip=geom(up.get_global_rect());break
			rows.append(op)
	for child in n.get_children():walk(child,rows)
func _ancestors(n: Node) -> Array:
	var result:=[]
	var p=n.get_parent()
	while p!=null:result.append(p);p=p.get_parent()
	return result
func snap(kind: String,n: Node,arena=null):
	var rows:=[];walk(n,rows)
	var record:={"size":[root.size.x,root.size.y],"ui":rows,"arena":{}}
	if arena!=null:
		var ops:=[]
		for op in arena.art_commands():
			var v:={"type":op.type,"color":tint(op.color)}
			if op.type=="sprite":v.rect=geom(op.rect);v.path=pic(arena.pixel_texture(op.key))
			else:
				v.points=[]
				for pt in op.points:v.points.append([pt.x,pt.y])
				v.width=op.get("width",1)
			ops.append(v)
		record.arena={"rect":geom(arena.get_global_rect()),"ops":ops}
	var path:=folder.path_join("%s-%dx%d.json"%[kind,root.size.x,root.size.y])
	var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify(record))
func settle():await process_frame;await process_frame
func _capture():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2:quit(2);return
	folder=args[0]
	var host:=Host.new();host.data_dir_override=args[1];root.add_child(host)
	root.content_scale_size=Vector2i.ZERO;root.size=Vector2i(960,640)
	await settle()
	snap("camp",host)
	host.desk._buttons.launch.pressed.emit();await settle();snap("route",host)
	var choice: Dictionary=host.session.view().choices[0]
	host.desk._buttons["room_"+str(choice.id)].pressed.emit();await settle()
	host.desk._buttons.fight.pressed.emit()
	var duel=host.active_duel;duel.set_physics_process(false)
	await settle()
	while duel.snapshot.phase!="warning" and duel.snapshot.tick<110:duel.advance_seconds(duel.DT)
	snap("duel",host,duel.arena)
	host._toggle_pause();await settle();snap("pause",host,duel.arena);host._toggle_pause()
	root.size=Vector2i(800,600);await settle();snap("duel",host,duel.arena)
	while is_instance_valid(host.active_duel) and duel.snapshot.tick<1600:
		var s: Dictionary=duel.snapshot;var hazard: Dictionary=duel.C.hazard(s)
		var guard:=InputEventKey.new();guard.keycode=KEY_Q;guard.pressed=s.phase=="warning" and s.tick+1==hazard.from_tick
		duel.route_event(guard)
		var hit:=InputEventMouseButton.new();hit.button_index=MOUSE_BUTTON_LEFT;hit.pressed=s.tick+1<s.riposte_until
		hit.position=duel.arena.get_global_transform_with_canvas()*duel.arena.screen_point(Vector2(s.enemy_x,s.enemy_y));duel.route_event(hit)
		duel.advance_seconds(duel.DT)
	if host.session.view().phase!="choose":printerr("did not win");quit(2);return
	host.desk._buttons.room_beacon.pressed.emit();await settle();snap("offer",host)
	root.size=Vector2i(960,640);await settle();snap("offer",host)
	print("CAPTURED live expedition controls and arena command streams")
	quit(0)
