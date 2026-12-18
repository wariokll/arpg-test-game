extends "./study_ingress_mechanics_edges.gd"
## Captures exact opted-in Host contact, not a mock snapshot or framebuffer.
var capture_path:=""
static func xy(v:Vector2)->Array:return [v.x,v.y]
static func box(r:Rect2)->Array:return [r.position.x,r.position.y,r.size.x,r.size.y]
static func rgba(c:Color)->Array:return [c.r,c.g,c.b,c.a]
func snap(room:String,duel:Control,reduced:bool)->bool:
	var arena:Control=duel.arena
	var commands:Array=arena.art_commands()
	var danger:Dictionary=arena.threat_view()
	var expected:Array=[]
	if not danger.is_empty():
		var points:PackedVector2Array=danger.outline.duplicate()
		points.remove_at(points.size()-1)
		var active:bool=danger.mode=="active"
		var s:=Footprint.commands(points,Footprint.Phase.ACTIVE if active else Footprint.Phase.WINDUP)
		expected=s.slice(1,3) if active else s.slice(1)
	var ops:Array=[]
	var rims:Array=[]
	var bounds:Array=[]
	var materials:Array=[]
	var cover:Array=[]
	var actors:Array=[]
	for op:Dictionary in commands:
		var row:Dictionary={"type":op.type,"color":rgba(op.color)}
		if op.type=="sprite":
			row.rect=box(op.rect)
			row.path=arena.pixel_texture(op.key).resource_path.trim_prefix("res://")
			row.key=op.key
			if op.key!="cavern" and (String(op.key).begins_with("guardian") or String(op.key).begins_with("sentinel")):actors.append(row.duplicate(true))
		else:
			row.points=[]
			for pt:Vector2 in op.points:row.points.append(xy(pt))
			row.width=op.get("width",1.0)
		if expected.has(op):rims.append(row.duplicate(true))
		if op.get("private_boundary") in ["pillar","banks"]:
			bounds.append(row.points.duplicate(true))
		if op.has("private_material"):
			row["private_material"]=op.private_material
			materials.append(ops.size())
		if op.has("private_cover"):
			row["private_cover"]=op.private_cover
			cover.append(ops.size())
		ops.append(row)
	if rims.size()!=expected.size() or bounds.size()!=(1 if room=="gallery" else 2):return false
	var logical:=root.get_visible_rect()
	if not logical.encloses(arena.get_global_rect()):return false
	var headings:Array=[]
	for label:Label in [duel.title_label,duel.instruction]:
		if not logical.encloses(label.get_global_rect()) or label.text.is_empty() or label.get_combined_minimum_size().x>label.size.x:return false
		headings.append({"rect":box(label.get_global_rect()),"text":label.text,"disabled":false,"font_px":label.get_theme_font_size("font_size"),"color":rgba(label.get_theme_color("font_color"))})
	var tick:int=duel.snapshot.tick
	var out:=FileAccess.open(capture_path.path_join("%s-t%d%s.json"%[room,tick,"-reduced" if reduced else ""]),FileAccess.WRITE)
	if not out:return false
	var file={"size":[int(logical.size.x),int(logical.size.y)],"arena":box(arena.get_global_rect()),"ops":ops,"rims":rims,"actors":actors,"boundaries":bounds,"materials":materials,"cover":cover,"scene_state":duel.snapshot,"last_events":duel.last_events,"confirmed_tape_sha":A.digest(host.session._battle.frames),"bars":[],"hud":headings}
	out.store_string(JSON.stringify(file))
	return true
# Detached visual ghost only, populated from two real accepted snapshots.
# Receiving a real event without its accepted frame must not paint feedback.
func no_request_mark(duel:Control,before:Dictionary)->bool:
	var ghost:Control=duel.arena.get_script().new()
	ghost.room="gallery"
	ghost.size=duel.arena.size
	ghost.observe_snapshot(before,[],{})
	ghost.observe_snapshot(duel.snapshot.duplicate(true),duel.last_events.duplicate(true),{})
	var clean:bool=not ghost.art_commands().any(func(op:Dictionary)->bool:return op.has("private_cover"))
	ghost.free()
	return clean

func _main()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=2 or not DirAccess.dir_exists_absolute(argv[0]) or argv[1] not in ["800","1024"]:quit(2);return
	capture_path=argv[0]
	path=capture_path
	root.content_scale_size=Vector2i.ZERO
	root.gui_disable_input=false
	root.size=Vector2i(800,600) if argv[1]=="800" else Vector2i(1024,720)
	for room:String in ["gallery","floodgate"]:
		if not await _start(room):quit(1);return
		var duel:Control=host.active_duel
		for tick:int in range(1,63):
			var before:Dictionary=duel.snapshot.duplicate(true) if tick==52 else {}
			if tick==52:button(JOY_BUTTON_X)
			if not step():quit(1);return
			if tick==52 and room=="gallery" and not no_request_mark(duel,before):
				printerr("unaccepted cover preview leaked");quit(1);return
			if tick not in [8,34,51,52,55,61,62]: continue
			for reduced:bool in [false,true]:
				duel.arena.set_reduced_effects(reduced)
				if not snap(room,duel,reduced):
					printerr("material capture failed ",room," ",tick," ",reduced);quit(1);return
			duel.arena.set_reduced_effects(false)
		host.free()
	print("INGRESS COVER 28 accepted draws / ",argv[1])
	quit()
