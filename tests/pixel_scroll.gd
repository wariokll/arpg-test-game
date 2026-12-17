extends "./hub_route.gd"
## Real owned items, overflow, and real viewport input. No focus shortcuts.
func _run():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]): quit(2);return
	var raw: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://core/items/catalog_v1.json"))
	var items: Array=[]
	for i in 18:
		items.append(preload("res://core/items/items.gd").roll(raw,17,"proof_%d"%i,"echo_seal","proof").item)
	var opened:=co.open_session(args[0],raw,"scroller",items)
	if not opened.ok: printerr(opened);quit(1);return
	root.content_scale_size=Vector2i.ZERO;root.size=Vector2i(800,600)
	hub=Desk.instantiate();root.add_child(hub);hub.bind_session(co)
	await settle();click("gear");await settle();click("slot_relic_1");await settle()
	expect(hub._order.size()==19 and hub._scroll.get_v_scroll_bar().visible,"long real equipment list scrolls")
	var focus_count:=0
	var seen:={}
	for i in hub._order.size():
		var b: Button=root.gui_get_focus_owner()
		seen[b.get_meta("hub_id")]=true
		expect(hub._scroll.get_global_rect().grow(1).encloses(b.get_global_rect()),"focused item fully in scroll viewport")
		expect(b.get_global_rect().end.y<=hub._layout.get_child(-1).get_global_rect().position.y and b.get_global_rect().position.x>=hub._scroll.get_global_rect().position.x,"no overlap with navigation or illustration")
		if i<hub._order.size()-1:
			pad(JOY_BUTTON_DPAD_DOWN);await settle()
		focus_count+=1
	expect(seen.size()==19 and hub._scroll.scroll_vertical>0,"all distinct targets navigated via pad")
	pad(JOY_BUTTON_A);await settle()
	expect(hub._prepared_gear.has("relic_1"),"A selects last scrolled item")
	return _end()
func _end():
	print("PIXEL SCROLL checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
