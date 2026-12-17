extends SceneTree
# Standalone source harness: godot --headless --path game --script ../tests/art_quarry.gd
const S := preload("res://art/quarry/study.gd")
const F := preload("res://art/quarry/footprint.gd")
const T := preload("res://art/quarry/telegraph.gd")
var failures := PackedStringArray()
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FAIL "+label)

func point_list(points: PackedVector2Array) -> String:
	var encoded := PackedStringArray()
	for p in points:
		encoded.append("%.3f,%.3f"%[p.x,p.y])
	return " ".join(encoded)

func proof(ops: Array, size_px: Vector2i, path: String) -> void:
	var out := ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">'%[size_px.x,size_px.y,size_px.x,size_px.y]]
	for op: Dictionary in ops:
		if op.type == "sprite":
			var body := FileAccess.get_file_as_string(S.ROOT+op.key+".svg")
			var r: Rect2 = op.rect
			out.append('<g transform="translate(%s %s) scale(%s %s)">'%[r.position.x,r.position.y, r.size.x / (960 if op.key=="hollow" else 120 if op.key.begins_with("slab") else (96 if op.key=="cairn" else 100)),r.size.y / (640 if op.key=="hollow" else 72 if op.key.begins_with("slab") else (92 if op.key=="cairn" else 112))])
			out.append(body.substr(body.find(">")+1).trim_suffix("\n").trim_suffix("</svg>"))
			out.append("</g>")
		elif op.type == "line":
			out.append('<polyline points="%s" fill="none" stroke="#%s" stroke-opacity="%s" stroke-width="%s"/>'%[point_list(op.points),op.color.to_html(false),op.color.a,op.width])
		else:
			out.append('<polygon points="%s" fill="#%s" fill-opacity="%s"/>'%[point_list(op.points),op.color.to_html(false),op.color.a])
	out.append("</svg>")
	var file := FileAccess.open(path,FileAccess.WRITE)
	check(file != null,"open proof output")
	if file:
		file.store_string("\n".join(out))

func _initialize() -> void:
	var shapes := [F.disk(42),F.sweep(58,1.3,1.1),F.lane(75,24,0.5)]
	for poly: PackedVector2Array in shapes:
		for phase in [F.Phase.ACTIVE,F.Phase.WINDUP,F.Phase.MEASURE]:
			var ops := F.commands(poly,phase)
			var outline: PackedVector2Array = ops[0 if phase == F.Phase.MEASURE else 1].points
			check(outline.size()==poly.size()+1 and outline[0]==outline[-1],"closed true boundary")
			for i in poly.size():
				check(outline[i].is_equal_approx(poly[i]),"unchanged supplied contact point")
		check(F.commands(poly,F.Phase.ACTIVE) != F.commands(poly,F.Phase.WINDUP),"phase geometry differs")
		check(F.commands(poly,F.Phase.MEASURE)[0].type=="line","neutral does not fill danger")
	for point: Vector2 in shapes[0]:
		var world := Vector2(point.y+point.x/2,point.y-point.x/2)
		check(is_equal_approx(world.length(),42),"disk radius in game units")
	check(F.sweep(5,0,PI*1.5).is_empty() and F.disk(-10).is_empty() and F.lane(0,40,0).is_empty(),"invalid footprints fail closed")
	var node := T.new()
	node.set_footprint(shapes[1],F.Phase.ACTIVE)
	check(node.operations==F.commands(shapes[1],F.Phase.ACTIVE),"CanvasItem consumer receives exact operations")
	node.free()
	var masks := []
	for key: String in S.NAMES:
		var path := S.ROOT+key+".svg"
		var picture: Image
		if FileAccess.file_exists(path):
			picture = Image.new()
			check(picture.load_svg_from_string(FileAccess.get_file_as_string(path))==OK,"source SVG decodes "+key)
		else:
			# Godot packages the imported texture and remap, not the raw SVG.
			var texture := ResourceLoader.load(path, "Texture2D") as Texture2D
			if texture != null:
				picture = texture.get_image()
			check(picture != null and not picture.is_empty(),"packed texture decodes "+key)
		if picture == null or picture.is_empty():
			continue
		var is_actor := key in ["ward","trapper","ram","moth"]
		if is_actor:
			check(picture.get_size()==Vector2i(100,112),"shared pivot canvas "+key)
			if picture.get_size()!=Vector2i(100,112):
				continue
			var mask := PackedByteArray()
			for y in range(0,95,2):
				for x in range(0,100,2):
					mask.append(1 if picture.get_pixel(x,y).a>0.6 else 0)
			masks.append(mask)
	check(masks.size()==4,"all four actor masks checked")
	for i in masks.size():
		for j in range(i):
			var common := 0.0
			var combined := 0.0
			for p in masks[i].size():
				common += mini(masks[i][p],masks[j][p])
				combined += maxi(masks[i][p],masks[j][p])
			check(combined > 0.0 and common/combined < 0.78,"different grayscale silhouette pair %d/%d"%[i,j])
	var edge_l := F.EDGE.srgb_to_linear().get_luminance()
	var slab_l := Color("#52605e").srgb_to_linear().get_luminance()
	check((edge_l+.05)/(slab_l+.05)>3,"silhouette edge contrast vs brightest slab vein")
	for size_px in [Vector2i(960,640),Vector2i(800,600)]:
		var bounds := Rect2(Vector2.ZERO,Vector2(size_px))
		var ops := S.scene(size_px)
		var actors := 0
		var tiles := 0
		for op: Dictionary in ops:
			if op.type=="sprite":
				check(bounds.encloses(op.rect),"asset inside viewport "+op.key)
				if op.key in ["ward","trapper","ram","moth"]:
					actors+=1
				if op.key.begins_with("slab"):
					tiles+=1
		check(actors==4 and tiles==25,"population not clipped %s"%size_px)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--proof-dir=") and FileAccess.file_exists(S.ROOT+"ward.svg"):
				proof(ops,size_px,arg.trim_prefix("--proof-dir=").path_join("quarry_%dx%d.svg"%[size_px.x,size_px.y]))
	print("quarry checks=%d failures=%d" % [checks,failures.size()])
	quit(1 if not failures.is_empty() else 0)
