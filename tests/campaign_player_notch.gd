extends "./campaign_launcher.gd"
## Runs a real menu-admitted t1 prefix copied into a disposable XDG home.
func notch_sha(x:Variant)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(x))
	return h.finish().hex_encode()

func notch_pixels(ops:Array,duel:Control)->Dictionary:
	var sprites:Array=[]
	var marks:Array=[]
	for i in ops.size():
		var op:Dictionary=ops[i]
		if op.get("type")=="sprite" and (op.key.begins_with("trapper") or op.key.begins_with("heart_phase")):
			sprites.append({"index":i,"rect":op.rect,"image":duel.arena.pixel_texture(op.key).get_image()})
		if op.has("campaign_player_notch"):marks.append(i)
	var total:=0
	var covered:=0
	var ivory:=0
	for i:int in marks:
		var op:Dictionary=ops[i]
		var polygon:PackedVector2Array=op.points
		var start:Vector2=polygon[0]
		var end:Vector2=polygon[2]
		for y in range(int(start.y),int(end.y)):
			for x in range(int(start.x),int(end.x)):
				total+=1
				if op.color==Color("#e1f4ef"):ivory+=1
				var p:=Vector2(x+0.5,y+0.5)
				for s:Dictionary in sprites:
					var rect:Rect2=s.rect
					if not rect.has_point(p):continue
					var image:Image=s.image
					var uv:=Vector2i(((p-rect.position)/rect.size*Vector2(image.get_size())).floor())
					if Rect2i(Vector2i.ZERO,image.get_size()).has_point(uv) and image.get_pixelv(uv).a>0.0:
						covered+=1
						break
	return {"total":total,"covered":covered,"ivory":ivory,"after_both":not marks.is_empty() and sprites.size()==2 and marks[0]>sprites[1].index}

func _run()->void:
	var argv:=OS.get_cmdline_user_args()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var overlap:=argv.size()==3 and argv[2] in ["overlap","overlap-unsafe"]
	var travel:=argv.size()==3 and argv[2] in ["travel","travel-unsafe"]
	if (argv.size()!=2 and not overlap and not travel) or argv[1] not in ["baseline","candidate"] or not argv[0].is_absolute_path() or not xdg.get_file().begins_with("campaign-proof.") or not user.begins_with(xdg.trim_suffix("/")+"/"):
		quit(2);return
	var expected:=FileAccess.get_file_as_bytes(argv[0])
	if expected.size()!=888*Co.Progress.ROW:quit(2);return
	var candidate:=argv[1]=="candidate"
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	ordinary=user.path_join("expedition_v2")
	campaign_parent=user.path_join(Launch.CAMPAIGN_HOME)
	campaign=campaign_parent.path_join(Launch.CAMPAIGN_ID)
	var ordinary_pre:=tree(ordinary)
	var campaign_pre:=tree(campaign)
	mount()
	if not check(has_menu(["Обычный профиль","Продолжить экспедицию"]),"real menu"):quit(1);return
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	var admitted:Dictionary=host.session.view()
	press("fight")
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel) and duel.snapshot.tick==1 and admitted.battle_resumable and tree(campaign)==campaign_pre,"real t1 admission without write"):quit(1);return
	duel.set_physics_process(false)
	var active_path:=wal(campaign,admitted.ticket)
	var relative:=str("battle_progress/",admitted.challenge,".frames")
	for t:int in range(2,52 if travel else (57 if overlap else 139)):
		var pos:=(t-1)*Co.Progress.ROW
		var frame:=Co.Progress._decode(expected.slice(pos,pos+Co.Progress.FIELDS))
		if overlap and t>=3 and t<=16:
			var moves:=[Vector2i(-1,1),Vector2i(-1,1),Vector2i(-1,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,0),
				Vector2i(0,1),Vector2i(1,-1),Vector2i(1,-1),Vector2i(1,-1),Vector2i(1,-1),Vector2i(1,0),Vector2i(1,0),Vector2i(0,-1)]
			var m:Vector2i=moves[t-3]
			frame.merge({"move_x":m.x,"move_y":m.y,"aim_x":1,"aim_y":0,"action_bits":C.PLACE if t==9 else 0},true)
		if overlap and t>=54:
			frame.merge({"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0},true)
		if travel and t>=43 and t<=47:
			var mx:=1 if t<=44 else (-1 if t<=46 else 0)
			frame.merge({"move_x":mx,"move_y":1},true)
		if travel and t==51:
			frame.merge({"aim_x":0,"aim_y":-1,"action_bits":C.DASH},true)
			pad(JOY_BUTTON_B)
		if not check(drive_accepted_frame(frame,duel) and duel.snapshot.tick==t,"actual accepted input "+str(t)):quit(1);return
		if travel:
			if t!=51:continue
			var recovered:Dictionary=host.session.resume_battle(admitted.ticket)
			if not check(recovered.ok and recovered.frames.size()==t and recovered.frames[-1]==frame and recovered.state==duel.snapshot
					and duel.snapshot.phase=="active" and Vector2i(duel.snapshot.x,duel.snapshot.y)==Vector2i(24,0)
					and duel.snapshot.enemy_x==168 and duel.arena.animator.last_travel==[Vector2(24,92)],
					"actual accepted dash with exact same active threat"):
				print("travel actual: ",duel.snapshot.x,",",duel.snapshot.y," enemy ",duel.snapshot.enemy_x," trail ",duel.arena.animator.last_travel)
				quit(1);return
		elif overlap:
			if t not in [54,55,56]:continue
			var recovered:Dictionary=host.session.resume_battle(admitted.ticket)
			if not check(recovered.ok and recovered.frames.size()==t and recovered.frames[-1]==frame and recovered.state==duel.snapshot
					and duel.snapshot.phase=="active" and duel.snapshot.mine_placed==9
					and Vector2i(duel.snapshot.mine_x,duel.snapshot.mine_y)==Vector2i(36,92),"real accepted alternative detour, mine and active danger"):
				quit(1);return
		else:
			if t not in [22,32,33,50,51,52,53,54,55,138]:continue
			if not check(FileAccess.get_file_as_bytes(active_path)==expected.slice(0,t*Co.Progress.ROW),"exact recorded archive prefix"):quit(1);return
		var wanted:=candidate and t in [51,52,53]
		var dimensions:=[Vector2i(800,600),Vector2i(1280,720)]
		if travel:dimensions.insert(1,Vector2i(850,600))
		for dims:Vector2i in dimensions:
			root.size=dims
			await process_frame
			await process_frame
			var notch_hashes:Array=[]
			for reduced:bool in [false,true]:
				duel.arena.set_reduced_effects(reduced)
				var ops:Array=duel.arena.art_commands()
				var audit:=notch_pixels(ops,duel)
				var cue:=ops.filter(func(op:Dictionary)->bool:return op.has("campaign_player_notch"))
				var rest:=ops.filter(func(op:Dictionary)->bool:return not op.has("campaign_player_notch"))
				var danger:Dictionary=duel.arena.threat_view()
				if travel:
					var player_pos:Vector2=duel.arena.screen_point(Vector2(24,0))
					var strokes:Array=duel.arena._travel_ops(player_pos)
					check(strokes.is_empty() if reduced else (strokes.size()==1 and is_equal_approx(strokes[0].width,2.0)),"Reduced does not draw travel")
					check((cue.size()==15)==(reduced if argv[2]=="travel-unsafe" else dims.x==800),"pixel travel protection and same marker in both effect modes after fix")
				elif overlap:
					var mine:Array=duel.arena._mine_ops()
					check(not mine.is_empty() and mine.all(func(op:Dictionary)->bool:return ops.has(op)),"all actual mine cues retained")
					if dims.x==800:
						var bars:=mine.filter(func(op:Dictionary)->bool:return op.get("type")=="line" and is_equal_approx(op.width,2.6))
						if not check(bars.size()>=5,"mine displays its cyan charge pips"):quit(1);return
						var bar:Dictionary=bars[4]
						var pixel:=Vector2(381.5,238.5)
						check(Geometry2D.get_closest_point_to_segment(pixel,bar.points[0],bar.points[1]).distance_to(pixel)<bar.width/2
							and cue.is_empty()!=(argv[2]=="overlap-unsafe"),"occluded cyan pip under old tab; fixed preserves it")
				elif wanted:
					check(audit.total==60 and audit.ivory==8 and audit.covered==0 and audit.after_both,"clear stamp over original foot layer, no actor overpaint")
					var outline:PackedVector2Array=danger.outline.duplicate()
					outline.resize(outline.size()-1)
					var edges:Array=F.commands(outline,F.Phase.ACTIVE).slice(1,3)
					check(edges.all(func(op:Dictionary)->bool:return ops.find(op)>ops.find(cue.back())),"same exact opaque rim commands remain above the marker")
				else:check(cue.is_empty(),"negative frame does not acquire a new signal")
				notch_hashes.append(notch_sha(cue))
				print("CAMPAIGN PLAYER NOTCH ",JSON.stringify({"tick":t,"w":dims.x,"reduced":reduced,"art":notch_sha(ops),"without":notch_sha(rest),
					"cue":notch_sha(cue),"pixels":audit,"zone":notch_sha(danger),"state":notch_sha(duel.snapshot),
					"arena":str(duel.arena.get_global_rect()),"pointer":str(duel.arena.pointer_world_at(duel.arena.screen_point(Vector2(24,0)),Vector2(duel.snapshot.x,duel.snapshot.y)))}))
			if not (travel and argv[2]=="travel-unsafe"):
				check(notch_hashes[0]==notch_hashes[1],"Reduced does not add a different marker")
	var changed:=campaign_pre.duplicate()
	changed[relative]=FileAccess.get_sha256(active_path)
	check(tree(campaign)==changed and tree(ordinary)==ordinary_pre,"only real active WAL changed, no route/Meta/event/.tip writes")
	print("CAMPAIGN PLAYER NOTCH checks=",checks," failures=",failures)
	quit(int(failures!=0))
