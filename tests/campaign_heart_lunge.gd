extends "./campaign_launcher.gd"
## Accepted archive from the real launcher; no fixture state is fabricated.
## The supplied XDG_DATA_HOME must be a disposable campaign at the t121 cut.
const Fold:=preload("res://ui/duel/heart_lunge.gd")
const STOCK:="heart_phase2_attack"
var source_sha:=""

func art_hash(raw:PackedByteArray)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(raw)
	return h.finish().hex_encode()

func safe_cel(before:Dictionary,hero:Dictionary,protected:Array,arena:Control)->Dictionary:
	var first:Image=arena.pixel_texture(STOCK).get_image()
	var last:Image=arena.pixel_texture(Fold.KEY).get_image()
	var other:Image=arena.pixel_texture(hero.key).get_image()
	var full:=first.get_size()==Vector2i(72,72) and last.get_size()==first.get_size()
	if not full:return {"pixels":0,"alpha":false,"hero":-1,"margin":0}
	var pixels:int=0
	var hero_overlap:int=0
	var margin:=100000.0
	var rect:Rect2=before.rect
	var hrect:Rect2=hero.rect
	for y:int in range(72):
		for x:int in range(72):
			var a:=first.get_pixel(x,y)
			var b:=last.get_pixel(x,y)
			if a==b:continue
			pixels+=1
			full=full and a.a==1.0 and b.a==a.a and a.to_rgba32()!=Fold.INK.to_rgba32() \
				and x>=17 and x<=29 and y>=9 and y<=20 \
				and b.to_rgba32() in [Fold.SLATE.to_rgba32(),Fold.INK.to_rgba32()]
			for cell:Vector2 in [Vector2(0.5,0.5),Vector2(1.5,0.5),Vector2(0.5,1.5),Vector2(1.5,1.5)]:
				var p:=rect.position+Vector2(x*2,y*2)+cell
				if hrect.has_point(p):
					var uv:=Vector2i((p-hrect.position)/2.0)
					if other.get_pixelv(uv).a>0.0:hero_overlap+=1
				for op:Dictionary in protected:
					var line:PackedVector2Array=op.points
					for i:int in range(line.size()-1):
						var q:=Geometry2D.get_closest_point_to_segment(p,line[i],line[i+1])
						margin=minf(margin,p.distance_to(q)-op.width*0.5)
	return {"pixels":pixels,"alpha":full,"hero":hero_overlap,"margin":snappedf(margin,0.001)}

func observe_fold(duel:Control)->void:
	var arena:Control=duel.arena
	var s:Dictionary=duel.snapshot
	var accepted:=art_hash(var_to_bytes(s))
	for dims:Vector2i in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=dims
		await process_frame
		await process_frame
		for reduced:bool in [false,true]:
			arena.set_reduced_effects(reduced)
			var threat:Dictionary=arena.threat_view()
			var opt:Array=arena.art_commands()
			arena.set_meta("campaign_heart_lunge",false)
			var base:Array=arena.art_commands()
			arena.set_meta("campaign_heart_lunge",true)
			check(art_hash(arena.pixel_texture(STOCK).get_image().get_data())==source_sha,"shared base pixels are unchanged")
			if not check(base.size()==opt.size() and arena.threat_view()==threat and art_hash(var_to_bytes(duel.snapshot))==accepted,
				"exact same accepted state, danger, command count"):return
			var hits:int=0
			var metrics:Dictionary={}
			var wanted:bool=not reduced and s.tick in [748,749]
			var hero:Dictionary={}
			for op:Dictionary in base:
				if op.type=="sprite" and (op.key.begins_with("trapper") or op.key.begins_with("guardian")):hero=op
			for i:int in base.size():
				var a:Dictionary=base[i]
				var b:Dictionary=opt[i]
				if a==b:continue
				hits+=1
				var normalized:=b.duplicate()
				normalized["key"]=a.get("key","")
				if not check(wanted and a.get("key")==STOCK and b.get("key")==Fold.KEY and a==normalized and not hero.is_empty(),
					"one original sprite slot only; not a new draw, timing or geometry"):return
				var top:=base.slice(-6)
				if not check(top.all(func(op:Dictionary)->bool:return op.type=="line"),"real final two attack rims and four direction strokes"):return
				metrics=safe_cel(a,hero,top,arena)
				check(metrics.pixels==47 and metrics.alpha and metrics.hero==0 and metrics.margin>=29.0,
					"plate stays in known opaque texels, away from hero and the protected actual strokes")
			check(hits==int(wanted),"exact A/B cadence and byte-identical unchanged draws")
			print("LUNGE FOLD ",JSON.stringify({"tick":s.tick,"w":dims.x,"reduced":reduced,"changed":hits,"pixels":metrics,
				"base":art_hash(var_to_bytes(base)),"opt":art_hash(var_to_bytes(opt)),"zone":art_hash(var_to_bytes(threat))}))
	arena.set_reduced_effects(false)

func _run()->void:
	var argv:=OS.get_cmdline_user_args()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if argv.size()!=1 or not argv[0].is_absolute_path() or not xdg.get_file().begins_with("campaign-proof.") or not user.begins_with(xdg.trim_suffix("/")+"/"):
		quit(2);return
	var expected:=FileAccess.get_file_as_bytes(argv[0])
	if expected.size()!=888*Co.Progress.ROW:quit(2);return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	ordinary=user.path_join("expedition_v2")
	campaign_parent=user.path_join(Launch.CAMPAIGN_HOME)
	campaign=campaign_parent.path_join(Launch.CAMPAIGN_ID)
	var ordinary_pre:=tree(ordinary)
	var campaign_pre:=tree(campaign)
	mount()
	if not check(has_menu(["Обычный профиль","Продолжить экспедицию"]),"real launcher options"):quit(1);return
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	var admitted:Dictionary=host.session.view()
	press("fight")
	var duel:Control=host.active_duel
	var active_path:=wal(campaign,admitted.ticket)
	if not check(is_instance_valid(duel) and duel.snapshot.tick==121 and admitted.battle_resumable
			and tree(campaign)==campaign_pre and FileAccess.get_file_as_bytes(active_path)==expected.slice(0,121*Co.Progress.ROW)
			and duel.arena.get_meta("campaign_heart_lunge",false),"actual chosen campaign from exact accepted t121 cut"):quit(1);return
	var other:Dictionary=admitted.ticket.duplicate()
	other["node"]="gallery"
	var negative:Control=host._make_duel(other)
	check(not negative.has_meta("campaign_heart_lunge"),"other location cannot opt in")
	negative.free()
	var profile:String=host.server_profile_id
	host.server_profile_id="local_player"
	negative=host._make_duel(admitted.ticket)
	check(not negative.has_meta("campaign_heart_lunge"),"ordinary profile cannot opt in")
	negative.free()
	host.server_profile_id=profile
	duel.set_physics_process(false)
	source_sha=art_hash(duel.arena.pixel_texture(STOCK).get_image().get_data())
	await observe_fold(duel) # Genuine phase-I crosscut negative.
	for t:int in range(122,751):
		var pos:=(t-1)*Co.Progress.ROW
		var frame:=Co.Progress._decode(expected.slice(pos,pos+Co.Progress.FIELDS))
		if not check(drive_accepted_frame(frame,duel) and duel.snapshot.tick==t,"accepted archived physical input "+str(t)):quit(1);return
		if t<745:continue
		var zone:Dictionary=C.hazard(duel.snapshot)
		check(FileAccess.get_file_as_bytes(active_path)==expected.slice(0,t*Co.Progress.ROW),"exact archived WAL prefix at capture")
		check((zone.is_empty() and duel.snapshot.phase=="recover") if t==750 else
			(zone.get("behavior")=="lunge" and zone.get("from_tick")==746 and zone.get("until_tick")==750
				and zone.x==-45 and zone.y==-19 and zone.half_x==192 and zone.half_y==128
				and zone.heading_x==-1 and zone.heading_y==0 and duel.snapshot.phase==("warning" if t==745 else "active")),
			"actual lunge bracket and original immutable corridor")
		await observe_fold(duel)
	var changed:=campaign_pre.duplicate()
	changed[str("battle_progress/",admitted.challenge,".frames")]=FileAccess.get_sha256(active_path)
	check(tree(campaign)==changed and tree(ordinary)==ordinary_pre,"only disposable battle WAL changed")
	print("LUNGE FOLD DONE ",checks," ",failures)
	quit(int(failures!=0))
