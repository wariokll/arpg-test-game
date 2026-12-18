extends "./campaign_launcher.gd"
## Recorded campaign replay, two viewports and an in-place presentation A/B.
const AKEY:="heart_phase1_shutter_a"
const BKEY:="heart_phase1_shutter_b"
var _stock_windup:String
func art_hash(v:Variant)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(v))
	return h.finish().hex_encode()

func compare_pixel_cel(old:Dictionary,new:Dictionary,arena:Control,threat:Dictionary)->Dictionary:
	var input:Image=arena.pixel_texture(old.key).get_image()
	var output:Image=arena.pixel_texture(new.key).get_image()
	var pixels:=0
	var clear:=100000.0
	var same_alpha:=input.get_size()==Vector2i(72,72) and input.get_size()==output.get_size()
	if not same_alpha:return {"pixels":-1,"alpha":false,"margin":0}
	var outline:PackedVector2Array=threat.outline
	var rect:Rect2=old.rect
	for y:int in range(72):
		for x:int in range(72):
			var a:=input.get_pixel(x,y)
			var b:=output.get_pixel(x,y)
			if a==b:continue
			same_alpha=same_alpha and a.a==b.a
			pixels+=1
			if x<28 or x>48 or y<29 or y>41 or a.a!=1.0:same_alpha=false
			var p:=rect.position+Vector2(x+0.5,y+0.5)*2.0
			for i in range(outline.size()-1):
				var q:=Geometry2D.get_closest_point_to_segment(p,outline[i],outline[i+1])
				clear=minf(clear,p.distance_to(q))
	return {"pixels":pixels,"alpha":same_alpha,"margin":clear}

func observe_shutter(duel:Control)->void:
	var arena:Control=duel.arena
	var t:int=duel.snapshot.tick
	var saved:=art_hash(duel.snapshot)
	for dims:Vector2i in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=dims
		await process_frame
		await process_frame
		for reduced:bool in [false,true]:
			arena.set_reduced_effects(reduced)
			var threat:Dictionary=arena.threat_view()
			var opts:Array=arena.art_commands()
			check(art_hash(arena.pixel_texture("heart_phase1_windup").get_image().get_data())==_stock_windup, "shared imported base texture was not changed")
			arena.set_meta("campaign_heart_anticipation",false)
			var base:Array=arena.art_commands()
			arena.set_meta("campaign_heart_anticipation",true)
			var n:=0
			var chosen:=""
			var wanted:=((AKEY if t<45 else BKEY) if not reduced and t in [39,44,45,50] else "")
			var metrics:Dictionary={}
			check(base.size()==opts.size() and art_hash(duel.snapshot)==saved and arena.threat_view()==threat,
				"same painter length, accepted danger and gameplay")
			if base.size()!=opts.size():return
			for i in base.size():
				var a:Dictionary=base[i]
				var b:Dictionary=opts[i]
				if a==b:continue
				n+=1
				chosen=b.get("key","")
				var normalized:=b.duplicate()
				normalized["key"]=a.get("key","")
				check(a==normalized and a.get("key")=="heart_phase1_windup" and not wanted.is_empty() and chosen==wanted,
					"only existing enemy cel changed in same exact slot, pivot, order and tint")
				if not wanted.is_empty() and chosen==wanted:
					metrics=compare_pixel_cel(a,b,arena,threat)
					check(metrics.alpha and metrics.pixels==(59 if chosen==AKEY else 142) and metrics.margin>=32.0,
						"known chest-only pixels, same whole alpha and protected threat clearance")
			check(n==(0 if wanted.is_empty() else 1),"exact expected cadence, including Reduced and attack negatives")
			if t==33 or t==51:
				check(threat.zone.radius==112 and threat.zone.x==216 and threat.zone.from_tick==51 and threat.zone.until_tick==54,
					"exact original accepted first impact footprint")
			if t==121:check(threat.zone.shape=="strip" and n==0,"real later crosscut is not the first disk tell")
			print("CAMPAIGN HEART SHUTTER ",JSON.stringify({"t":t,"w":dims.x,"reduced":reduced,"variant":chosen,"changes":n,
				"snapshot":saved,"zone":art_hash(threat),"before":art_hash(base),"after":art_hash(opts),"pixels":metrics}))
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
	if not check(is_instance_valid(duel) and duel.snapshot.tick==1 and admitted.battle_resumable and tree(campaign)==campaign_pre
			and duel.arena.get_meta("campaign_heart_anticipation",false),"actual chosen and verified campaign at the accepted t1 cut"):quit(1);return
	var other:Dictionary=admitted.ticket.duplicate()
	other["node"]="gallery"
	other["encounter"]="fixture"
	var negative:Control=host._make_duel(other)
	check(not negative.has_meta("campaign_heart_anticipation"),"wrong encounter and room rejected by trusted launcher gate")
	negative.free()
	var original_profile:String=host.server_profile_id
	host.server_profile_id="local_player"
	negative=host._make_duel(admitted.ticket)
	check(not negative.has_meta("campaign_heart_anticipation"),"no context for ordinary family (scope unit probe, does not mount)")
	negative.free()
	host.server_profile_id=original_profile
	duel.set_physics_process(false)
	_stock_windup=art_hash(duel.arena.pixel_texture("heart_phase1_windup").get_image().get_data())
	var active_path:=wal(campaign,admitted.ticket)
	var relative:=str("battle_progress/",admitted.challenge,".frames")
	await observe_shutter(duel)
	for t:int in range(2,122):
		var pos:=(t-1)*Co.Progress.ROW
		var frame:=Co.Progress._decode(expected.slice(pos,pos+Co.Progress.FIELDS))
		if not check(drive_accepted_frame(frame,duel) and duel.snapshot.tick==t,"real physical accepted input "+str(t)):quit(1);return
		if t not in [33,38,39,44,45,50,51,121]:continue
		if not check(FileAccess.get_file_as_bytes(active_path)==expected.slice(0,t*Co.Progress.ROW),"exact recorded archive prefix"):quit(1);return
		await observe_shutter(duel)
	var changed:=campaign_pre.duplicate()
	changed[relative]=FileAccess.get_sha256(active_path)
	check(tree(campaign)==changed and tree(ordinary)==ordinary_pre,"only real active WAL changed, no route/Meta/event/.tip writes")
	print("CAMPAIGN HEART SHUTTER checks=",checks," failures=",failures)
	quit(int(failures!=0))
