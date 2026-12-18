extends RefCounted
## Engineering-only issuer for exact ordinary journals. No room, writer or settlement.
const A:=preload("res://core/expedition/authority.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const Co:=preload("res://core/expedition/coordinator.gd")
const Cat:=preload("res://core/items/item_resource.gd")
const Gate:=preload("res://training/expedition_v1_live_journal/admission.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")
const Study:=preload("res://training/expedition_v1_steady_wear/study.gd")
const FORMAT:="quarry-ordinary-repair-to-next-fixture/1"
const FIRST:=[ "launch","enter","battle_open","battle","enter","secure","enter"]
const DEATH:=["launch","enter","battle_open","battle"]
const NEXT:=["launch","enter","battle_open"]
const NEXT_ID:="repair_matched_next"
const NEXT_SEED:=207201

static func _roll(rolls:Array)->int:
	for row:Dictionary in rolls:
		if row.affix_id=="steady" and row.axis=="timing" and row.value is int:return row.value
	return -1

static func open(directory:String,authorized_scratch:String,pin:Variant)->Dictionary:
	# The outward app is not a caller. The test owns one explicit scratch
	# parent; refuse a nested, link/default, moved or unknown branch.
	if directory.get_base_dir()!=authorized_scratch or directory.get_file() not in ["early_worn","early_repaired","timely_worn","timely_repaired"] \
		or Co.Store._root(authorized_scratch)==null or authorized_scratch.begins_with(ProjectSettings.globalize_path("user://")) \
		or not R.exact_keys(pin,["format","seq","tip","genesis","paid"]) or pin.format!=FORMAT \
		or not pin.paid is bool or not pin.seq is int or pin.seq!=(15 if pin.paid else 14) \
		or pin.paid!=directory.ends_with("_repaired") or not R.hex64(pin.tip) or not R.hex64(pin.genesis):
		return R.bad("repair_probe_pin")
	var dir:=Co.Store._root(directory)
	if not Gate._stable_directory(dir):return R.bad("repair_probe_lock")
	var names:=["genesis"]
	for seq:int in range(pin.seq+1):
		names.append(Gate._name(seq,"tip"))
		if seq>0:names.append(Gate._name(seq,"event"))
	names.sort()
	var present:=dir.get_files()
	present.sort()
	var sub:=dir.get_directories()
	sub.sort()
	if not R.Typed._typed_equal(Array(present),names) or not R.Typed._typed_equal(Array(sub),[Co.Progress.FOLDER,"ledger"]) \
		or dir.is_link("ledger") or dir.is_link(Co.Progress.FOLDER):
		return R.bad("repair_probe_path")
	var catalog:=Cat.copy_v1()
	var first:=A.M.new_pair(catalog,"local_player",[])
	var g:=Gate._record(dir,"genesis",65536)
	if g.get("file_sha")!=pin.genesis or not R.Typed._typed_equal(g.get("data"),{
		"format":Co.FORMAT,"adapter":A.ADAPTER,"profile_id":"local_player","items":[],"catalog":A.digest(catalog)}):
		return R.bad("repair_probe_genesis")
	var s:=A.blank(first)
	var prev:String=g.digest
	var current:=Gate._tip(dir,0,prev,Gate._heads(s))
	if current.is_empty():return R.bad("repair_probe_tip")
	var commands:=FIRST+DEATH+(["repair"] if pin.paid else [])+NEXT
	var material:Dictionary={}
	var death:Dictionary={}
	var repair:Dictionary={}
	var prior_wals:Array=[]
	var last_launch:Dictionary={}
	for i:int in range(1,pin.seq+1):
		var event:=Gate._record(dir,Gate._name(i,"event"))
		if not R.exact_keys(event.get("data"),["prev","seq","command"]) or not event.data.seq is int \
			or event.data.seq!=i or event.data.prev!=prev or not event.data.command is Dictionary:return R.bad("repair_probe_chain")
		var cmd:Dictionary=event.data.command
		if cmd.get("kind")!=commands[i-1]:return R.bad("repair_probe_order")
		if i==1 and (cmd.get("selection")!={} or cmd.get("archetype")!="counter" or cmd.get("insured")!="" \
			or cmd.has(A.S.STAMP_KEY) or cmd.has("threat_stamp") or cmd.seed not in range(207001,207065)):
			return R.bad("repair_probe_first_kit")
		if cmd.kind=="battle":
			var ticket:=A.ticket(s)
			if ticket.get("encounter")!="fixture" or s.get("open_battle")!=ticket.challenge:return R.bad("repair_probe_old_open")
			var read:=Co.Progress.read(dir,ticket)
			if not read.ok or read.state.outcome!=("victory" if i==4 else "death") \
				or not R.Typed._typed_equal(read.frames,cmd.get("frames")):return R.bad("repair_probe_old_wal")
			prior_wals.append(Co.Progress._name(ticket))
		if i==pin.seq-2:last_launch=cmd
		var reduced:=A.reduce(catalog,s,cmd)
		if not reduced.ok:return reduced
		s=reduced.state
		prev=event.digest
		current=Gate._tip(dir,i,prev,Gate._heads(s))
		if current.is_empty():return R.bad("repair_probe_tip")
		if i==6:
			material=s.profile.payload.owned.get(cmd.choice,{})
			if material.get("base_id")!="echo_seal" or _roll(material.explicit_rolls)!=1:
				return R.bad("repair_probe_real_drop")
		if i==7 and (s.phase!="finished" or s.outcome!="evacuated" or s.node!="lift"):
			return R.bad("repair_probe_evacuate")
		if i==8 and (cmd.get("selection")!={"relic_1":material.instance_id} or cmd.get("insured")!="" \
			or cmd.get("archetype")!="counter" or cmd.seed not in range(207101,207133)):
			return R.bad("repair_probe_risk_kit")
		if i==11:
			death=s.last_receipts.back()
			var w:Dictionary=death.outcome.get("wear",{})
			if death.kind!="die" or s.outcome!="dead" or w.get("instance_id")!=material.instance_id or w.get("affix_id")!="steady" \
				or w.get("from")!=1 or w.get("to")!=0 or not R.Typed._typed_equal(s.profile.payload.wear,{material.instance_id:w}) \
				or s.profile.payload.repair_charges!=1:
				return R.bad("repair_probe_death_wear")
		if cmd.kind=="repair":
			repair=s.last_receipts.back()
			if repair.kind!="repair" or s.outcome!="dead" or repair.outcome!={"repaired":material.instance_id,"cost":1} \
				or not s.profile.payload.wear.is_empty() or s.profile.payload.repair_charges!=0:
				return R.bad("repair_probe_cost")
	var ticket:=A.ticket(s)
	# Same-seed Gallery has the same fixture/origin/signature as Gantry.
	# Bind the actual committed node AND entire typed route before issuance.
	if not R.Typed._typed_equal(ticket.get("node"),"gantry") or not R.Typed._typed_equal(s.get("path"),["gantry"]):
		return R.bad("repair_probe_route")
	var kit:Dictionary=s.run.payload.loadout
	var ledger:=Co.Store.load(directory.path_join("ledger"))
	var expected_eq:Dictionary={"relic_1":material}
	var effective:=_roll(kit.effective_rolls.get(material.instance_id,[]))
	var expected_roll:=1 if pin.paid else 0
	if not ledger.ok or not R.Typed._typed_equal([ledger.profile,ledger.run],[s.profile,s.run]) \
		or current.file_sha!=pin.tip or last_launch.get("seed")!=NEXT_SEED or last_launch.get("run_id")!=NEXT_ID \
		or last_launch.get("selection")!={"relic_1":material.instance_id} or last_launch.get("insured")!="" \
		or ticket.get("encounter")!="fixture" or ticket.get("origin")!="counter" or s.get("open_battle")!=ticket.challenge \
		or ticket.has("threat") or ticket.get(A.S.TICKET_KEY)!={"version":A.S.VERSION,"ids":["counterpulse"]} \
		or not R.Typed._typed_equal(kit.equipped,expected_eq) or not R.Typed._typed_equal(s.profile.payload.owned.get(material.instance_id),material) \
		or effective!=expected_roll or s.profile.payload.repair_charges!=(0 if pin.paid else 1):
		return R.bad("repair_probe_deployed")
	var own_plan:=A.M.preview(catalog,s.profile,{"seed":last_launch.seed,"selection":last_launch.selection,"insured":last_launch.insured})
	var fresh:=Co.Progress.read(dir,ticket)
	var side:=Co.Progress._dir(dir)
	prior_wals.append(Co.Progress._name(ticket))
	prior_wals.sort()
	if side==null:return R.bad("repair_probe_sidecars")
	side.include_hidden=true
	var side_files:=side.get_files()
	side_files.sort()
	if not own_plan.ok or not R.Typed._typed_equal(own_plan.loadout,kit) or not fresh.ok or not fresh.frames.is_empty() \
		or fresh.state.tick!=0 or not Gate._empty_boss_sidecar(dir,ticket) or not side.get_directories().is_empty() \
		or not R.Typed._typed_equal(Array(side_files),prior_wals) or not Gate._stable_directory(dir) \
		or Gate._tip(dir,pin.seq,prev,Gate._heads(s)).get("file_sha")!=pin.tip:
		return R.bad("repair_probe_opening")
	var record:={"format":FORMAT,"pin":pin.duplicate(),"rules_sha":Study.rule_hash(),
		"ticket":ticket,"heads":ledger.head,"item":material,"wear_receipt":death,"repair_receipt":repair,
		"effective":effective,"initial_sha":A.digest(fresh.state),"loadout_sha":A.digest(kit),"can_settle":false}
	return {"ok":true,"binding":Study.Bound.new(fresh.state,record,effective),"record":record,"initial":fresh.state}
