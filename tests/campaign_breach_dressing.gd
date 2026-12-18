extends "./campaign_launcher.gd"
const DRESS:="campaign_breach_dressing"
const NEW:="set_breach_sluice"
const OLD:="set_furnace"
const OrdinaryDuel:=preload("res://ui/duel/duel.tscn")

func dressing_rows(ops:Array,key:String)->Array:
	return ops.filter(func(op:Dictionary)->bool:return op.get("type")=="sprite" and op.get("key")==key)

func test_visible(duel:Control,t:int)->void:
	var v:Control=duel.arena
	for dims:Vector2i in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=dims
		await process_frame
		await process_frame
		for reduced:bool in [false,true]:
			v.set_reduced_effects(reduced)
			var before_state:Dictionary=duel.snapshot.duplicate(true)
			var before_zone:Dictionary=v.threat_view()
			var before_pointer:Vector2=v.pointer_world_at(v.screen_point(Vector2(24,0)),Vector2(duel.snapshot.x,duel.snapshot.y))
			var with_sluice:Array=v.art_commands()
			v.remove_meta(DRESS)
			var with_furnace:Array=v.art_commands()
			v.set_meta(DRESS,true)
			var now:Array=dressing_rows(with_sluice,NEW)
			var prior:Array=dressing_rows(with_furnace,OLD)
			if not check(now.size()==1 and prior.size()==1,"one Heart prop in both branches"):
				continue
			var index:int=with_sluice.find(now[0])
			var normalized:Dictionary=now[0].duplicate(true)
			normalized.key=OLD
			with_sluice[index]=normalized
			check(with_sluice==with_furnace and index==with_furnace.find(prior[0]) and now[0].rect.size==Vector2(140,112),
				"only dressing texture changes, identical transform/tint/order and every original command")
			check(duel.snapshot==before_state and v.threat_view()==before_zone
				and v.pointer_world_at(v.screen_point(Vector2(24,0)),Vector2(duel.snapshot.x,duel.snapshot.y))==before_pointer,
				"pose, arena warning and input projection unchanged")
			print("BREACH DRESS SET ",JSON.stringify({"w":dims.x,"t":t,"reduced":reduced,"index":index,"rect":str(now[0].rect),
				"phase":duel.snapshot.phase,"new":NEW,"old":OLD}))

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	var user:=ProjectSettings.globalize_path("user://").simplify_path()
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if args.size()!=1 or not args[0].is_absolute_path() or not xdg.get_file().begins_with("campaign-proof.") or not user.begins_with(xdg.trim_suffix("/")+"/"):
		quit(2);return
	var tape:=FileAccess.get_file_as_bytes(args[0])
	if tape.size()!=888*Co.Progress.ROW:quit(2);return
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(800,600)
	ordinary=user.path_join("expedition_v2")
	campaign_parent=user.path_join(Launch.CAMPAIGN_HOME)
	campaign=campaign_parent.path_join(Launch.CAMPAIGN_ID)
	var prior_ordinary:=tree(ordinary)
	var prior_campaign:=tree(campaign)
	mount()
	if not check(has_menu(["Обычный профиль","Продолжить экспедицию"]),"real profile picker"):quit(1);return
	pad(JOY_BUTTON_DPAD_DOWN)
	keyboard(KEY_ENTER)
	var admitted:Dictionary=host.session.view()
	press("fight")
	var duel:Control=host.active_duel
	if not check(is_instance_valid(duel) and duel.snapshot.tick==1 and duel.arena.get_meta(DRESS,false) and tree(campaign)==prior_campaign,
		"actual Continue enters Heart on t1 with exact independent context, without writing"):
		quit(1);return
	duel.set_physics_process(false)
	var tex:Texture2D=duel.arena.pixel_texture(NEW)
	var stove:Texture2D=duel.arena.pixel_texture(OLD)
	if not check(tex.get_size()==Vector2(70,56) and tex.get_size()==stove.get_size()
			and duel.arena.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST,"same pixel art scale, new texture really imported"):
		quit(1);return
	# Same launcher/campaign, but no marker for other legitimate route roles.
	for pair in [["gallery","fixture"],["gate","quarry_elite"],["spillway","fixture"],["breach","fixture"]]:
		var next:Control=host._make_duel({"node":pair[0],"encounter":pair[1]})
		check(not next.has_meta(DRESS),"only Heart duel from campaign contains the prop flag")
		next.free()
	var path:=wal(campaign,admitted.ticket)
	var rel:=str("battle_progress/",admitted.challenge,".frames")
	await test_visible(duel,1)
	for t:int in range(2,139):
		var pos:=(t-1)*Co.Progress.ROW
		var frame:=Co.Progress._decode(tape.slice(pos,pos+Co.Progress.FIELDS))
		if not check(drive_accepted_frame(frame,duel),"actual viewport input "+str(t)):quit(1);return
		if t in [33,51,138]:
			if not check(FileAccess.get_file_as_bytes(path)==tape.slice(0,t*Co.Progress.ROW),"exact confirmed reference tape"):quit(1);return
			await test_visible(duel,t)
	var expected:=prior_campaign.duplicate()
	expected[rel]=FileAccess.get_sha256(path)
	check(tree(campaign)==expected and tree(ordinary)==prior_ordinary,"no new route, item or other writes")
	discard_host()
	mount()
	keyboard(KEY_ENTER)
	var training:Control=OrdinaryDuel.instantiate()
	root.add_child(training)
	training.set_physics_process(false)
	training.start("trapper","quarry_boss")
	await process_frame
	check(not training.arena.has_meta(DRESS) and dressing_rows(training.arena.art_commands(),NEW).is_empty()
		and dressing_rows(training.arena.art_commands(),OLD).size()==1,"standalone training Heart retains its original furnace")
	check(is_instance_valid(host.desk) and not host.server_ward_study,"real ordinary menu uses ordinary profile")
	var stock:Control=host._make_duel({"node":"breach","encounter":"quarry_boss"})
	check(not stock.has_meta(DRESS),"ordinary real launcher never opts Heart into campaign dressing")
	stock.free()
	training.free()
	print("BREACH DRESSING checks=",checks," failures=",failures)
	quit(int(failures!=0))
