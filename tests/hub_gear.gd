extends "./hub_route.gd"
## Additional real-journal integration: optional loadout and insurance.

func proceed(id: String) -> void:
	await settle()
	if not hub._buttons.has(id):
		expect(false,"missing UI: "+id)
		return
	click(id)

func signature_case(raw: Dictionary) -> void:
	var items := preload("res://core/items/items.gd")
	var a: Dictionary = items.roll(raw,7,"proof_a","echo_seal","proof").item
	var b: Dictionary = items.roll(raw,7,"proof_b","angle_lens","proof").item
	var n: Dictionary = items.roll(raw,7,"proof_n","wayfarer_token","proof").item
	var sample_path := path + "_signatures"
	expect(DirAccess.make_dir_absolute(sample_path)==OK,"new isolated overload proof")
	var sample := Co.new()
	expect(sample.open_session(sample_path,raw,"sample",[a,b,n]).ok,"second fresh journal has two signatures and a neutral")
	hub.bind_session(sample,raw)
	await proceed("gear")
	await proceed("slot_relic_1")
	await fit(Vector2i(800,600))
	await fit(Vector2i(960,640))
	await proceed("equip_"+str(a.instance_id))
	await proceed("slot_relic_2")
	var other: Button = hub._buttons["equip_"+str(b.instance_id)]
	expect(other.text.contains("5 из 4") and other.text.contains("+1"),"signature capacity displays engine's surcharge")
	await proceed("equip_"+str(b.instance_id))
	expect(not hub._prepared_gear.has("relic_2") and hub._notice.contains("5 из 4"),"over-capacity add did not replace original")
	await proceed("slot_back")
	await proceed("slot_relic_1")
	await proceed("insurance")
	expect(hub._insured==a.instance_id,"one item insured locally")
	await proceed("slot_back")
	await proceed("slot_relic_2")
	await proceed("equip_"+str(n.instance_id))
	await proceed("slot_relic_2")
	await proceed("insurance")
	expect(hub._insured==n.instance_id and hub._prepared_gear.size()==2,"transferring insurance retains both equipped items and only one insured")
	await proceed("unequip")
	expect(hub._insured.is_empty() and hub._prepared_gear.size()==1 and hub._prepared_gear.relic_1==a.instance_id,"removing insured item clears only its own slot and insurance")
	expect(sample.view().phase=="hub" and sample.view().owned.size()==3,"signature navigation didn't change authority")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty():
		printerr("Pass a fresh empty temporary directory after --")
		quit(2)
		return
	path = args[0]
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/items/catalog_v1.json"))
	expect(co.open_session(path,raw,"gear_check",[]).ok,"fresh journal")
	hub = Desk.instantiate()
	root.add_child(hub)
	hub.bind_session(co)
	hub.combat_requested.connect(func(t): tickets.append(t.duplicate(true)))
	expect(not hub._buttons.has("gear"),"no gear selector for empty owned inventory")
	await proceed("launch")
	await proceed("room_"+str(co.view().choices[0].id))
	await proceed("fight")
	expect(hub.submit_battle_replay(tickets.back(),frames_for("counter",true)).ok,"real first duel")
	await proceed("room_beacon")
	var trophy: Dictionary = co.view().offers[0]
	var id: String = trophy.instance_id
	await proceed("item_"+id)
	await proceed("accept")
	await proceed("room_lift")
	await proceed("accept")
	expect(co.view().outcome=="evacuated" and co.view().owned.has(id),"trophy belongs to evacuated profile")
	await proceed("camp")
	var untouched := digest_dir(path)
	for dims in [Vector2i(800,600),Vector2i(960,640)]: await fit(dims)
	await proceed("gear")
	for dims in [Vector2i(800,600),Vector2i(960,640)]: await fit(dims)
	var slot := "main_hand" if trophy.base_id=="trail_staff" else "relic_1"
	expect(focus_id()=="gear_back","gear starts with Back focused")
	pad(JOY_BUTTON_DPAD_DOWN)
	expect(focus_id()=="slot_"+slot,"gamepad to compatible slot")
	pad(JOY_BUTTON_A)
	expect(focus_id()=="slot_back","gamepad opens list")
	expect(hub._buttons.has("equip_"+id) and hub._buttons.size()==2,"only the owned compatible trophy plus return")
	key(KEY_DOWN)
	key(KEY_ENTER)
	expect(hub._prepared_gear.get(slot)==id and focus_id()=="slot_"+slot,"keyboard selects trophy and restores parent focus")
	await proceed("slot_"+slot)
	expect(not hub._buttons.has("equip_"+id),"occupied slot offers no implicit replacement")
	await proceed("insurance")
	expect(hub._insured==id,"click insures one equipped trophy")
	key(KEY_ESCAPE)
	expect(focus_id()=="slot_"+slot,"Escape returns to slot")
	pad(JOY_BUTTON_B)
	expect(focus_id()=="gear" and digest_dir(path)==untouched,"gamepad B returns to camp without journal writes")
	var previous: Dictionary = hub._prepared_gear.duplicate()
	hub._prepared_gear[slot]="x".repeat(64)
	hub._insured=""
	var result: Dictionary = hub._launch()
	expect(not result.ok and result.error=="unowned_item" and digest_dir(path)==untouched,"forged ownership cannot report success or write")
	hub._prepared_gear=previous
	hub._insured=id
	hub.refresh()
	await proceed("launch_geared")
	var loaded := co.view()
	expect(loaded.phase=="choose" and loaded.loadout.equipped.has(slot) and loaded.loadout.equipped[slot].instance_id==id,"real Coordinator equipped the selected trophy")
	expect(loaded.receipts[0].outcome.risk.is_empty(),"insured sole item excluded from authoritative wear risk")
	await proceed("room_"+str(loaded.choices[0].id))
	await proceed("fight")
	expect(hub.submit_battle_replay(tickets.back(),frames_for("counter",false)).ok,"second duel completes with recorded loss")
	expect(co.view().outcome=="dead" and not co.view().wear.has(id),"insurance survives actual loss")
	await proceed("camp")
	await proceed("gear")
	await proceed("slot_"+slot)
	await proceed("equip_"+id)
	pad(JOY_BUTTON_B)
	await proceed("launch")
	loaded=co.view()
	expect(loaded.phase=="choose" and loaded.loadout.equipped.is_empty() and loaded.loadout.rating==0 and loaded.owned.has(id),"explicit zero-kit start disregards and clears draft without altering trophy")
	await signature_case(raw)
	print("HUB GEAR: ",checks," checks; ",failures," failed")
	quit(1 if failures else 0)
