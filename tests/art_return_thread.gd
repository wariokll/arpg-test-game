extends SceneTree
const Cue := preload("res://art/pixel_quarry/thread_cues/presentation.gd")
const Danger := preload("res://art/quarry/footprint.gd")
const STATES := ["planted","ready","recalled","expired"]

var failures := 0
var checks := 0

func check(ok: bool, msg: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",msg)

func _initialize() -> void:
	var epochs := {}
	for key: String in Cue.GLYPHS:
		var im: Image = Cue.GLYPHS[key].get_image()
		var binary := true
		var cool := true
		var points := {}
		for y in im.get_height():
			for x in im.get_width():
				var pixel := im.get_pixel(x,y)
				binary = binary and pixel.a in [0.0,1.0]
				if pixel.a > 0.5:
					points[Vector2i(x,y)] = true
					cool = cool and pixel.g>=pixel.r
		check(binary and cool and not points.is_empty(),"crisp cool pixels "+key)
		check(im.get_size()==(Vector2i(8,8) if key=="stitch" else Vector2i(22,16)),"native dimensions "+key)
		epochs[key] = points
	var overlap := 0.0
	for p in epochs.planted:
		if epochs.ready.has(p):
			overlap+=1
	var intersection: float = overlap/(epochs.planted.size()+epochs.ready.size()-overlap)
	check(intersection < 0.78,"readiness changes silhouette without color, IoU %.3f"%intersection)
	var bench := Color("#415357").srgb_to_linear().get_luminance()
	var cue := Color("#87bbb9").srgb_to_linear().get_luminance()
	var danger := Danger.EDGE.srgb_to_linear().get_luminance()
	check((cue+0.05)/(bench+0.05)>3.0 and danger>cue,"cue readable against stone and subordinate to warning rim")
	var marker := Vector2(144,102)
	var origin := Vector2(12,129)
	for stage: String in STATES:
		for reduced in [false,true]:
			var ops := Cue.commands(stage,marker,origin,reduced,0.31)
			check(ops[-1].pivot==marker and ops[-1].rect.position+Cue.PIVOT*Cue.ZOOM==marker,"shared exact pivot")
			check(ops.size()==1 if reduced or stage!="recalled" else ops.size()>1,"reduced state drops only nonessential effects")
			if stage=="recalled" and not reduced:
				check(ops.size()<=Cue.TRAIL_CAP+1,"trail is bounded")
				var prior := Vector2.ZERO
				for op: Dictionary in ops:
					check(op.pivot.distance_to(marker) <= Cue.TRAIL_SPAN+0.01,"trail near actual endpoint")
					if op.key=="stitch":
						check(absf((op.pivot-marker).cross(origin-marker))<0.2,"stitches on the real screen segment")
						check(op.pivot!=prior,"stitches do not stack")
						prior=op.pivot
	check(Cue.commands("planted",marker,origin,false)==Cue.commands("planted",marker,origin,true),"same persistent placed mark in reduced FX")
	check(Cue.commands("ready",marker,origin,false)==Cue.commands("ready",marker,origin,true),"same readiness shape in reduced FX")
	check(Cue.commands("recalled",marker,marker,false).size()==1,"no invented travel without displacement")
	check(Cue.commands("recalled",marker,origin,false,1.0).is_empty(),"finished arrival leaves no rest marker")
	check(Cue.commands("expired",marker,origin,true,1.0).is_empty(),"expired event disappears")
	check(Cue.commands("expired",marker,origin,true,0.13)==Cue.commands("expired",marker,origin,true,0.91),
		"reduced expiry maintains a static pose throughout the supplied visual token")
	var sample := [Danger.line_cmd(PackedVector2Array([marker-Vector2(13,5),marker+Vector2(13,-5)]),
		Danger.EDGE,2.0)]
	var clipped := Cue.commands("planted",marker,origin,false,0.0,sample)
	check(clipped[0].has("omit") and clipped[0].pivot==marker and clipped[0].rect==Cue.commands("planted",marker,origin,false)[0].rect,
		"stroke protection trims source pixels without moving the authoritatively placed marker")
	check(Cue.commands("unavailable",marker,origin,true).is_empty(),"rejected use has no success visual")
	check(Cue.commands("ready",Vector2(INF,0),origin,false).is_empty(),"invalid visual coordinates fail closed")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-dir="):
			_proof(arg.trim_prefix("--proof-dir="),marker,origin)
	if failures==0:
		print("RETURN THREAD ART PASS checks=%d readiness_iou=%.3f bench_contrast=%.2f"%[checks,intersection,(cue+0.05)/(bench+0.05)])
	quit(0 if failures==0 else 1)

func _vec(p: Vector2) -> Array:
	return [p.x,p.y]

func _channels(c: Color) -> Array:
	return [c.r,c.g,c.b,c.a]

func _zone_rows(zone: Array) -> Array:
	var rows: Array = []
	for op: Dictionary in zone:
		var pts: Array = []
		for pt in op.points:
			pts.append(_vec(pt))
		rows.append({"type":op.type,"points":pts,"color":_channels(op.color),"width":op.get("width",1.0)})
	return rows

func _cue_rows(ops: Array) -> Array:
	var rows: Array = []
	for op: Dictionary in ops:
		var skipped: Array = []
		for p: Vector2 in op.get("omit",PackedVector2Array()):
			skipped.append(_vec(p))
		rows.append({"type":"sprite","key":op.key,"color":_channels(op.color),"omit":skipped,
			"rect":[op.rect.position.x,op.rect.position.y,op.rect.size.x,op.rect.size.y]})
	return rows

func _projected_zone(authored: PackedVector2Array, origin: Vector2, phase: int) -> Array:
	var poly := PackedVector2Array()
	for pt in authored:
		poly.append(pt+origin)
	return Danger.commands(poly,phase)

func _proof(folder: String, marker: Vector2, origin: Vector2) -> void:
	var cards: Array = []
	for reduced in [false,true]:
		for i in STATES.size():
			var stage: String = STATES[i]
			var authored := Danger.disk(43) if i%2==0 else Danger.lane(94,30,0.1)
			var at := marker + ([Vector2(-21,9),Vector2(-59,5),Vector2(-58,19),Vector2(-59,5)][i] as Vector2)
			var zone := _projected_zone(authored,at,Danger.Phase.WINDUP if i<2 else Danger.Phase.ACTIVE)
			var rows := _cue_rows(Cue.commands(stage,marker,Vector2(34,76) if stage=="recalled" else origin,reduced,0.23,zone))
			# Draw danger after cues. _trim_under_strokes also protects translucent hatching.
			rows.append_array(_zone_rows(zone))
			cards.append({"stage":stage,"reduced":reduced,"ops":rows})
	var cases: Array = []
	for phase in [Danger.Phase.WINDUP,Danger.Phase.ACTIVE]:
		for shape in ["disk","strip"]:
			for stage in ["planted","expired"]:
				for reduced in [false,true]:
					var geom := Danger.disk(47) if shape=="disk" else Danger.lane(138,60,0.02)
					var at := marker+Vector2(-8,-9) if shape=="disk" else marker+Vector2(-64,-45)
					var zone := _projected_zone(geom,at,phase)
					var cues := Cue.commands(stage,marker,origin,reduced,0.33,zone)
					var raw := Cue.commands(stage,marker,origin,reduced,0.33)
					var name := "%s/%s/%s/%s"%[shape,phase,stage,"reduced" if reduced else "normal"]
					cases.append({"name":name,"role":"fill","cue":_cue_rows(cues),"raw":_cue_rows(raw),"danger":_zone_rows(zone)})
			# Aim the source directly across the opaque outline (and fractional camera coordinates).
			var sample_zone := _projected_zone(Danger.disk(41) if shape=="disk" else Danger.lane(87,34,0.0),
				Vector2(115,90) if shape=="disk" else Vector2(55,75),phase)
			var points: PackedVector2Array = sample_zone[1].points
			var crossing := points[4] if shape=="disk" else points[0].lerp(points[1],0.48)
			var edge_at := crossing+Vector2(0.35,9.75)
			for stage: String in STATES:
				for reduced in [false,true]:
					var cues := Cue.commands(stage,edge_at,origin,reduced,0.33,sample_zone)
					var raw := Cue.commands(stage,edge_at,origin,reduced,0.33)
					cases.append({"name":"edge/%s/%s/%s/%s"%[shape,phase,stage,"reduced" if reduced else "normal"],
						"role":"edge","cue":_cue_rows(cues),"raw":_cue_rows(raw),"danger":_zone_rows(sample_zone)})
	var out := FileAccess.open(folder.path_join("return-thread-cues.json"),FileAccess.WRITE)
	check(out!=null,"write comparison geometry")
	if out:
		out.store_string(JSON.stringify({"cards":cards,"cases":cases}))
