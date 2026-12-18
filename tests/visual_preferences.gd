extends "./hub_route.gd"
## Runs in separate child processes against an explicitly isolated Godot profile.
const Main:=preload("res://main.tscn")
const P:=preload("res://ui/quarry/visual_preferences.gd")
const SEED:="# Другие настройки остаются как введены\nui_scale = 1.27500\nfuture.option = free=value\n"
func write_sample(content: PackedByteArray) -> bool:
	var f:=FileAccess.open("user://"+P.FILE,FileAccess.WRITE)
	return f!=null and f.store_buffer(content)

func _run():
	var args:=OS.get_cmdline_user_args()
	var sandbox:=OS.get_environment("ARPG_PREF_TEST_ROOT").replace("\\","/").trim_suffix("/")
	var current:=ProjectSettings.globalize_path("user://").replace("\\","/").trim_suffix("/")
	if sandbox.is_empty() or not current.to_lower().begins_with(sandbox.to_lower()+"/") or args.size()!=1 or args[0] not in ["write","read","broken"]:
		printerr("No explicitly isolated app-user-data directory; no test writes")
		quit(2)
		return
	var mode: String=args[0]
	await run_phase(mode)
	print("VISUAL PREFS %s checks=%d failures=%d" % [mode,checks,failures])
	quit(1 if failures else 0)

func run_phase(mode: String):
	var setting:="user://"+P.FILE
	var save_dir:=ProjectSettings.globalize_path("user://expedition_v2")
	var root_user:=DirAccess.open("user://")
	expect(not ProjectSettings.globalize_path(setting).begins_with(save_dir+"/"),"preferences are a separate sibling namespace")
	if mode=="write":
		expect(not FileAccess.file_exists(setting) and not DirAccess.dir_exists_absolute(save_dir),"new app profile")
		expect(P.load_user_setting().ok and not P.load_user_setting().reduced,"absent file defaults without creating any settings")
		expect(write_sample(SEED.to_utf8_buffer()),"fixture with unknown keys and UTF-8 comment")
	elif mode=="read":
		expect(FileAccess.get_file_as_string(setting)==SEED+"reduced_effects=true\n","later process sees exact preserved keys plus saved value")
	else:
		expect(FileAccess.get_file_as_string(setting)==SEED+"reduced_effects=true\nreduced_effects=false\n","toggle back persisted in later process")
		expect(not P._decode(PackedByteArray([0xff,0x0a])).ok and not P._decode(PackedByteArray([0xed,0xa0,0x80,0x0a])).ok,"invalid UTF-8 isn't coerced")
		expect(not P._decode("reduced_effects=maybe\n".to_utf8_buffer()).ok and not P._decode("reduced_effects=true".to_utf8_buffer()).ok,"bad or torn records are rejected")
		expect(not P._decode("# ignored\nnot an assignment\n".to_utf8_buffer()).ok,"garbage lines are not silently discarded")
		var huge:=SEED
		huge+=("x".repeat(P.MAX_BYTES))
		expect(not P._decode(huge.to_utf8_buffer()).ok,"settings are size bounded")
		expect(write_sample((SEED+"reduced_effects=true\npartially written").to_utf8_buffer()),"fixture torn settings only")

	var before_start:=digest_dir(save_dir) if DirAccess.dir_exists_absolute(save_dir) else {}
	var host:=Main.instantiate()
	root.add_child(host);await settle()
	for down: bool in [true,false]:
		var enter:=InputEventKey.new()
		enter.keycode=KEY_ENTER
		enter.physical_keycode=KEY_ENTER
		enter.pressed=down
		root.push_input(enter,true)
	await settle()
	if not is_instance_valid(host.desk):
		expect(false,"main loaded a valid gameplay profile")
		return
	hub=host.desk
	if mode=="write":
		expect(not host.visual_effects.reduced and hub._buttons.visual_effects.text.contains("обычно"),"default readable")
		click("launch");await settle()
		var s: Dictionary=host.session.view()
		click("room_"+str(s.choices[0].id));await settle();click("fight")
		var d: Control=host.active_duel
		if not is_instance_valid(d): expect(false,"real battle opened");return
		d.set_physics_process(false)
		for f in frames_for("counter",true):
			var guard:=InputEventKey.new();guard.physical_keycode=KEY_Q;guard.pressed=f.action_bits==Combat.GUARD
			var light:=InputEventMouseButton.new()
			light.button_index=MOUSE_BUTTON_LEFT;light.pressed=f.action_bits==Combat.LIGHT
			light.position=d.arena.get_global_transform_with_canvas()*d.arena.screen_point(Vector2(d.snapshot.enemy_x,d.snapshot.enemy_y))
			d.route_event(guard);d.route_event(light);d.advance_seconds(d.DT)
		expect(host.last_submission.get("ok",false) and host.session.view().last_battle=="victory","real committed battle receipt exists")
		await settle();click("room_beacon");await settle()
		click("item_"+str(host.session.view().offers[0].instance_id));await settle();click("accept")
		await settle();click("room_lift");await settle();click("accept");await settle();click("camp")
		expect(host.session.view().outcome=="evacuated","completed game state left in independent journal")
	elif mode=="read":
		expect(before_start==digest_dir(save_dir) and host.session.view().outcome=="evacuated","profile and battle records reopened unchanged")
		expect(host.visual_effects.reduced,"second independent OS process loads reduced effects")
		click("camp")
	else:
		expect(not host.visual_effects.reduced and before_start==digest_dir(save_dir),"corrupt preference falls back without repairing/changing gameplay")
		click("camp")
	await settle()
	var receipts:=digest_dir(save_dir)
	var config_before:=FileAccess.get_file_as_bytes(setting)
	click("visual_effects");await settle()
	expect(digest_dir(save_dir)==receipts,"toggle never rewrites a gameplay record")
	expect(host.visual_effects.reduced==(mode!="read"),"toggle immediately changes visible presentation")
	if mode=="broken":
		expect(FileAccess.get_file_as_bytes(setting)==config_before and hub._buttons.visual_effects.text.contains("на этот сеанс"),
			"corrupt file is left byte-for-byte; visible session-only fallback")
		var good: PackedByteArray=SEED.to_utf8_buffer()
		expect(write_sample(good),"replace fixture ourselves to test explicit denied write")
		expect(root_user.make_dir(P.LOCK)==OK,"fixture held write lock")
		click("visual_effects");await settle()
		expect(FileAccess.get_file_as_bytes(setting)==good and hub._buttons.visual_effects.text.contains("на этот сеанс"),
			"denied write remains session-only and preserves existing settings")
		expect(digest_dir(save_dir)==receipts,"denial cannot affect journal")
		root_user.remove(P.LOCK)
	else:
		var expected:=SEED+"reduced_effects=true\n"+("reduced_effects=false\n" if mode=="read" else "")
		expect(FileAccess.get_file_as_string(setting)==expected and hub._buttons.visual_effects.tooltip_text.contains("Сохраняется"),
			"explicit preference commits without changing other keys or comments")
	host.queue_free();await settle()
