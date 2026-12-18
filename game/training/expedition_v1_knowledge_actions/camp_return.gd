extends RefCounted
## Presentation-only check of the first ordinary camp return. Grants no slot or writer.
const Co:=preload("res://core/expedition/coordinator.gd")
const A:=preload("res://core/expedition/authority.gd")
const Cat:=preload("res://core/items/item_resource.gd")
const Gate:=preload("res://training/expedition_v1_live_journal/admission.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")
const PREFIX:="knowledge_lab_"
const ORDER:=["launch","enter","battle_open","battle","enter","secure","enter"]
const CUT:=7

static func private_id(id:Variant)->bool:
	return R.atom(id,"abcdefghijklmnopqrstuvwxyz0123456789_",15,40) and id.begins_with(PREFIX)

static func _exact_cut(dir:DirAccess)->bool:
	if not Gate._stable_directory(dir): return false
	var names:=["genesis"]
	for seq:int in range(CUT+1):
		names.append(Gate._name(seq,"tip"))
		if seq>0: names.append(Gate._name(seq,"event"))
	names.sort()
	var found:=dir.get_files()
	found.sort()
	if not R.Typed._typed_equal(Array(found),names): return false
	var folders:=Array(dir.get_directories())
	folders.sort()
	return R.Typed._typed_equal(folders,[Co.Progress.FOLDER,"ledger"]) \
		and not dir.is_link("ledger") and not dir.is_link(Co.Progress.FOLDER)

static func _stable_tip(dir:DirAccess,tip:String,heads:Array,event:String)->bool:
	return _exact_cut(dir) and Gate._tip(dir,CUT,event,heads).get("file_sha")==tip

static func inspect(co:Co)->Dictionary:
	# Only the trusted, opted-in Host's Coordinator, never a UI dictionary.
	if co==null or not private_id(co._profile_id) or not co._starting.is_empty():
		return R.bad("private_retension_profile")
	if co._route_seq!=CUT or not R.hex64(co._tip_file_sha):
		return R.bad("private_retension_no_camp")
	var tip:String=co._tip_file_sha
	var dir:=Co.Store._root(co._root)
	if not _exact_cut(dir): return R.bad("private_retension_busy")
	var cat:=Cat.copy_v1()
	var genesis:=Gate._record(dir,"genesis",65536)
	var init:=A.M.new_pair(cat,co._profile_id,[])
	if not init.ok or not R.Typed._typed_equal(genesis.get("data"),{
		"format":Co.FORMAT,"adapter":A.ADAPTER,"profile_id":co._profile_id,"items":[],"catalog":A.digest(cat)}):
		return R.bad("private_retension_genesis")
	var s:=A.blank(init)
	var prev:String=genesis.digest
	if Gate._tip(dir,0,prev,Gate._heads(s)).is_empty(): return R.bad("private_retension_tip")
	var choice:=""
	for index:int in range(CUT):
		var num:=index+1
		var loaded:=Gate._record(dir,Gate._name(num,"event"))
		if not R.exact_keys(loaded.get("data"),["prev","seq","command"]) or not loaded.data.seq is int \
				or loaded.data.seq!=num or loaded.data.prev!=prev or not loaded.data.command is Dictionary:
			return R.bad("private_retension_chain")
		var cmd:Dictionary=loaded.data.command
		if cmd.get("kind")!=ORDER[index]: return R.bad("private_retension_order")
		if num==1 and (not R.Typed._typed_equal(cmd.get("selection"),{}) or cmd.get("insured")!="" \
				or cmd.get("boss_rules")!=A.BOSS_RULES or cmd.has("threat_stamp") or cmd.has(A.S.STAMP_KEY)):
			return R.bad("private_retension_no_kit")
		if num==4:
			var ticket:=A.ticket(s)
			if ticket.get("encounter")!="fixture" or s.get("open_battle")!=ticket.get("challenge"):
				return R.bad("private_retension_ordinary")
			var side:=Co.Progress._dir(dir)
			if side==null: return R.bad("private_retension_sidecars")
			side.include_hidden=true
			if not R.Typed._typed_equal(Array(side.get_files()),[Co.Progress._name(ticket)]) \
					or not side.get_directories().is_empty():
				return R.bad("private_retension_sidecars")
			var wal:=Co.Progress.read(dir,ticket)
			if not wal.ok or wal.state.outcome!="victory" or not R.Typed._typed_equal(wal.frames,cmd.get("frames")):
				return R.bad("private_retension_wal")
		if (num==5 and cmd.get("to")!="beacon") or (num==6 and cmd.get("node")!="beacon") \
				or (num==7 and (cmd.get("from")!="beacon" or cmd.get("to")!="lift")):
			return R.bad("private_retension_milestone")
		var after:=A.reduce(cat,s,cmd)
		if not after.ok: return after
		s=after.state
		prev=loaded.digest
		if Gate._tip(dir,num,prev,Gate._heads(s)).is_empty(): return R.bad("private_retension_tip")
		if num==6:
			choice=cmd.choice
			if not R.Typed._typed_equal(s.profile.payload.knowledge,{"first_landmark":true}):
				return R.bad("private_retension_knowledge")
	var heads:=Gate._heads(s)
	if s.phase!="finished" or s.outcome!="evacuated" or s.last_battle!="victory" or s.node!="lift" \
			or s.run.payload.stage!="evacuated" or s.run.payload.landmark_choice!=choice or not s.run.payload.pending.is_empty() \
			or not R.Typed._typed_equal(s.run.payload.loadout.equipped,{}) or not s.profile.payload.owned.has(choice) \
			or not R.Typed._typed_equal(co._state,s) or not _stable_tip(dir,tip,heads,prev):
		return R.bad("private_retension_unsettled")
	var ledger_path:=co._root.path_join("ledger")
	var saved:=Co.Store.load(ledger_path)
	var receipt:Dictionary=s.last_receipts[-1]
	if not saved.ok or not R.Typed._typed_equal(saved.head,heads) \
			or not R.Typed._typed_equal(saved.profile,s.profile) or not R.Typed._typed_equal(saved.run,s.run) \
			or not R.Typed._typed_equal(saved.receipt,receipt) or receipt.kind!="evacuate" \
			or receipt.outcome.landmark_choice!=choice or not _stable_tip(dir,tip,heads,prev):
		return R.bad("private_retension_checkpoint")
	return {"ok":true,"first_landmark_confirmed":true,"returned_by_lift":true,
		"profile":co._profile_id,"run":s.graph.run_id,"role":s.archetype,"tip":tip,
		"heads":heads,"draft_only":true,"usable":false,"durable_spend":false}
