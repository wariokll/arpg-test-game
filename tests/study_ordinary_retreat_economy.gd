extends SceneTree
## Stock Host, desk, per-tick tape and reducer in fresh disposable directories.
const Main := preload("res://main.tscn")
const Co := preload("res://core/expedition/coordinator.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const Store := preload("res://core/meta/checkpoint_store.gd")
const Items := preload("res://core/items/items.gd")
const Catalog := preload("res://core/items/item_resource.gd")
const Cases := [["route_dead",59],["route_boss_victory",59],
	["economy_open_1",59],["economy_open_2",26],["economy_open_3",2],["economy_open_4",7]]
const Forks := ["empty_lift","gate_lift","boss_death","boss_win"]
const Player := "local_player"
var raw := Catalog.copy_v1()
var old_item := {}
var host: Node
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_main")

func chk(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ordinary retreat: ",label)
	return ok

func start_host(path: String) -> bool:
	stop_host()
	host = Main.instantiate()
	host.data_dir_override = path
	root.add_child(host)
	await process_frame
	return chk(is_instance_valid(host.desk) and host.session.view().ok,"stock Host opens "+path.get_file())

func stop_host() -> void:
	if is_instance_valid(host):
		root.remove_child(host)
		host.free()
		host=null

func push(id: String) -> bool:
	var b: Button = host.desk._buttons.get(id)
	if not chk(is_instance_valid(b) and not b.disabled and host.desk.visible,"enabled stock control: "+id):
		return false
	b.pressed.emit()
	return true

func input_key(duel: Control, code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=down
	duel.route_event(e)

func fight(expected: String, win: bool) -> Dictionary:
	if not push("fight"): return {}
	var duel: Control = host.active_duel
	if not chk(is_instance_valid(duel) and host.session.view().encounter==expected,"actual arena "+expected):
		return {}
	duel.set_physics_process(false)
	await process_frame
	await process_frame
	var ticks := 0
	while is_instance_valid(host.active_duel) and ticks < 800:
		var s: Dictionary=duel.snapshot
		var z:=C.hazard(s)
		input_key(duel,KEY_Q,win and s.phase=="warning" and s.tick+1==z.from_tick)
		var mouse:=InputEventMouseButton.new()
		mouse.button_index=MOUSE_BUTTON_LEFT
		mouse.pressed=win and s.tick+1<s.riposte_until and (expected!="quarry_boss" or s.phase!="active")
		mouse.position=duel.arena.get_global_transform_with_canvas()*duel.arena.screen_point(Vector2(s.enemy_x,s.enemy_y))
		duel.route_event(mouse)
		if not chk(duel.advance_seconds(1.0/C.HZ)==1,"one actual accepted input tick"): return {}
		ticks+=1
	var terminal: Dictionary=host.last_submission
	var target: String="victory" if win else "death"
	if not chk(ticks<800 and terminal.get("ok",false) and terminal.get("last_battle")==target,
			"stock Host accepts actual "+expected+" "+target): return {}
	return {"ticks":ticks,"outcome":target}

func fingerprints(path: String) -> Dictionary:
	var out:={}
	for file in DirAccess.get_files_at(path):
		out[file]=FileAccess.get_sha256(path.path_join(file))
	for dir in DirAccess.get_directories_at(path):
		var inside:=fingerprints(path.path_join(dir))
		for name in inside:
			out[dir+"/"+name]=inside[name]
	return out

func copy_tree(source: String, target: String) -> bool:
	var d:=DirAccess.open(source)
	if d==null or DirAccess.make_dir_absolute(target)!=OK: return false
	for f in d.get_files():
		if d.is_link(f) or DirAccess.copy_absolute(source.path_join(f),target.path_join(f))!=OK: return false
	for name in d.get_directories():
		if d.is_link(name) or not copy_tree(source.path_join(name),target.path_join(name)): return false
	return true

func journal_commands(path: String) -> Array:
	var result := []
	for f in DirAccess.get_files_at(path):
		if f.ends_with(".event"):
			result.append(bytes_to_var(FileAccess.get_file_as_bytes(path.path_join(f))).data.command)
	return result

func cap_slots(owned: Dictionary) -> Dictionary:
	var found:={"counterpulse":[],"trap_fan":[],"main_hand":[]}
	for item in owned.values():
		if item.base_id=="trail_staff":
			found.main_hand.append(item.instance_id)
		for rule in item.rule_ids:
			if found.has(rule): found[rule].append(item.instance_id)
	return found

func view_economy(path: String, co: RefCounted) -> Dictionary:
	var v: Dictionary=co.view()
	var pair:=Store.load(path.path_join("ledger"))
	if not chk(v.ok and pair.ok,"stock journal and ledger read"): return {}
	var p: Dictionary=pair.profile.payload
	var r: Dictionary=pair.run.payload
	if not chk(v.owned==p.owned and v.pending==r.pending and v.wear==p.wear and p.runs.has(v.run_id),"stock journal/ledger heads agree"):
		return {}
	return {"owned":v.owned.keys(),"pending":v.pending.keys(),"owned_bases":v.owned.values().map(func(i): return i.base_id),
		"pending_bases":v.pending.values().map(func(i): return i.base_id),
		"state":v.phase,"node":v.node,"outcome":v.outcome,"knowledge":p.knowledge,
		"readiness":cap_slots(v.owned),"repair_charges":p.repair_charges,"wear":v.wear,
		"contracts":v.contract_wins,"run_seen":r.seen.keys(),"heads":pair.head,"receipts":v.receipts,
		"revisions":[pair.profile.revision,pair.run.revision]}

func manifest(dat: Dictionary) -> String:
	return Co.A.digest(dat)

func save_json(path: String, data: Dictionary) -> bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null: return false
	f.store_string(JSON.stringify(data,"  ",true,true)+"\n")
	f.close()
	return true

func lift() -> bool:
	if not push("room_lift"): return false
	if not chk(not host.desk._confirm.is_empty() and host.session.view().phase=="choose",
			"lift first asks confirmation without ending run"):
		return false
	return push("accept") and chk(host.session.view().get("outcome")=="evacuated" and not is_instance_valid(host.active_duel),
		"actual lift has no further combat")

func next_probe(source: String, target: String, sample: Dictionary, capability: String, expected: bool) -> Dictionary:
	if not chk(copy_tree(source,target),"fresh independent continuation probe"): return {}
	if not await start_host(target): return {}
	var role := "trapper" if capability=="trap_fan" else "counter"
	var slot := "main_hand" if capability=="main_hand" else "relic_1"
	var cmd:={"kind":"launch","run_id":"probe_next","seed":137,"archetype":role,
		"selection":{slot:sample.instance_id},"insured":""}
	var bytes_before:=fingerprints(target)
	var old: Array=journal_commands(target)
	var opened: Dictionary=host.session.dispatch(cmd)
	if not expected:
		chk(not opened.ok and opened.get("error")=="unowned_item" and bytes_before==fingerprints(target),
			"exact prior drop cannot launch from unowned pocket/death")
		return {"ok":false,"error":opened.get("error","")}
	if not chk(opened.ok and opened.loadout.equipped.get(slot,{}).get("instance_id")==sample.instance_id,
			"next ordinary launch really admits exact authenticated secured item"):
		return {}
	host.desk.refresh()
	if not push("room_"+opened.choices[0].id): return {}
	var next: Dictionary=host.session.view()
	var actual_ids: Array=next.ticket.get("combat_rules",{}).get("ids",[])
	var wanted: Array=[] if capability=="main_hand" else [capability]
	chk(actual_ids==wanted,"actual next ticket activates capability, not ID ownership alone")
	var pure_geometry := ""
	if capability=="trap_fan":
		# Same admitted stock ticket, actual live input for exactly one proof tick.
		# This is not a new protected run, new reward, or a full next fight.
		if not push("fight"): return {}
		var duel: Control=host.active_duel
		if not chk(is_instance_valid(duel),"next stock trapper arena"): return {}
		duel.set_physics_process(false)
		await process_frame
		input_key(duel,KEY_E,true)
		var advanced: int=duel.advance_seconds(1.0/C.HZ)
		pure_geometry=str(C.mine_geometry(duel.snapshot).get("shape",""))
		chk(advanced==1 and pure_geometry=="fan","actual next input creates a fan")
		# No payout or game closure was attempted in this probe.
		stop_host()
		if not await start_host(target): return {}
	next=host.session.view()
	var after_open:=fingerprints(target)
	var old_battle: Dictionary=old.filter(func(c): return c.kind=="battle" and c.node=="gate")[0]
	var retry: Dictionary=host.session.dispatch(old_battle)
	chk(retry.get("retry",false) and retry.run_id=="probe_next" and retry.pending.is_empty()
		and after_open==fingerprints(target),"historical accepted elite replay does not grant old loot in next sortie")
	var altered:=old_battle.duplicate(true)
	altered.run_id="probe_next"
	var reject: Dictionary=host.session.dispatch(altered)
	chk(not reject.ok and reject.get("error")=="wrong_challenge" and after_open==fingerprints(target),
		"old elite replay relabelled to current run refuses exact stale challenge")
	return {"ok":true,"rating":opened.loadout.rating,"slot":slot,"active_rules":actual_ids,"mine_geometry":pure_geometry}

func route_labels() -> Array:
	var result := []
	for child in host.desk._list.get_children():
		if child is Label or child is Button:
			result.append(child.text)
	return result

func repeat_early(source: String, path: String, prior: String) -> bool:
	if not chk(copy_tree(source,path),"copy accepted early profile for ordinary repeat"): return false
	if not await start_host(path): return false
	var source_bytes:=fingerprints(source)
	var first: Dictionary=host.session.dispatch({"kind":"launch","run_id":"fixed_second_early","seed":137,
		"archetype":"counter","selection":{"relic_1":old_item.instance_id},"insured":""})
	if not chk(first.ok and first.pending.is_empty() and first.owned.size()==2 and first.owned.has(prior),
			"new distinct expedition starts with prior banked beacon item once, no pending carryover"): return false
	host.desk.refresh()
	if not push("room_"+first.choices[0].id): return false
	var approach:=await fight("fixture",true)
	if approach.is_empty() or not push("room_beacon"): return false
	var offers: Array=host.session.view().offers
	if not chk(offers.size()==2 and not first.owned.has(offers[0].instance_id) and not first.owned.has(offers[1].instance_id)
			and offers[0].run_id!=first.owned[prior].run_id,"new expedition rolls fresh items, not the old reward"): return false
	if not push("item_"+offers[0].instance_id) or not push("accept") or not lift(): return false
	var final:=view_economy(path,host.session)
	chk(final.owned.size()==3 and prior in final.owned and offers[0].instance_id in final.owned and final.repair_charges==1
		and final.contracts.is_empty() and final.pending.is_empty() and fingerprints(source)==source_bytes,
		"real separate early route does award another fresh item without granting repair resources")
	final["approach_ticks"]=approach.ticks
	final["old_beacon_id"]=prior
	final["new_beacon_id"]=offers[0].instance_id
	final["new_beacon_base"]=offers[0].base_id
	stop_host()
	return chk(save_json(path.get_base_dir().path_join("fresh-early-repeat.json"),final),"retain repeat evidence")

func run_case(path: String, id: String, seed_value: int) -> bool:
	if not chk(DirAccess.make_dir_absolute(path)==OK,"new case directory"): return false
	var beacon:=path.path_join("beacon")
	if not chk(DirAccess.make_dir_absolute(beacon)==OK,"new private profile"): return false
	var start:=Co.new()
	if not chk(start.open_session(beacon,raw,Player,[old_item]).ok,"preexisting neutral case equipment via ordinary genesis"):
		return false
	if not await start_host(beacon): return false
	var launch: Dictionary={"kind":"launch","run_id":id,"seed":seed_value,"archetype":"counter",
		"selection":{"relic_1":old_item.instance_id},"insured":""}
	var first: Dictionary=host.session.dispatch(launch)
	if not chk(first.ok and first.node=="landing" and first.pending.is_empty(),"exact predeclared engineering launch"): return false
	host.desk.refresh()
	var no_lift: Dictionary=host.session.dispatch({"kind":"enter","from":"landing","to":"lift","run_id":id})
	chk(not no_lift.ok and no_lift.get("error")=="illegal_edge" and not host.desk._buttons.has("room_lift"),
		"no early lift at landing")
	if not push("room_"+first.choices[0].id): return false
	var approach:=await fight("fixture",true)
	if approach.is_empty(): return false
	var ingress: Dictionary=host.session.view()
	var ingress_econ:=view_economy(beacon,host.session)
	chk(ingress.pending.is_empty() and ingress.owned.size()==1 and not host.desk._buttons.has("room_lift")
		and ingress.choices.size()==1 and ingress.choices[0].id=="beacon","empty ingress victory only leads to beacon")
	if not push("room_beacon"): return false
	var offers: Array=host.session.view().offers
	if not chk(offers.size()==2,"real generated beacon offers"): return false
	var choice: Dictionary=offers[0]
	for o in offers:
		if not o.rule_ids.has("counterpulse"):
			choice=o
			break
	if not push("item_"+choice.instance_id) or not push("accept"): return false
	var empty_view:=view_economy(beacon,host.session)
	var empty_labels:=route_labels()
	if not chk(empty_view.pending.is_empty() and empty_view.owned.size()==2 and choice.instance_id in empty_view.owned,
			"beacon immediately secures one fixed item, leaving the pocket empty"): return false
	stop_host()
	var prefix:=fingerprints(beacon)
	for f in ["empty_lift","gate"]:
		var to:=path.path_join(f)
		if not chk(copy_tree(beacon,to) and fingerprints(to)==prefix,"exact same beacon case bytes "+f): return false
	var gate:=path.path_join("gate")
	if not await start_host(gate): return false
	if not push("room_gate"): return false
	var elite:=await fight("quarry_elite",true)
	if elite.is_empty(): return false
	var gate_v: Dictionary=host.session.view()
	if not chk(gate_v.pending.size()==1 and gate_v.owned.size()==2 and not gate_v.owned.has(gate_v.pending.keys()[0]),
			"genuine elite creates exactly one unsecured item not in collection"): return false
	var item: Dictionary=gate_v.pending.values()[0]
	var gate_econ:=view_economy(gate,host.session)
	var pending_labels:=route_labels()
	chk(gate_econ.readiness==empty_view.readiness,"pending reward does not create permanent capability yet")
	var cap:=""
	if item.base_id=="trail_staff" and empty_view.readiness.main_hand.is_empty():
		cap="main_hand"
	for rule in item.rule_ids:
		if empty_view.readiness[rule].is_empty(): cap=rule
	stop_host()
	var gate_prefix:=fingerprints(gate)
	for f in ["gate_lift","boss_death","boss_win"]:
		var to:=path.path_join(f)
		if not chk(copy_tree(gate,to) and fingerprints(to)==gate_prefix,"exact same post-elite case bytes "+f): return false
	var out:={"id":id,"seed":seed_value,"approach_ticks":approach.ticks,"elite_ticks":elite.ticks,
		"ingress_empty":ingress_econ,"pocket_empty":empty_view,"pocket_pending":gate_econ,
		 "beacon_item":choice,"pending_item":item,"new_capability":cap,"forks":{},
		"desk_labels":{"empty":empty_labels,"pending":pending_labels},
		"beacon_prefix_sha256":manifest(prefix),"gate_prefix_sha256":manifest(gate_prefix)}
	for f in Forks:
		var where:=path.path_join(f)
		if not await start_host(where): return false
		var battle_ticks:=0
		if f in ["empty_lift","gate_lift"]:
			if not lift(): return false
		else:
			if not push("room_breach"): return false
			var result:=await fight("quarry_boss",f=="boss_win")
			if result.is_empty(): return false
			battle_ticks=result.ticks
		var final:=view_economy(where,host.session)
		var commands:=journal_commands(where)
		var last: Dictionary=commands[-1]
		var hash_before:=fingerprints(where)
		var retry: Dictionary=host.session.dispatch(last)
		chk(retry.get("retry",false) and fingerprints(where)==hash_before,
			"exact terminal retry no additional event, receipt, award or wear "+f)
		var spoof: Dictionary={"kind":"found","item":item,"run_id":id}
		var refused: Dictionary=host.session.dispatch(spoof)
		chk(not refused.ok and refused.get("error")=="unknown_command" and fingerprints(where)==hash_before,
			"no public resubmission of old drop "+f)
		var expected_owns: bool=f in ["gate_lift","boss_win"]
		chk((item.instance_id in final.owned)==expected_owns and final.pending.is_empty() and choice.instance_id in final.owned
			and old_item.instance_id in final.owned and final.repair_charges==1 and final.knowledge.first_landmark,
			"ownership, pending, known beacon and repair scale "+f)
		chk(final.owned.size()=={"empty_lift":2,"gate_lift":3,"boss_death":2,"boss_win":4}[f]
			and final.contracts.size()==int(f=="boss_win") and final.wear.size()==int(f=="boss_death"),
			"distinct counted ownership / contract / wear "+f)
		var settlement: Dictionary=final.receipts[-1].outcome
		if f=="boss_death":
			chk(settlement.lost==[item.instance_id] and settlement.secured_now.is_empty() and settlement.wear==final.wear[old_item.instance_id]
				and settlement.wear.to==settlement.wear.from-1,"actual death erases precisely pending item, one deployed-affix wear")
		elif f=="gate_lift":
			chk(settlement.secured_now==[item.instance_id] and settlement.lost.is_empty() and settlement.wear.is_empty(),
				"lift actually banks one pending item without another reward")
		elif f=="empty_lift":
			chk(settlement.secured_now.is_empty() and settlement.wear.is_empty(),"empty lift does not award anything")
		else:
			var boss_id: String=final.receipts[0].outcome.pending
			chk(final.receipts.size()==2 and settlement.secured_now.has(boss_id) and settlement.secured_now.has(item.instance_id)
				and settlement.secured_now.size()==2 and boss_id!=item.instance_id,"boss grants one distinct new item; then banks both")
		final["additional_ticks_at_fork"]=((0 if f=="empty_lift" else elite.ticks)+battle_ticks)
		final["additional_ticks_from_final_choice"]=battle_ticks
		final["terminal_journal_sha256"]=manifest(hash_before)
		final["route_events"]=commands.size()
		out.forks[f]=final
		stop_host()
		# Bare duplicates/own variants are retained as negatives, not called valuable.
		if not cap.is_empty():
			var observed:=await next_probe(where,path.path_join("probe_"+f),item,cap,expected_owns)
			if not chk(observed.get("ok",false)==expected_owns,"observed actual next-use feasibility "+f): return false
			out.forks[f]["probe"]=observed
			stop_host()
	if id=="route_dead" and not await repeat_early(path.path_join("empty_lift"),path.path_join("fresh_early_repeat"),choice.instance_id):
		return false
	chk(fingerprints(beacon)==prefix and fingerprints(gate)==gate_prefix,"common fork sources remain byte exact")
	chk(save_json(path.path_join("comparison.json"),out),"retain measured tuple")
	print("ORDINARY RETREAT ",id," seed=",seed_value," pending=",item.base_id," capability=",cap,
		" ticks=",approach.ticks,"/",elite.ticks,"/",out.forks.boss_death.additional_ticks_from_final_choice,
		"/",out.forks.boss_win.additional_ticks_from_final_choice)
	return true

func cold(base: String) -> void:
	for case_data in Cases:
		var path:=base.path_join(case_data[0])
		var report: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path.path_join("comparison.json")))
		for f in Forks:
			var where:=path.path_join(f)
			var before:=fingerprints(where)
			var s:=Co.new()
			var opened: Dictionary=s.open_session(where,raw,Player)
			if not chk(opened.ok,"new process cold open "+case_data[0]+"/"+f): continue
			var actual:=view_economy(where,s)
			chk(actual.heads==report.forks[f].heads and actual.outcome==report.forks[f].outcome
				and actual.pending==report.forks[f].pending and actual.owned==report.forks[f].owned
				and manifest(before)==report.forks[f].terminal_journal_sha256 and fingerprints(where)==before,
				"separate process verifies exact authority heads/outcomes/unchanged bytes")
	var loop_path:=base.path_join("route_dead/fresh_early_repeat")
	var loop: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(base.path_join("route_dead/fresh-early-repeat.json")))
	var loop_co:=Co.new()
	var old_bytes:=fingerprints(loop_path)
	if chk(loop_co.open_session(loop_path,raw,Player).ok,"cold opens independent actual repeated sortie"):
		var fresh:=view_economy(loop_path,loop_co)
		chk(fresh.heads==loop.heads and fresh.repair_charges==1 and loop.old_beacon_id in fresh.owned
			and loop.new_beacon_id in fresh.owned and fingerprints(loop_path)==old_bytes,"cold confirms new award without duplicate or repair gain")

func _main() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or args[0] not in ["record","cold"] or not args[1].is_absolute_path() or not DirAccess.dir_exists_absolute(args[1]):
		quit(2)
		return
	root.size=Vector2i(960,640)
	if args[0]=="record":
		if not DirAccess.get_files_at(args[1]).is_empty() or not DirAccess.get_directories_at(args[1]).is_empty():
			quit(2)
			return
		old_item=Items.roll(raw,2,"old_neutral","wayfarer_token","open_fixture").item
		for case_data in Cases:
			if not await run_case(args[1].path_join(case_data[0]),case_data[0],case_data[1]):
				break
		stop_host()
	else:
		cold(args[1])
	print("ORDINARY RETREAT ",args[0]," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
