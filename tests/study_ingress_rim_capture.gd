extends "./study_ingress_mechanics_edges.gd"
## Captures the actual accepted Floodgate t52 command stack, not a native screen.
func _tagged_rim_check(duel:Control)->bool:
	var folder:=OS.get_environment("ARPG_RIM_CAPTURE")
	if not folder.is_absolute_path() or not DirAccess.dir_exists_absolute(folder):return false
	var arena:Control=duel.arena
	var danger:Dictionary=arena.threat_view()
	var outline:PackedVector2Array=danger.outline.duplicate()
	outline.remove_at(outline.size()-1)
	var expected:Array=Footprint.commands(outline,Footprint.Phase.ACTIVE).slice(1,3)
	if duel.snapshot.tick!=52 or duel.snapshot.x!=65 or duel.snapshot.y!=-48 or not ev(duel.last_events,"dash_slide") or not ev(duel.last_events,"evade"):return false
	for reduced:bool in [false,true]:
		arena.set_reduced_effects(reduced)
		var ops:Array=[]
		var rims:Array=[]
		var cues:Array=[]
		for op:Dictionary in arena.art_commands():
			var c:Color=op.color
			var row:Dictionary={"type":op.type,"color":[c.r,c.g,c.b,c.a]}
			if op.type=="sprite":
				var r:Rect2=op.rect
				row.rect=[r.position.x,r.position.y,r.size.x,r.size.y]
				row.path=arena.pixel_texture(op.key).resource_path.trim_prefix("res://")
			else:
				row.points=[]
				for pt:Vector2 in op.points:row.points.append([pt.x,pt.y])
				row.width=op.get("width",1.0)
			if expected.has(op):rims.append(ops.size())
			if op.get("private_motion")=="dash_slide":cues.append(ops.size())
			ops.append(row)
		if rims.size()!=2 or cues.size()!=2:return false
		var bounds:Rect2=arena.get_global_rect()
		var viewport:=root.get_visible_rect().size
		var output:=FileAccess.open(folder.path_join("dash-slide-t52"+("-reduced" if reduced else "")+".json"),FileAccess.WRITE)
		if not output:return false
		output.store_string(JSON.stringify({"size":[int(viewport.x),int(viewport.y)],"arena":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y],"ops":ops,"rims":rims,"cues":cues,"threat":danger.zone,"snapshot":duel.snapshot,"hud":[],"bars":[]}))
	arena.set_reduced_effects(false)
	if OS.get_environment("ARPG_RIM_BASELINE")=="1":return true
	return super._tagged_rim_check(duel)
