extends SceneTree
const Co = preload("res://core/expedition/coordinator.gd")
const C = preload("res://core/combat/fixture_combat.gd")
const Catalog = preload("res://core/items/item_resource.gd")
const Items = preload("res://core/items/items.gd")
const Auth = preload("res://core/expedition/authority.gd")
const Store = preload("res://core/meta/checkpoint_store.gd")
var checks := 0
var fails := 0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		fails+=1
		printerr("FAIL ",label)

func shape(v:Dictionary) -> bool:
	return v.get("ok",false)

func enter(v:Dictionary,id:String) -> Dictionary:
	return {"kind":"enter","from":v.node,"to":id,"run_id":v.run_id}

func inputs(origin:String,context:String,win:bool,rule_ids:Array=[],threat:int=0) -> Array:
	var s:=C.initial_state(origin,context,threat,rule_ids)
	var arr:=[]
	while s.outcome=="running":
		var t:int=s.tick+1
		var act:=0
		var zone:=C.hazard(s)
		if win:
			if s.phase=="warning" and t==zone.from_tick: act=C.GUARD
			elif t<s.riposte_until and (context!="quarry_boss" or s.phase!="active"): act=C.LIGHT
		var ax := 1
		var ay := 0
		if context=="quarry_boss":
			# Select the closest of the eight legal aim directions, as the
			# actual adapter does. A narrow pulse cannot rely on naive sign.
			var dx: int = s.enemy_x-s.x
			var dy: int = s.enemy_y-s.y
			var magnitude := maxi(absi(dx),absi(dy))
			ax = signi(dx) if absi(dx)*10000 > magnitude*4142 else 0
			ay = signi(dy) if absi(dy)*10000 > magnitude*4142 else 0
		var f:={"tick":t,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1 if ax==0 and ay==0 else ax,"aim_y":ay,"action_bits":act}
		var r:=C.step(s,f)
		if not r.ok: return []
		arr.append(f)
		s=r.state
	check(s.outcome==("victory" if win else "death"),"generated true terminal")
	return arr

func battle(v:Dictionary,win:bool) -> Dictionary:
	return {"kind":"battle","node":v.node,"run_id":v.run_id,"challenge":v.challenge,
		"frames":inputs(v.archetype,v.encounter,win,v.ticket.get("combat_rules",{}).get("ids",[]),v.ticket.get("threat",0))}

func write_test_file(path: String, bytes: PackedByteArray):
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()

func bad_tip_cases(root: String, catalog: Dictionary, tip_path: String):
	var bytes:=FileAccess.get_file_as_bytes(tip_path)
	var prior:=FileAccess.get_file_as_bytes(root.path_join("000003.tip"))
	write_test_file(tip_path,prior)
	var bad:=Co.new().open_session(root,catalog,"scout")
	check(not bad.ok and bad.error=="route_tip_diverged","well-formed but stale marker fails closed")
	var marker:Dictionary=bytes_to_var(bytes)
	marker.data.heads[0]="buggy_projection_head"
	marker.digest=Auth.digest(marker.data)
	write_test_file(tip_path,var_to_bytes(marker))
	bad=Co.new().open_session(root,catalog,"scout")
	check(not bad.ok and bad.error=="route_tip_diverged","correct checksum but false expected Meta head")
	write_test_file(tip_path,bytes+PackedByteArray([255]))
	bad=Co.new().open_session(root,catalog,"scout")
	check(not bad.ok and bad.error=="route_tip_diverged","trailing corrupted bytes in otherwise valid tip")
	write_test_file(tip_path,bytes)
	var aside:=root+".tip-quarantine"
	check(DirAccess.rename_absolute(tip_path,aside)==OK,"prepare lost interior tip")
	bad=Co.new().open_session(root,catalog,"scout")
	check(not bad.ok and bad.error=="route_tip_gap","missing interior tip fails closed")
	check(DirAccess.rename_absolute(aside,tip_path)==OK,"restore isolated fixture tip")
	var tips:=DirAccess.get_files_at(root)
	var latest:=""
	for name in tips:
		if name.ends_with(".tip") and name>latest: latest=name
	var last:=root.path_join(latest)
	check(DirAccess.rename_absolute(last,aside)==OK,"prepare missing final tip after completed Meta")
	bad=Co.new().open_session(root,catalog,"scout")
	check(not bad.ok and bad.error=="unmarked_event_projection_mismatch","cannot repair unmarked intent against already-advanced Meta")
	check(DirAccess.rename_absolute(aside,last)==OK,"restore final test tip")

func route_fingerprints(root: String) -> Dictionary:
	var fingerprints := {}
	for name in DirAccess.get_files_at(root):
		fingerprints[name] = FileAccess.get_sha256(root.path_join(name))
	for name in DirAccess.get_files_at(root.path_join("ledger")):
		var rel := "ledger/"+name
		fingerprints[rel] = FileAccess.get_sha256(root.path_join(rel))
	return fingerprints

func scenario(root:String, catalog:Dictionary, target:String, start_item:Dictionary, legacy:bool=false):
	var co=Co.new()
	var opened:Dictionary=co.open_session(root,catalog,"scout",[start_item])
	check(shape(opened),"open "+str(opened.get("error","")))
	if not shape(opened): return
	var run_id:="route_"+target
	var launch:={"kind":"launch","run_id":run_id,"seed":59,"archetype":"counter","selection":{"relic_1":start_item.instance_id},"insured":""}
	var attempted:=launch.duplicate()
	attempted.boss_rules=Auth.BOSS_RULES
	var rejected:Dictionary=co.dispatch(attempted)
	check(not rejected.ok and rejected.error=="unexpected_boss_rules","client cannot set authority stamp")
	attempted.boss_rules=true
	check(not co.dispatch(attempted).ok,"typed external rules field rejected")
	# Private _locked path reproduces the pre-upgrade launch command/journal
	# representation without granting the live interface a downgrade option.
	var v:Dictionary=co._locked(launch,false) if legacy else co.dispatch(launch)
	check(shape(v) and v.phase=="choose" and v.choices.size()==2,"launch")
	if not shape(v): return
	var launch_file:=root.path_join("000001.event")
	var saved_launch:=bytes_to_var(FileAccess.get_file_as_bytes(launch_file)) as Dictionary
	check(saved_launch.data.command.get("boss_rules","")==("" if legacy else Auth.BOSS_RULES),"only new live launch persists stamp with its immutable intent")
	var before_retry:=route_fingerprints(root)
	check(co.dispatch(launch).retry and route_fingerprints(root)==before_retry,"original launch retry creates no new records")
	check(not co.dispatch(enter(v,"breach")).ok and not co.dispatch(enter(v,"lift")).ok,"boss and cash-out not initially reachable")
	var first:Dictionary=enter(v,v.choices[0].id)
	v=co.dispatch(first)
	check(shape(v) and v.phase=="battle" and v.encounter=="fixture","enter real fixture")
	if not shape(v): return
	if target=="evacuated":
		# Last accepted route edge has NO Meta effect. A truncated prefix must still be refused.
		var event_path:=root.path_join("000002.event")
		var quarantine:=root+".tip-fixture"
		check(DirAccess.rename_absolute(event_path,quarantine)==OK,"prepare truncated tail")
		var truncated:=Co.new().open_session(root,catalog,"scout")
		check(not truncated.ok and truncated.error=="route_head_incomplete","reject missing route-only tail")
		check(DirAccess.rename_absolute(quarantine,event_path)==OK,"restore isolated fixture")
	var f:=battle(v,true)
	var forg:=f.duplicate(true)
	forg.erase("frames")
	forg["won"]=true
	check(not co.dispatch(forg).ok,"no result bool")
	forg=f.duplicate(true)
	forg.frames.pop_back()
	check(not co.dispatch(forg).ok,"running suffix not a win")
	forg=f.duplicate(true)
	forg.frames.remove_at(7)
	check(not co.dispatch(forg).ok,"interior frame gap")
	forg=f.duplicate(true)
	forg.challenge="other_seed_digest"
	check(not co.dispatch(forg).ok,"wrong node/seed-bound challenge")
	forg=f.duplicate(true)
	forg.run_id="other_run"
	check(not co.dispatch(forg).ok,"wrong run")
	forg=f.duplicate(true)
	forg.node="gate"
	check(not co.dispatch(forg).ok,"wrong arena")
	check(not co.dispatch(enter(v,"beacon")).ok,"cannot advance before replay")
	v=co.dispatch(f)
	check(shape(v) and v.phase=="choose" and v.choices[0].id=="beacon","true win unlocks only waypoint")
	if not shape(v): return
	var old:=v.duplicate(true)
	v=co.dispatch(f)
	check(v.retry and v.owned==old.owned and v.pending==old.pending,"battle response retry no duplicate")
	v=co.dispatch(enter(v,"beacon"))
	check(shape(v) and v.phase=="offer" and v.offers.size()==2 and v.offers[0].base_id!=v.offers[1].base_id,"two real bases at beacon")
	if not shape(v): return
	var secure:={"kind":"secure","run_id":run_id,"node":"beacon","choice":v.offers[0].instance_id}
	var other:=secure.duplicate()
	other.choice=v.offers[1].instance_id
	var wrong:=secure.duplicate()
	wrong.choice="invented"
	check(not co.dispatch(wrong).ok,"unknown choice")
	co._stop_after_event_for_test=true
	check(not co.dispatch(secure).ok and not co.view().ok,"crash seam: no published success")
	var restart=Co.new()
	v=restart.open_session(root,catalog,"scout")
	check(shape(v) and v.phase=="choose" and v.owned.has(secure.choice) and not v.owned.has(other.choice),"reopen verifies replay and finishes missing Meta operation")
	if not shape(v): return
	co=restart
	var retry:Dictionary=co.dispatch(secure)
	check(retry.ok and retry.retry and retry.owned==v.owned and not co.dispatch(other).ok,"exactly one alternative retained")
	if target=="evacuated":
		var quit_cmd:=enter(v,"lift")
		v=co.dispatch(quit_cmd)
		check(shape(v) and v.outcome==target and v.contract_wins.is_empty() and co.dispatch(quit_cmd).retry,"early evac not a contract win")
	else:
		v=co.dispatch(enter(v,"gate"))
		check(shape(v) and v.encounter=="quarry_elite","distinct elite combat context")
		if not shape(v): return
		v=co.dispatch(battle(v,true))
		check(shape(v) and v.pending.size()==1,"elite pending reward")
		if not shape(v): return
		var elite_drop:String=v.pending.keys()[0]
		v=co.dispatch(enter(v,"breach"))
		check(shape(v) and v.encounter==("quarry_elite" if legacy else "quarry_boss"),"server selects boss context pinned at launch")
		if not shape(v): return
		if not legacy:
			var short_boss := {"kind":"battle","node":v.node,"run_id":v.run_id,"challenge":v.challenge,
				"frames":inputs(v.archetype,"quarry_elite",true)}
			check(not co.dispatch(short_boss).ok,"old elite replay cannot falsely complete current boss")
			var unchanged := v.duplicate(true)
			unchanged.erase("retry")
			check(co.view()==unchanged,"failed weaker-model replay does not advance route or items")
		var end:=battle(v,target=="boss_victory")
		if target=="boss_victory":
			co._stop_mid_boss_for_test=true
			var partial:Dictionary=co.dispatch(end)
			check(not partial.ok and not co.view().ok,"partial boss projection no confirmed success")
			var mid:=Store.load(root.path_join("ledger"))
			check(mid.ok and mid.run.payload.stage=="beyond_landmark" and mid.run.payload.pending.size()==2,"boss drop recorded; settlement still pending")
			co=Co.new()
			v=co.open_session(root,catalog,"scout")
		else:
			v=co.dispatch(end)
		check(shape(v) and v.phase=="finished" and v.outcome==target and v.pending.is_empty() and v.owned.has(secure.choice),"verified distinct terminal")
		if not shape(v): return
		if target=="boss_victory":
			check(v.owned.has(elite_drop) and v.contract_wins.get(run_id)=="close_sluice" and v.receipts.size()==2,"boss grants pending and achievement")
		else:
			check(not v.owned.has(elite_drop) and not v.contract_wins.has(run_id) and v.wear.has(start_item.instance_id),"death loses actual pending item, wears relic, no contract")
		check(co.dispatch(end).retry,"terminal retry")
	var before_reopen:=route_fingerprints(root)
	var fresh=Co.new()
	var after:Dictionary=fresh.open_session(root,catalog,"scout")
	check(route_fingerprints(root)==before_reopen,"reopen leaves existing route and Meta bytes unchanged")
	var db:=Store.load(root.path_join("ledger"))
	check(shape(after) and after.outcome==target and after.contract_wins==v.contract_wins and db.ok and db.profile.payload.owned==v.owned,"real Store load and replay agree after restart")
	if target=="boss_victory" and not legacy:
		bad_tip_cases(root,catalog,root.path_join("000004.tip"))
		var unlink:=DirAccess.open(root)
		check(unlink.rename("000002.event","gap_test")==OK,"prepare gap fixture")
		var broken:=Co.new().open_session(root,catalog,"scout")
		check(not broken.ok,"incomplete route history fails closed")

func _initialize():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		printerr("pass empty, private, temporary directory after --")
		quit(2)
		return
	var root:=args[0]
	var raw:=Catalog.copy_v1()
	var starter:=Items.roll(raw,2,"owned","echo_seal","source").item as Dictionary
	for target in ["evacuated","dead","boss_victory","legacy_boss_victory"]:
		var dir:=root.path_join(target)
		if DirAccess.make_dir_absolute(dir)!=OK:
			printerr("expected a new private directory")
			quit(2)
			return
		scenario(dir,raw,"boss_victory" if target=="legacy_boss_victory" else target,starter,target=="legacy_boss_victory")
	print("EXPEDITION AUTHORITY: %d checks, %d failures" % [checks,fails])
	quit(1 if fails else 0)
