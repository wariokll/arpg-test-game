extends RefCounted
## Pure, read-only experimental guard recovery from a verified worn loadout.
const Existing:=preload("res://training/expedition_v1_live_journal/admission.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")
const A:=preload("res://core/expedition/authority.gd")
const Co:=preload("res://core/expedition/coordinator.gd")
const Items:=preload("res://core/items/item_resource.gd")
const C:=preload("res://core/combat/fixture_combat.gd")
const FORMAT:="quarry-earned-steady-guard-proof/1"
const PIN_KEYS:=["format","profile","seq","genesis","tip","epoch","store"]
const SCOPE_PREFIX:="steady_lab_"
const MAX_EVENT_COUNT:=48
const RULE:="steady"
const MAX_ROLL:=3
const ORDINARY_GUARD:=16

static func rule_hash()->String:
	return R.digest(FORMAT,{"affix":RULE,"limit":MAX_ROLL,"base_recovery":ORDINARY_GUARD,
		"calculation":"base_minus_effective_steady_only","only":"successful_guard_event",
		"wire":"unchanged_v1_no_stat_field"})

class Bound extends RefCounted:
	var _current:Dictionary
	var _verified:Dictionary
	var _delta:int

	func _init(boss:Dictionary, meta:Dictionary, amount:int)->void:
		_current=boss.duplicate(true)
		_verified=meta.duplicate(true)
		_delta=amount

	func view()->Dictionary:return _current.duplicate(true)
	func context()->Dictionary:return _verified.duplicate(true)

	func step(wire:Variant)->Dictionary:
		# Core validates the exact ordinary wire; no stat/delta field.
		var r:=C.step(_current,wire)
		if not r.ok:return r
		for e:Dictionary in r.events:
			if e.kind=="guard" and e.source==C.PLAYER and e.skill_id=="guard":
				if r.state.guard_ready!=r.state.tick+ORDINARY_GUARD:return R.bad("steady_base_recovery")
				r.state.guard_ready-= _delta
		_current=r.state
		return {"ok":true,"events":r.events.duplicate(true),"state":view()}

static func _pin(raw:Variant)->bool:
	if not R.exact_keys(raw,PIN_KEYS) or raw.format!=FORMAT or not raw.profile is String \
		or not R.atom(raw.profile,"abcdefghijklmnopqrstuvwxyz0123456789_",12,40) \
		or not raw.profile.begins_with(SCOPE_PREFIX) or raw.profile.length()<=SCOPE_PREFIX.length() \
		or not raw.seq is int or raw.seq<1 or raw.seq>MAX_EVENT_COUNT:
		return false
	for k:String in ["genesis","tip","store","epoch"]:
		if not R.hex64(raw[k]):return false
	return true

static func _closed(d:DirAccess)->bool:
	return not d.dir_exists("route.lock") and not d.file_exists("route.lock") and not d.is_link("route.lock") \
		and not d.dir_exists("route.pending") and not d.file_exists("route.pending") and not d.is_link("route.pending")

static func _read(dir:String,pin:Variant)->Dictionary:
	# Supervisor owns the private closed source and its independent pin.
	# This is a read-only evidence verifier, not a lock or untrusted API.
	if not _pin(pin):return R.bad("steady_source_pin")
	var d:=Co.Store._root(dir)
	if d==null or not _closed(d):return R.bad("steady_source_open")
	var pathset:Array=["genesis"]
	for i:int in range(pin.seq+1):
		pathset.append(Existing._name(i,"tip"))
		if i>0:pathset.append(Existing._name(i,"event"))
	pathset.sort()
	var names:=d.get_files()
	names.sort()
	if not R.Typed._typed_equal(pathset,Array(names)):return R.bad("steady_source_files")
	for sub:String in d.get_directories():
		if sub not in ["ledger",Co.Progress.FOLDER] or d.is_link(sub):return R.bad("steady_source_dir")
	var cat:=Items.copy_v1()
	var genesis:=Existing._record(d,"genesis",65536)
	var expected:={"format":Co.FORMAT,"adapter":A.ADAPTER,"profile_id":pin.profile,"items":[],"catalog":A.digest(cat)}
	if genesis.is_empty() or genesis.file_sha!=pin.genesis or not R.Typed._typed_equal(genesis.data,expected):
		return R.bad("steady_source_genesis")
	var first:=A.M.new_pair(cat,pin.profile,[])
	if not first.ok:return first
	var s:=A.blank(first)
	var prev:String=genesis.digest
	var tip:=Existing._tip(d,0,prev,Existing._heads(s))
	if tip.is_empty():return R.bad("steady_initial_tip")
	var launch:Dictionary={}
	var deaths:Array=[]
	for i:int in range(1,pin.seq+1):
		var raw:=Existing._record(d,Existing._name(i,"event"))
		if raw.is_empty() or not R.exact_keys(raw.data,["prev","seq","command"]) or \
			not raw.data.seq is int or raw.data.seq!=i or raw.data.prev!=prev or not raw.data.command is Dictionary:
			return R.bad("steady_event_chain")
		var cmd:Dictionary=raw.data.command
		if cmd.get("kind") not in ["launch","enter","battle_open","battle","secure"]:return R.bad("steady_event_kind")
		if cmd.kind=="launch":launch=cmd
		if cmd.kind=="battle":
			var ticket:=A.ticket(s)
			if ticket.is_empty() or s.get("open_battle")!=ticket.challenge:return R.bad("steady_past_open")
			var old:=Co.Progress.read(d,ticket)
			if not old.ok or old.state.outcome=="running" or not R.Typed._typed_equal(old.frames,cmd.get("frames")):
				return R.bad("steady_past_tape")
		var r:=A.reduce(cat,s,cmd)
		if not r.ok:return r
		s=r.state
		for receipt:Dictionary in s.last_receipts:
			if receipt.kind=="die":deaths.append(receipt.duplicate(true))
		prev=raw.digest
		tip=Existing._tip(d,i,prev,Existing._heads(s))
		if tip.is_empty():return R.bad("steady_tip_chain")
	var external:=Co.Store.load(dir.path_join("ledger"))
	var target:=A.ticket(s)
	if tip.file_sha!=pin.tip or not external.ok or not R.Typed._typed_equal(external.head,Existing._heads(s)):
		return R.bad("steady_source_tip")
	if s.get("open_battle")!=target.get("challenge") or target.get("encounter")!="quarry_boss" \
		or target.get("node")!="breach" or target.get("origin")!="counter" or target.has("threat") \
		or not R.Typed._typed_equal(target.get(A.S.TICKET_KEY),{"version":A.S.VERSION,"ids":["counterpulse"]}) \
		or not Existing._empty_boss_sidecar(d,target):
		return R.bad("steady_boss_new")
	var item:Dictionary=s.run.payload.loadout.equipped.get("relic_1",{})
	if item.is_empty() or item.base_id!="echo_seal" or not R.Typed._typed_equal(launch.get("selection"),{"relic_1":item.instance_id}) \
		or not R.Typed._typed_equal(s.profile.payload.owned.get(item.instance_id),item):
		return R.bad("steady_item_scope")
	var replan:=A.M.preview(cat,s.profile,{"seed":launch.seed,"selection":launch.selection,"insured":launch.insured})
	if not replan.ok or not R.Typed._typed_equal(replan.loadout,s.run.payload.loadout):
		return R.bad("steady_committed_loadout")
	var original:=-1
	var effective:=-1
	for roll:Dictionary in item.explicit_rolls:
		if roll.affix_id==RULE:original=roll.value as int
	for roll:Dictionary in s.run.payload.loadout.effective_rolls[item.instance_id]:
		if roll.affix_id==RULE:effective=roll.value as int
	var worn:Dictionary=s.profile.payload.wear.get(item.instance_id,{})
	if original<1 or original>MAX_ROLL or effective<0 or effective>original:
		return R.bad("steady_affix")
	if not worn.is_empty() and (worn.affix_id!=RULE or original-effective!=1 or worn.from!=original or worn.to!=effective \
			or not deaths.any(func(die:Dictionary)->bool:return R.Typed._typed_equal(die.outcome.wear,worn))):
		return R.bad("steady_real_wear")
	if worn.is_empty() and effective!=original:return R.bad("steady_missing_wear")
	var started:=Co.Progress.read(d,target)
	if not started.ok or not started.frames.is_empty() or started.state.tick!=0 or started.state.active_signature!="counterpulse":
		return R.bad("steady_initial_combat")
	if not _closed(d) or Existing._record(d,Existing._name(pin.seq,"tip")).get("file_sha")!=pin.tip \
		or not Existing._empty_boss_sidecar(d,target):
		return R.bad("steady_source_changed")
	var evidence:={"format":FORMAT,"rule_hash":rule_hash(),"source":pin.duplicate(true),"challenge":target.challenge,
		"item":item.instance_id,"instance_sha":A.digest(item),"loadout_sha":A.digest(s.run.payload.loadout),
		"heads":Existing._heads(s),"wear":worn,"deaths":deaths,"original":original,"effective":effective,
		"initial_sha":A.digest(started.state)}
	return {"ok":true,"state":started.state,"evidence":evidence,"amount":effective}

static func open(dir:String,pin:Variant)->Dictionary:
	var held:=_read(dir,pin)
	if not held.ok:return held
	var evidence:Dictionary=held.evidence
	var stamp:={"record":evidence.duplicate(true),"sha":R.digest(FORMAT+"/stamp",evidence)}
	return {"ok":true,"binding":Bound.new(held.state,stamp,held.amount),"stamp":stamp,
		"durable":false,"settles":false,"default":false}
