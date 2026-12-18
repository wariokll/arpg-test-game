extends "./hub_route.gd"
## Reads a genuine Gate prefix from retained evidence; writes only fresh scratch copies.
const CatalogResource := preload("res://core/items/item_resource.gd")
const PENDING_ID := "72a893af055d46624c808e3dce26decd8bc98a012e7253324f210a38371de114"
const EXPECTED_TIP := "448c52be28bf8b40207ec3dffdef2a4a721df7c3777ddd739c253bff3784a7f1"
const TITLE := "Угловая линза  ·  не закреплено"
const LIFT_TEXT := "Сохранит незакреплённое. Поход завершится."

class InspectOnly extends RefCounted:
	var model: Dictionary
	func view() -> Dictionary: return model.duplicate(true)
	func dispatch(_command: Dictionary) -> Dictionary: return {"ok":false}

func clone(src: String,dst: String) -> bool:
	var d:=DirAccess.open(src)
	if d==null or DirAccess.make_dir_absolute(dst)!=OK:return false
	d.include_hidden=true
	for f:String in d.get_files():
		if d.is_link(f) or DirAccess.copy_absolute(src.path_join(f),dst.path_join(f))!=OK:return false
	for f:String in d.get_directories():
		if d.is_link(f) or not clone(src.path_join(f),dst.path_join(f)):return false
	return true

func show_gate(dst: String) -> bool:
	co=Co.new()
	var state:=co.open_session(dst,CatalogResource.copy_v1(),"local_player",[])
	if not state.get("ok",false) or state.run_id!="economy_open_1" or state.phase!="choose" or state.node!="gate" \
			or state.pending.size()!=1 or state.pending.get(PENDING_ID,{}).get("base_id")!="angle_lens" \
			or state.owned.has(PENDING_ID) or not hub_safe_lift(state):return false
	if not state.receipts.any(func(r:Dictionary)->bool: return r.kind=="found" and r.outcome.pending==PENDING_ID):return false
	hub=Desk.instantiate()
	root.add_child(hub)
	hub.bind_session(co)
	return true

func hub_safe_lift(state: Dictionary) -> bool:
	var keys: Array=state.choices.map(func(n:Dictionary)->String:return n.id)
	keys.sort()
	return keys==["breach","lift"]

func body_text(node:String) -> String:
	var label:=hub.find_child(node,true,false) as Label
	return label.text if is_instance_valid(label) else ""

func _refreshed_pending(dst: String) -> void:
	var original:=digest_dir(dst)
	var card:=hub.find_child("PendingTrophyCue",true,false) as Control
	expect(card!=null and card.focus_mode==Control.FOCUS_NONE and card.mouse_filter==Control.MOUSE_FILTER_IGNORE,
		"pending cue stays outside navigation")
	expect(body_text("PendingTrophySummary")==TITLE and body_text("PendingTrophyRisk")=="При гибели находка потеряется.","exact found item and conditional loss")
	expect(hub._buttons.room_lift.text.contains(LIFT_TEXT),"only directly offered safe lift promises storage")
	expect("«Веер ловушек» у Ловчего, если вынести и экипировать" in body_text("PendingTrophyPossibleRule"),"possible future rule only from the actual verified Lens")
	var breach: Dictionary=co.view().choices.filter(func(n: Dictionary)->bool:return n.id=="breach")[0]
	expect(hub._buttons.room_breach.text.ends_with(str(breach.hint)) and not hub._buttons.room_breach.text.contains(LIFT_TEXT),"continues using the actual route hint")
	for dims in [Vector2i(800,600),Vector2i(960,640)]:
		await fit(dims)
		if card!=null:expect(hub._scroll.get_global_rect().encloses(card.get_global_rect()),"whole pending cue visible "+str(dims))
	expect(digest_dir(dst)==original,"read-only presentation / layout")

func _view_controls(real: Dictionary) -> void:
	var face:=InspectOnly.new()
	hub=Desk.instantiate()
	root.add_child(hub)
	var fake:=real.duplicate(true)
	face.model=fake
	fake.choices=fake.choices.filter(func(n:Dictionary)->bool:return n.id=="breach")
	hub.bind_session(face)
	expect(not hub._buttons.has("room_lift") and body_text("PendingTrophyRisk")=="При гибели находка потеряется.","view-only absent lift: loss shown, no invented action")
	var unsafe:=real.duplicate(true)
	for n:Dictionary in unsafe.choices:
		if n.id=="lift": n.pressure="warden"
	face.model=unsafe
	hub.refresh()
	expect(hub._buttons.room_lift.text.contains("Страж разлома") and not hub._buttons.room_lift.text.contains(LIFT_TEXT),
		"view-only choice without safe lift semantics cannot promise banking")
	var multi:=real.duplicate(true)
	for previous:Dictionary in multi.owned.values():
		var id:String=previous.instance_id
		if multi.wear.has(id) or multi.loadout.equipped.values().has(previous):continue
		multi.owned.erase(id)
		multi.pending[id]=previous
		break
	face.model=multi
	hub.refresh()
	expect(multi.pending.size()==2 and body_text("PendingTrophyRisk")=="При гибели эти находки потеряются." and body_text("PendingTrophySummary").contains(" / "),
		"view-only multiple items: both names share the non-focusable cue")
	expect(body_text("PendingTrophyPossibleRule").is_empty(),"multiple finds omit the special preview")
	var no_rule:=real.duplicate(true)
	no_rule.pending[PENDING_ID].rule_ids=[]
	face.model=no_rule
	hub.refresh()
	expect(body_text("PendingTrophyPossibleRule").is_empty() and not body_text("PendingTrophyRisk").is_empty(),"same base without rule never promises the effect; risk still visible")
	for forged:Array in [["trap_fan","forged_unknown"],["trap_fan","trap_fan"],["counterpulse"]]:
		var altered:=real.duplicate(true)
		altered.pending[PENDING_ID].rule_ids=forged.duplicate()
		face.model=altered
		hub.refresh()
		expect(body_text("PendingTrophyPossibleRule").is_empty(),"unknown, duplicate or wrong raw rule never promises the effect")
	var forged_roll:=real.duplicate(true)
	var forged_item:Dictionary=forged_roll.pending[PENDING_ID]
	forged_item.explicit_rolls[0].value=999
	face.model=forged_roll
	hub.refresh()
	expect(body_text("PendingTrophyPossibleRule").is_empty(),"a noncanonical claimed item with the known rule cannot promise activation")
	for bucket:String in ["owned","wear","equipped"]:
		var conflict:=real.duplicate(true)
		var item:Dictionary=conflict.pending[PENDING_ID]
		if bucket=="equipped": conflict.loadout.equipped.relic_2=item
		else: conflict[bucket][PENDING_ID]=item
		face.model=conflict
		hub.refresh()
		expect(body_text("PendingTrophyRisk").is_empty() and not hub._buttons.room_lift.text.contains(LIFT_TEXT),
			"view-only contradictory protected item is not claimed lost: "+bucket)
	hub.free()

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.dir_exists_absolute(args[1]) \
			or args[0]!=args[0].simplify_path() or args[1]!=args[1].simplify_path() \
			or args[1]==args[0] or args[1].begins_with(args[0]+"/") \
			or not DirAccess.get_files_at(args[1]).is_empty() or not DirAccess.get_directories_at(args[1]).is_empty():
		quit(2)
		return
	var source_gate:=args[0].path_join("gate")
	var source_beacon:=args[0].path_join("beacon")
	var saved_gate:=digest_dir(source_gate)
	var saved_beacon:=digest_dir(source_beacon)
	var lift:=args[1].path_join("lift")
	var later:=args[1].path_join("continue")
	var no_loot:=args[1].path_join("beacon")
	if saved_gate.get("000009.tip")!=EXPECTED_TIP or saved_beacon.is_empty() \
			or not clone(source_gate,lift) or not clone(source_gate,later) or not clone(source_beacon,no_loot) or not show_gate(lift):
		printerr("No exact ordinary Gate pending Angle Lens prefix.")
		quit(1)
		return
	var original:=digest_dir(lift)
	var real:=co.view()
	var id: String=PENDING_ID
	await _refreshed_pending(lift)
	hub._buttons.room_breach.grab_focus()
	key(KEY_DOWN)
	expect(focus_id()=="room_lift","existing keyboard focus ring")
	key(KEY_ENTER)
	expect(focus_id()=="cancel","same existing confirmation opens on keyboard")
	pad(JOY_BUTTON_B)
	expect(focus_id()=="room_lift" and digest_dir(lift)==original,"pad Back restores Lift focus without a write")
	pad(JOY_BUTTON_A)
	var confirm:Button=hub._buttons.get("accept")
	if confirm==null:
		quit(1)
		return
	confirm.grab_focus()
	pad(JOY_BUTTON_A)
	expect(co.view().get("outcome")=="evacuated" and co.view().owned.has(id) and co.view().pending.is_empty(),
		"the ordinary lift stores exactly the displayed item after confirmation")
	hub.free()
	if not show_gate(later):
		quit(1)
		return
	hub._buttons.room_breach.grab_focus()
	pad(JOY_BUTTON_A)
	expect(co.view().phase=="battle" and co.view().node=="breach" and co.view().pending.has(id)
		and not co.view().owned.has(id) and not co.view().battle_resumable,"continuing enters but neither banks item nor opens a fight")
	hub.free()
	var earlier:=Co.new()
	var initial:=earlier.open_session(no_loot,CatalogResource.copy_v1(),"local_player",[])
	if not initial.get("ok",false) or initial.node!="beacon" or not initial.pending.is_empty():
		quit(1)
		return
	hub=Desk.instantiate()
	root.add_child(hub)
	hub.bind_session(earlier)
	expect(body_text("PendingTrophySummary").is_empty() and not hub._buttons.room_lift.text.contains(LIFT_TEXT)
		and earlier.view().owned.size()==2,"actual Beacon-only case: old inventory is not unsecured")
	hub.free()
	_view_controls(real)
	expect(digest_dir(source_gate)==saved_gate and digest_dir(source_beacon)==saved_beacon,"retained sources unchanged")
	print("HUB PENDING CUE: ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
