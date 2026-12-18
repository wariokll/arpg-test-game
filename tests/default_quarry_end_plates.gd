extends "./quarry_ui_capture.gd"
const Main:=preload("res://main.tscn")
const F:=preload("res://ui/quarry/folio.gd")

func _capture()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=4 or argv[2] not in ["boss_victory","dead","evacuated"] or argv[3] not in ["old","new"]:
		quit(2); return
	folder=argv[0]
	var host:=Main.instantiate()
	host.data_dir_override=argv[1]
	root.add_child(host)
	await settle()
	var s:Dictionary=host.session.view()
	if not s.get("ok",false) or s.phase!="finished" or s.outcome!=argv[2] or not is_instance_valid(host.desk):
		printerr("invalid closed ordinary scenario ",s.get("phase","missing"),"/",s.get("outcome","missing"))
		quit(3); return
	var original:=var_to_bytes(s).hex_encode().sha256_text()
	var basename:String={"dead":"lantern_fallen","boss_victory":"breach_sealed"}.get(s.outcome,"gate") if argv[3]=="new" else "gate"
	var prefix:=str(s.outcome)+"-"+str(s.owned.size())
	root.content_scale_size=Vector2i.ZERO
	for width:Vector2i in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=width
		for reduced:bool in [false,true]:
			if host.visual_effects.reduced!=reduced: host.visual_effects.toggle()
			host.desk.refresh("camp")
			await settle()
			var illustration:=host.desk.find_child("QuarryIllustration",true,false) as TextureRect
			var focus:=root.gui_get_focus_owner()
			if illustration==null or not illustration.texture.resource_path.ends_with("/"+basename+".png") \
					or illustration.texture.get_size()!=Vector2(96,104) or illustration.texture_filter!=CanvasItem.TEXTURE_FILTER_NEAREST \
					or geometry_mismatch(illustration) or focus!=host.desk._buttons.get("camp") \
					or var_to_bytes(host.session.view()).hex_encode().sha256_text()!=original:
				printerr("closed route presentation mismatch ",basename," ",width)
				quit(4); return
			snap(prefix+("-reduced" if reduced else "-full"),host)
	# Valid terminal token is not used by other stages or a confirmation.
	if argv[3]=="new":
		for phase:String in ["hub","gear","offer","battle","choose","offline","finished"]:
			var factory:Variant=F
			var banner:=factory.call("banner",phase,phase=="finished","","","boss_victory") as Control
			if banner.find_child("QuarryIllustration",true,false).texture.resource_path.ends_with("/breach_sealed.png"):
				banner.free()
				printerr("terminal illustration escaped the confirmed terminal view")
				quit(5); return
			banner.free()
	print("END PLATE PASS ",prefix," ",original," ",basename)
	quit()

func geometry_mismatch(node:TextureRect)->bool:
	return node.get_global_rect()!=Rect2(20,106,144,156) or node.mouse_filter!=Control.MOUSE_FILTER_IGNORE \
		or node.focus_mode!=Control.FOCUS_NONE
