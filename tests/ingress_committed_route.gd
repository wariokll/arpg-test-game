extends SceneTree
const Ingress := preload("res://training/ingress_split/committed_route.gd")
const Normal := preload("res://core/expedition/coordinator.gd")
const Archive := preload("res://ui/expedition_host/committed_campaign.gd")
const Water := preload("res://training/spillway_probe/campaign_coordinator.gd")
const Rules := preload("res://training/ingress_split/rules.gd")
const Trapper := preload("./study_ingress_trapper.gd")
const Items := preload("res://core/items/item_resource.gd")
const A := Normal.A
const C := A.C
const RUN := "quarry-05000000000000000000000000000000"
const OFFERS := [
	"b4475db2bf5b2e38016cca01d2083984627d33022efdc411ca4d944c96ca2555",
	"5b54f9d4064c6e139cabd2dd818a8df632251e55938ec7c349774f2ee332cf1b",
]
var checks := 0
var failures := 0
var lane := ""
var raw := Items.copy_v1()

func _initialize() -> void: call_deferred("_main")

func check(ok: bool, why: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)
	return ok

func manifest(path: String, depth:=0) -> Dictionary:
	var d := DirAccess.open(path)
	if d==null or depth>6: return {}
	d.include_hidden=true
	var out := {".":""}
	for n: String in d.get_files():
		if d.is_link(n): return {}
		out[n]=FileAccess.get_sha256(path.path_join(n))
	for n: String in d.get_directories():
		if d.is_link(n): return {}
		var children := manifest(path.path_join(n),depth+1)
		if children.is_empty(): return {}
		for key: String in children: out[n+"/"+key]=children[key]
	return out

func launch(co: Normal, role: String) -> Dictionary:
	return co.dispatch({"kind":"launch","run_id":RUN,"seed":5,"archetype":role,"selection":{},"insured":""})

func enter(co: Normal, from: String, to: String) -> Dictionary:
	return co.dispatch({"kind":"enter","run_id":RUN,"from":from,"to":to})

func complete(co: Ingress, ticket: Dictionary, frames: Array) -> Dictionary:
	return co.dispatch({"kind":"ingress_complete","ticket":ticket,"frames":frames})

func read_data(path: String) -> Dictionary:
	var d: Variant = bytes_to_var(FileAccess.get_file_as_bytes(path))
	return d if d is Dictionary else {}

func tape(room: String, mode: String) -> Dictionary:
	var s := C.initial_state("trapper","fixture")
	var frames := []
	for _i: int in range(240):
		var f := Trapper.policy(s,mode)
		# Match the carried mounted test: holding a placement never re-presses.
		if f.action_bits==C.PLACE and s.prev_action==C.PLACE: f.action_bits=0
		var step := Rules.advance(room,s,f)
		if not step.ok: return {}
		frames.append(f)
		s=step.state
		if s.outcome!="running": break
	return {"state":s,"frames":frames}

func old_profiles(path: String) -> bool:
	var ordinary := path.path_join("ordinary_real")
	var ward := path.path_join("ward_study_ingress")
	if not check(DirAccess.make_dir_absolute(ordinary)==OK and DirAccess.make_dir_absolute(ward)==OK,"fixture directories"):return false
	for entry: Array in [[ordinary,"ordinary_real",false],[ward,"ward_study_ingress",true]]:
		var co := Normal.new()
		if not check(co.open_session(entry[0],raw,entry[1],[],entry[2]).ok and launch(co,"counter").ok and enter(co,"landing","gallery").ok,"actual historical route"):
			return false
		var ticket := co.challenge_ticket()
		var frame := {"tick":1,"actor_id":1,"move_x":0,"move_y":0,"aim_x":1,"aim_y":0,"action_bits":0}
		if not check(co.resume_battle(ticket).ok and co.record_battle_frame(frame,ticket).ok,"genuine in-flight t1"):return false
		var prior := manifest(entry[0])
		for root_path: String in [entry[0],entry[0].path_join("ledger"),entry[0].path_join("battle_progress")]:
			if not check(Ingress.new().create_ingress(root_path.path_join(Ingress.SLOT),raw).get("error")=="ingress_scope_path"
					and Ingress.new().open_ingress(root_path,raw).get("error")=="ingress_scope_path","deny nested/foreign ordinary, /3, ledger or WAL"):return false
		var next: Variant = Archive.new() if entry[2] else Normal.new()
		var cold: Dictionary = next.open_committed(entry[0],raw,entry[1]) if entry[2] else next.open_session(entry[0],raw,entry[1])
		if not check(cold.ok and next.challenge_ticket()==ticket and next.resume_battle(ticket).get("frames")==[frame]
				and manifest(entry[0])==prior,"independent old reader t1, exact prior manifest"):return false
	var water := Water.new()
	if not check(water.create_water(Water.profile_slot(),raw).ok and launch(water,"counter").ok,"real separate water enrollment/launch"):return false
	var wbytes := manifest(Water.profile_slot())
	if not check(Ingress.new().create_ingress(Water.profile_slot().path_join("route").path_join(Ingress.SLOT),raw).get("error")=="ingress_scope_path"
			and Ingress.new().open_ingress(Water.profile_slot(),raw).get("error")=="ingress_scope_path"
			and Water.new().open_water(Water.profile_slot(),raw).ok and manifest(Water.profile_slot())==wbytes,"water owner remains isolated"):return false
	return true

func record(path: String) -> bool:
	var co := Ingress.new()
	if not check(co.create_ingress(path,raw).ok and co.view().phase=="hub","explicit genesis, not old profile"):return false
	var started := launch(co,"trapper")
	if not check(started.get("ok",false) and started.choices.map(func(v: Dictionary)->String:return v.id)==["floodgate","gallery"],"unaltered ordinary ordered landing graph: "+str(started.get("choices",started.get("error")))):return false
	var v := enter(co,"landing",lane)
	var ticket := co.ingress_ticket()
	if not check(v.get("phase")==Ingress.PHASE and v.node==lane and v.choices.is_empty() and not ticket.is_empty()
			and ticket.node==lane and ticket.origin=="trapper" and ticket.rules==Rules.TRAPPER_VERSION
			and ticket.source==Ingress.source_pin() and ticket.path==[lane] and co.challenge_ticket().is_empty(),"real ingress only, no standard fixture ticket"):return false
	var g := read_data(path.path_join("genesis"))
	var tip := read_data(path.path_join("000000.tip"))
	var first := read_data(path.path_join("000001.event"))
	var bytes := manifest(path)
	if not check(g.get("data",{}).get("format")==Ingress.DISK_FORMAT and g.digest==ticket.scope
			and tip.data.event==g.digest and first.data.prev==g.digest
			and Normal.new().open_session(path,raw,co._profile_id).get("error")=="genesis_mismatch"
			and Archive.new().open_committed(path,raw,co._profile_id).get("error")=="ward_study_new_profile_required"
			and Water.new().open_water(path,raw).get("error")=="water_scope_path"
			and Ingress.new().create_ingress(path,raw).get("error")=="ingress_scope_path"
			and not co.resume_battle(ticket).ok and manifest(path)==bytes,"distinct genesis owns chain; old/water runtime refuse read-only"):return false
	var f := FileAccess.open(OS.get_environment("ARPG_INGRESS_COMMITTED_ROOT").path_join("ticket.bin"),FileAccess.WRITE)
	if f==null:return check(false,"own genuine ticket proof output")
	var ok := f.store_buffer(var_to_bytes(ticket))
	f.close()
	return check(ok,"own genuine ticket proof output")

func finish(path: String) -> bool:
	var bytes := manifest(path)
	var co := Ingress.new()
	var other := Ingress.new()
	if not check(co.open_ingress(path,raw).get("phase")==Ingress.PHASE and other.open_ingress(path,raw).ok
			and manifest(path)==bytes,"fresh process sees entrance and no partial fight"):return false
	var ticket := co.ingress_ticket()
	var policy := "chute" if lane=="gallery" else "axis"
	var played := tape(lane,policy)
	var mismatched := tape(lane,"axis" if lane=="gallery" else "chute")
	var opposite := "floodgate" if lane=="gallery" else "gallery"
	var opposite_win := tape(opposite,"axis" if opposite=="floodgate" else "chute")
	if not check(not played.is_empty() and played.state.outcome=="victory"
			and [played.state.tick,played.state.hp]==([119,6] if lane=="gallery" else [113,12]),"reuse independently established winning tape"):return false
	if not check(not mismatched.is_empty() and mismatched.state.outcome!="victory","other room's policy does not win"):return false
	if not check(not opposite_win.is_empty() and opposite_win.state.outcome=="victory","other room genuinely wins its own exact tape"):return false
	var foreign := ticket.duplicate(true)
	foreign.scope="a".repeat(64)
	var other_room := read_data(OS.get_environment("ARPG_INGRESS_PEER_TICKET"))
	if not check(not other_room.is_empty() and other_room.node!=lane and other_room.scope!=ticket.scope
			and other_room.origin==ticket.origin and other_room.run_id==ticket.run_id and other_room.source==ticket.source,
			"genuine other-door profile has the same run and origin but its own scope"):return false
	var suffix: Array = played.frames.duplicate(true)
	var row: Dictionary = suffix.back().duplicate()
	row.tick+=1
	suffix.append(row)
	var fixture := {"kind":"battle","run_id":RUN,"node":lane,"challenge":ticket.challenge,"frames":played.frames}
	if not check(not enter(co,lane,"beacon").ok and not co.dispatch(fixture).ok
			and complete(co,foreign,played.frames).get("error")=="ingress_wrong_ticket"
			and complete(co,other_room,played.frames).get("error")=="ingress_wrong_ticket"
			and complete(co,ticket,suffix).get("error")=="ingress_invalid_tape"
			and not complete(co,ticket,opposite_win.frames).ok
			and complete(co,ticket,mismatched.frames).get("error")=="ingress_not_won"
			and complete(co,ticket,played.frames.slice(0,played.frames.size()-1)).get("error")=="ingress_not_won"
			and manifest(path)==bytes,"no bypass/foreign scope/foreign door/prefix/suffix/mismatched tactic can write"):return false
	var won := complete(co,ticket,played.frames)
	var after := manifest(path)
	var result := read_data(path.path_join("000003.event"))
	if not check(won.get("phase")=="choose" and won.last_battle=="victory" and won.choices.size()==1 and won.choices[0].id=="beacon"
			and won.owned.is_empty() and won.pending.is_empty() and won.receipts.is_empty()
			and won.ingress_receipt=={"challenge":ticket.challenge,"ticks":played.frames.size(),"tape":A.digest(played.frames),"next":"beacon"}
			and result.get("data",{}).get("command",{}).get("kind")=="ingress_complete"
			and after.size()==bytes.size()+2 and bytes.keys().all(func(k: String)->bool:return after.get(k)==bytes[k]),
			"one real result event/tip, exact terrain tape, no rewind or equipment"):return false
	if not check(complete(other,ticket,played.frames).get("retry",false) and manifest(path)==after,"exact repeated completion doesn't write"):return false
	var beacon := enter(co,lane,"beacon")
	if not check(beacon.get("phase")=="offer" and beacon.offers.map(func(item: Dictionary)->String:return item.instance_id)==OFFERS,
			"stock landmark yields same two exact choices on both routes"):return false
	var at_beacon := manifest(path)
	if not check(complete(other,ticket,played.frames).get("error")=="ingress_completion_stale"
			and other.view().phase=="offer" and manifest(path)==at_beacon,"late retry cannot report released entrance or write"):return false
	var secured := co.dispatch({"kind":"secure","run_id":RUN,"node":"beacon","choice":OFFERS[0]})
	return check(secured.get("phase")=="choose" and secured.owned.has(OFFERS[0]) and secured.pending.is_empty()
			and secured.receipts.size()==1 and secured.receipts[0].kind=="landmark" and co._route_seq==5,"one real Beacon economy receipt")

func cold(path: String) -> bool:
	var bytes := manifest(path)
	var co := Ingress.new()
	var v := co.open_ingress(path,raw)
	if not check(not bytes.is_empty() and v.get("phase")=="choose" and v.node=="beacon" and v.owned.has(OFFERS[0])
			and v.owned.size()==1 and v.receipts.size()==1 and v.receipts[0].kind=="landmark"
			and v.ingress_receipt.ticks==(119 if lane=="gallery" else 113)
			and v.ingress_ticket.is_empty() and co.challenge_ticket().is_empty() and co._route_seq==5
			and manifest(path)==bytes,"separate cold replay exact policy and one retained item"):return false
	return check(not enter(co,"beacon","lift").ok and manifest(path)==bytes,"pilot stops after Beacon")

func broken(path: String) -> bool:
	var bytes := manifest(path)
	var co := Ingress.new()
	var result := co.open_ingress(path,raw)
	return check(not bytes.is_empty() and not bytes.has("000002.tip") and bytes.has("000002.event")
			and result.get("error")=="campaign_journal_incomplete" and manifest(path)==bytes
			and not co.view().ok,"strict opening will not repair an otherwise markable ingress entry")

func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if args.size()==2 else ""
	lane=args[1] if args.size()==2 else ""
	var path := Ingress.profile_slot()
	if not Rules.admitted(lane) or OS.get_environment("ARPG_INGRESS_COMMITTED_ROOT").is_empty():
		quit(2)
		return
	var user := path.get_base_dir().get_base_dir()
	var external := OS.get_environment("ARPG_INGRESS_COMMITTED_ROOT").simplify_path()
	var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(OS.get_name()=="Linux" and external.is_absolute_path() and external.get_file()==lane
			and external.get_base_dir().get_file().begins_with("arpg-ingress-commit.")
			and data==external.path_join("reject-data" if phase=="broken" else "data")
			and user.begins_with(data+"/") and DirAccess.dir_exists_absolute(user),"disposable user scope"):quit(2);return
	var ok := false
	match phase:
		"record": ok=(lane!="gallery" or old_profiles(user)) and record(path)
		"finish": ok=finish(path)
		"cold": ok=cold(path)
		"broken": ok=broken(path)
	print("INGRESS COMMITTED %s %s checks=%d failures=%d" %[lane,phase,checks,failures])
	quit(0 if ok and failures==0 else 1)
