extends "./hub_route.gd"
## Reducer-backed HUD and actual inspection through an owned-item journal.
const Sig:=preload("res://ui/quarry/signature_readout.gd")
const F:=preload("res://ui/quarry/folio.gd")
const D:=preload("res://ui/duel/duel.tscn")
func input(d: Control,k: Key,down: bool):
	var ev:=InputEventKey.new();ev.physical_keycode=k;ev.pressed=down
	d.route_event(ev)
func step(d: Control):
	d.advance_seconds(1.0/Combat.HZ)
func _run():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]):quit(2);return
	var raw: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://core/items/catalog_v1.json"))
	var a: Dictionary=preload("res://core/items/items.gd").roll(raw,1,"counter_drop","echo_seal","proof").item
	var b: Dictionary=preload("res://core/items/items.gd").roll(raw,1,"trap_drop","angle_lens","proof").item
	var n: Dictionary=preload("res://core/items/items.gd").roll(raw,1,"neutral_drop","wayfarer_token","proof").item
	expect(Sig.item_text(a,"counter").contains("После парирования") and Sig.item_text(a,"counter").contains("узком"),"actual Echo Seal shape and trigger")
	expect(Sig.item_text(b,"counter").contains("только класс Ловчий") and Sig.item_text(b,"trapper").contains("центр"),"actual Angle Lens cross-class and central gap")
	expect(Sig.item_text(n,"counter").is_empty(),"neutral does not claim a rule")
	var line:=F.compare(a,b,"Реликвия I")
	expect(line.contains("+ Ответный импульс") and line.contains("− Веер ловушек"),"compares actual rule gain and loss independently of roll levels")
	expect(Sig.delta(a,a).is_empty(),"same rule is not claimed gained or lost")
	var opened:=co.open_session(args[0],raw,"gear_ux",[a,b,n])
	if not opened.ok: printerr(opened);quit(1);return
	root.content_scale_size=Vector2i.ZERO;root.size=Vector2i(800,600)
	hub=Desk.instantiate();root.add_child(hub);hub.bind_session(co)
	var before:=digest_dir(args[0])
	await settle();click("gear");await settle();click("slot_relic_1");await settle()
	var b_view: Button=hub._buttons["equip_"+b.instance_id]
	var a_view: Button=hub._buttons["equip_"+a.instance_id]
	expect(b_view.text.contains("только класс Ловчий") and a_view.text.contains("узком секторе"),"readable with gamepad without relying on pointer hover")
	expect(a_view.tooltip_text.contains("Дальность") or a_view.tooltip_text.contains("дальность"),"equipment tooltip explains tradeoff")
	expect(digest_dir(args[0])==before and not co.view().loadout.get("equipped",{}).has("relic_1"),"inspection never commits a loadout or authority")
	hub.queue_free();await settle()

	var d:=D.instantiate()
	root.add_child(d);d.set_physics_process(false)
	var clean:=Combat.initial_state("counter","fixture",0,[])
	d._start_from(clean)
	expect(d.hud.cards[0].name.text=="Удар" and not d.hud.cards[0].frame.tooltip_text.contains("импульс"),"unmodified duel stays unmodified")
	# A matching certified field comes only from the reducer's verified payload,
	# not from the items just inspected; wrong-origin rules still reduce to none.
	d._start_from(Combat.initial_state("counter","fixture",0,["trap_fan"]))
	expect(d.hud.cards[0].name.text=="Удар","wrong origin does not show active effect")
	d._start_from(Combat.initial_state("counter","fixture",0,["counterpulse"]))
	expect(d.hud.cards[0].name.text=="Удар / импульс" and not d.hud.cards[0].ready.text.contains("Импульс готов"),"no ready pulse before a parry")
	var deadline:=false
	for i in 200:
		var s: Dictionary=d.snapshot
		var hazard:=Combat.hazard(s)
		input(d,KEY_Q,s.phase=="warning" and s.tick+1==hazard.from_tick)
		step(d)
		if d.snapshot.tick+1<d.snapshot.riposte_until:
			deadline=true
			break
	expect(deadline and d.hud.cards[0].ready.text.contains("Импульс готов"),"real parry opens visible ready window")
	while d.snapshot.tick+1<d.snapshot.riposte_until:step(d)
	expect(not d.hud.cards[0].ready.text.contains("Импульс готов"),"can't falsely say ready when next input equals exclusive window end")

	d._start_from(Combat.initial_state("trapper","fixture",0,["trap_fan"]))
	expect(d.hud.cards[2].name.text=="Мина-веер" and d.hud.cards[2].ready.text.contains("Готово"),"real alternate shape and ready to place")
	input(d,KEY_E,true);step(d);input(d,KEY_E,false)
	var zone:=Combat.mine_geometry(d.snapshot)
	expect(zone.shape=="fan" and d.hud.cards[2].ready.text.contains("Взвод"),"real alternate mine counts down")
	while d.snapshot.tick<zone.armed_tick:step(d)
	expect(d.hud.cards[2].ready.text.contains("Взведена"),"armed state starts at reducer armed event")
	d._start_from(Combat.initial_state("trapper"))
	expect(d.hud.cards[2].name.text=="Мина" and not d.hud.cards[2].frame.tooltip_text.contains("лепестка"),"no stale signature text after starting a clean encounter")
	d.queue_free();await settle()
	print("PIXEL SIGNATURE UI checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
