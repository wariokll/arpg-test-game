extends "./hub_route.gd"
## End-to-end bridge: take a real owned item, issue a certified ticket, then
## assert the actual visible HUD. Never synthesizes the ticket or its rule list.
const Host:=preload("res://ui/expedition_host/host.gd")
const CSign:=preload("res://core/combat/signature_rules.gd")
const Policy:=preload("res://core/expedition/signature_policy.gd")
func _run():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):quit(2);return
	var host:=Host.new()
	host.data_dir_override=args[0].path_join("host")
	root.add_child(host)
	await settle()
	hub=host.desk
	var raw: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://core/items/catalog_v1.json"))
	var item: Dictionary=preload("res://core/items/items.gd").roll(raw,1,"lens","angle_lens","proof").item
	var profile:=args[0].path_join("owned")
	DirAccess.make_dir_absolute(profile)
	var opened:=host.session.open_session(profile,raw,"signed_hud",[item])
	if not opened.ok: printerr(opened);quit(1);return
	hub.bind_session(host.session,raw)
	for id in ["origin_trapper","gear","slot_relic_1","equip_"+str(item.instance_id),"gear_back","launch_geared"]:
		await settle()
		if not hub._buttons.has(id):printerr("missing button ",id);quit(1);return
		click(id)
		expect(hub.is_visible_in_tree(),"visible desk during "+id)
	var state:=host.session.view()
	if not state.get("ok",false) or state.get("phase","")!="choose":
		printerr("geared launch did not progress");quit(1);return
	await settle();click("room_"+str(state.choices[0].id))
	var certified: Dictionary=host.session.view().get("ticket",{})
	expect(certified.get(Policy.TICKET_KEY,{}).get("ids",[])==[CSign.TRAP],"authority verified exact originally owned Angle Lens")
	await settle();click("fight")
	var duel: Control=host.active_duel
	if not is_instance_valid(duel): printerr("host declined actual certified ticket");quit(1);return
	duel.set_physics_process(false)
	expect(duel.hud.cards[2].name.text=="Мина-веер" and duel.hud.cards[2].icon.get_meta("quarry_mark")=="fan","actual duel renders the certified rule")
	var ev:=InputEventKey.new()
	ev.physical_keycode=KEY_E;ev.pressed=true
	duel.route_event(ev);duel.advance_seconds(duel.DT)
	expect(duel.hud.cards[2].ready.text.contains("Взвод") and duel.snapshot.active_signature==CSign.TRAP,"certified first mine shows its actual windup")
	print("PIXEL SIGNATURE LIVE checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
