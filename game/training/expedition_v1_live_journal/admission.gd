extends RefCounted
## Pure/read-only trial intake for a closed, independently pinned new journal.
## It observes the actual Coordinator's normalized commands and battle WALs.
## It grants no writer, final result, default profile import, or game handoff.
const A:=preload("res://core/expedition/authority.gd")
const Co:=preload("res://core/expedition/coordinator.gd")
const Cat:=preload("res://core/items/item_resource.gd")
const R:=preload("res://training/expedition_v1_dispatcher/registry.gd")
const Bytes:=preload("res://core/expedition/battle_progress.gd")
const K:=preload("res://training/expedition_v1_dispatcher/memory_kernel.gd")
const FORMAT:="quarry-live-host-admission/1"
const ROOT_KEYS:=["format","profile","seq","genesis","tip","epoch","store"]
const FIRST:=["launch","enter","battle_open","battle","enter","secure","enter"]
const SECOND:=["launch","enter","battle_open","battle","enter","secure"]
const SUFFIX:=["enter","battle_open"]
const SPILL:=["enter","battle_open","battle"]

static func _pin_at(pin:Variant,sequences:Array)->bool:
	if not R.exact_keys(pin,ROOT_KEYS) or pin.format!=FORMAT or not pin.format is String \
			or not R.atom(pin.profile,"abcdefghijklmnopqrstuvwxyz0123456789_",12,40) \
			or not pin.profile.begins_with("native_live_") or pin.profile.length()<=12 or not pin.seq is int or pin.seq not in sequences:
		return false
	for field:String in ["genesis","tip","epoch","store"]:
		if not R.hex64(pin[field]): return false
	return true

static func valid_pin(pin:Variant)->bool:
	return _pin_at(pin,[15,18])

static func role_descriptor(role:String)->Dictionary:
	for row:Dictionary in R.layout():
		if row.origin==role: return row
	return {}

# The single role/slot/selection predicate serves both the read-only menu
# preview and canonical second launch. The latter ALSO checks authority stamps.
static func second_choice_problem(role:String,earned_id:String,chosen_role:String,selection:Dictionary)->String:
	if role!=chosen_role: return "wrong_role"
	if selection.get("relic_1")!=earned_id:
		return "wrong_slot" if earned_id in selection.values() else ("empty_slot" if not selection.has("relic_1") else "wrong_item")
	return "" if R.Typed._typed_equal(selection,{"relic_1":earned_id}) else "extra_slots"

static func _name(seq:int,suffix:String)->String:
	return "%06d.%s"%[seq,suffix]

static func _record(d:DirAccess,name:String,max_size:=Co.MAX_EVENT)->Dictionary:
	if not d.file_exists(name) or d.is_link(name): return {}
	var f:=FileAccess.open(d.get_current_dir().path_join(name),FileAccess.READ)
	if not f or f.get_length()<1 or f.get_length()>max_size: return {}
	var raw:=f.get_buffer(f.get_length())
	f.close()
	var v:Variant=bytes_to_var(raw)
	if not R.exact_keys(v,["digest","data"]) or not v.data is Dictionary or not R.hex64(v.digest) \
			or A.digest(v.data)!=v.digest or var_to_bytes(v)!=raw:
		return {}
	v.file_sha=Bytes._sha(raw).hex_encode()
	return v

static func _heads(s:Dictionary)->Array:
	return [s.profile.content_id,s.run.content_id]

static func _tip(d:DirAccess,seq:int,event:String,heads:Array)->Dictionary:
	var got:=_record(d,_name(seq,"tip"),65536)
	var want:={"seq":seq,"event":event,"heads":heads}
	return got if not got.is_empty() and R.Typed._typed_equal(got.data,want) else {}

static func _empty_boss_sidecar(d:DirAccess,boss:Dictionary)->bool:
	if not Co.Progress.exists(d,boss): return false
	var folder:=Co.Progress._dir(d)
	var name:=Co.Progress._name(boss)
	var file:=FileAccess.open(folder.get_current_dir().path_join(name),FileAccess.READ)
	if not file: return false
	var empty:=file.get_length()==0
	file.close()
	return empty

static func _replay_prefix(dir:String,pin:Variant,camp_read:bool)->Dictionary:
	if not _pin_at(pin,[7,8] if camp_read else [15,18]): return R.bad("live_marker")
	var d:=Co.Store._root(dir)
	# No admission during a concurrent lock or with unconfirmed intent.
	# The external owner must keep custody of a sealed/private prefix.
	if not _stable_directory(d):
		return R.bad("live_root_or_lock")
	var expected:=["genesis"]
	for i:int in range(pin.seq+1):
		expected.append(_name(i,"tip"))
		if i>0: expected.append(_name(i,"event"))
	expected.sort()
	var found:=d.get_files()
	found.sort()
	if not R.Typed._typed_equal(Array(found),expected): return R.bad("live_exact_files")
	for sub:String in d.get_directories():
		if sub not in ["ledger",Co.Progress.FOLDER] or d.is_link(sub): return R.bad("live_foreign_dir")
	var catalog:=Cat.copy_v1()
	var gen:=_record(d,"genesis",65536)
	if gen.is_empty() or gen.file_sha!=pin.genesis or not R.Typed._typed_equal(gen.data,
			{"format":Co.FORMAT,"adapter":A.ADAPTER,"profile_id":pin.profile,"items":[],"catalog":A.digest(catalog)}):
		return R.bad("live_genesis")
	var first:=A.M.new_pair(catalog,pin.profile,[])
	if not first.ok: return first
	var s:=A.blank(first)
	var kinds:=FIRST+SECOND+(SPILL if pin.seq==18 else [])+SUFFIX
	var origin:=""
	var relic_id:=""
	var first_item:={}
	var second_beacon:=""
	var event:String=gen.digest
	var current_tip:=_tip(d,0,event,_heads(s))
	if current_tip.is_empty(): return R.bad("live_genesis_tip")
	for i:int in range(pin.seq):
		var num:=i+1
		var b:=_record(d,_name(num,"event"))
		if b.is_empty() or not R.exact_keys(b.data,["prev","seq","command"]) or not b.data.seq is int \
				or b.data.seq!=num or b.data.prev!=event or not b.data.command is Dictionary:
			return R.bad("live_event_chain")
		var cmd:Dictionary=b.data.command
		if cmd.get("kind")!=kinds[i]: return R.bad("live_event_order")
		if i==0:
			origin=cmd.get("archetype","")
			if origin not in ["counter","trapper"] or not R.Typed._typed_equal(cmd.get("selection"),{}) \
					or cmd.get("boss_rules")!=A.BOSS_RULES or cmd.has(A.S.STAMP_KEY) or cmd.has("threat_stamp") \
					or cmd.get("insured")!="": return R.bad("live_first_launch")
		if i==7:
			if cmd.get("archetype")!=origin or cmd.get("boss_rules")!=A.BOSS_RULES or cmd.has("threat_stamp") \
					or not R.Typed._typed_equal(cmd.get(A.S.STAMP_KEY),A.S.stamp()) \
					or not cmd.get("selection") is Dictionary \
					or not second_choice_problem(origin,relic_id,cmd.archetype,cmd.selection).is_empty():
				return R.bad("live_second_launch")
		if cmd.kind=="battle":
			var ticket:=A.ticket(s)
			if ticket.is_empty() or ticket.encounter!="fixture":
				return R.bad("live_ordinary_battle")
			var progress:=Co.Progress.read(d,ticket)
			if not progress.ok or progress.state.outcome!="victory" or not R.Typed._typed_equal(progress.frames,cmd.get("frames")):
				return R.bad("live_ordinary_wal")
		var step:=A.reduce(catalog,s,cmd)
		if not step.ok: return step
		s=step.state
		if i in [3,10] and s.last_battle!="victory": return R.bad("live_ordinary_outcome")
		if i==5:
			relic_id=cmd.choice
			var owned:Variant=s.profile.payload.owned.get(relic_id)
			if not owned is Dictionary or owned.get("instance_id")!=relic_id:
				return R.bad("live_item")
			first_item=owned.duplicate(true)
			if (not camp_read or pin.seq==8) and owned.get("base_id")!=role_descriptor(origin).get("required_base"):
				return R.bad("live_item")
		if i==12: second_beacon=cmd.choice
		if i==6 and (s.phase!="finished" or s.outcome!="evacuated" or s.node!="lift"): return R.bad("live_first_lift")
		event=b.digest
		current_tip=_tip(d,num,event,_heads(s))
		if current_tip.is_empty(): return R.bad("live_tip_chain")
	return {"ok":true,"dir":d,"s":s,"origin":origin,"relic_id":relic_id,"first_item":first_item,
		"second_beacon":second_beacon,"event":event,"tip":current_tip.file_sha}

static func _stable_directory(d:DirAccess)->bool:
	return d!=null and not d.file_exists("route.lock") and not d.dir_exists("route.lock") and not d.is_link("route.lock") \
		and not d.file_exists("route.pending") and not d.dir_exists("route.pending") and not d.is_link("route.pending")

static func _committed_second(s:Dictionary,role:String,id:String)->bool:
	return s.archetype==role and A.combat_threat(s)==0 \
		and R.Typed._typed_equal(s.get("signature_plan",{}).get("rule_ids"),[role_descriptor(role).get("required_rule")]) \
		and s.run.payload.loadout.equipped.get("relic_1",{}).get("instance_id")==id

static func inspect_camp(dir:String,pin:Variant)->Dictionary:
	# Presentation-only: a verified first-lift prefix is not a boss cut or
	# launch permission. Even ready choices must pass ordinary Coordinator.
	var checked:=_replay_prefix(dir,pin,true)
	if not checked.ok: return checked
	var s:Dictionary=checked.s
	var committed:bool=pin.seq==8
	var owned:Variant=s.profile.payload.owned.get(checked.relic_id)
	if not R.Typed._typed_equal(owned,checked.first_item) or s.profile.payload.owned.size()!=1 \
			or (committed and (s.phase!="choose" or s.node!="landing" or not _committed_second(s,checked.origin,checked.relic_id))) \
			or (not committed and (s.phase!="finished" or s.outcome!="evacuated" or s.node!="lift")):
		return R.bad("live_camp_state")
	var projected:=Co.Store.load(dir.path_join("ledger"))
	if checked.tip!=pin.tip or not projected.ok or not R.Typed._typed_equal(projected.head,_heads(s)):
		return R.bad("live_camp_tip")
	if _tip(checked.dir,pin.seq,checked.event,_heads(s)).get("file_sha")!=pin.tip or not _stable_directory(checked.dir):
		return R.bad("live_camp_changed")
	return {"ok":true,"role":checked.origin,"item":owned.duplicate(true),"committed":committed,
		"slot":"relic_1" if committed else "", "tip":pin.tip}

static func _inspect_verified(dir:String,pin:Variant)->Dictionary:
	var checked:=_replay_prefix(dir,pin,false)
	if not checked.ok: return checked
	var d:DirAccess=checked.dir
	var s:Dictionary=checked.s
	var origin:String=checked.origin
	var relic_id:String=checked.relic_id
	var second_beacon:String=checked.second_beacon
	var event:String=checked.event
	var boss:=A.ticket(s)
	var descriptor:=role_descriptor(origin)
	if descriptor.is_empty() or checked.tip!=pin.tip or boss.get("encounter")!="quarry_boss" or boss.get("node")!="breach" \
			or s.phase!="battle" or s.get("open_battle")!=boss.get("challenge") or s.attempt!=0 \
			or not _committed_second(s,origin,relic_id) \
			or not s.profile.payload.owned.has(second_beacon) or not s.run.payload.pending.is_empty() \
			or s.outcome!="" or not s.contract_wins.is_empty():
		return R.bad("live_final_boss")
	# The normal game's loader tolerates a torn first row, correctly for old
	# resume. An authority transfer must not adopt a partially used sidecar.
	if not _empty_boss_sidecar(d,boss): return R.bad("live_boss_sidecar_nonempty")
	var legacy:=Co.Progress.read(d,boss)
	if not legacy.ok or not legacy.frames.is_empty() or legacy.state.tick!=0 or legacy.state.outcome!="running":
		return R.bad("live_boss_already_played")
	var kernel:=K.start(descriptor,K.EXEC_SHA)
	if not kernel.ok or not R.Typed._typed_equal(kernel.state.boss,legacy.state):
		return R.bad("live_kernel_initial")
	var projected:=Co.Store.load(dir.path_join("ledger"))
	if not projected.ok or not R.Typed._typed_equal(projected.head,_heads(s)): return R.bad("live_meta_head")
	# The final tip is independently pinned again after the full read.
	if _record(d,_name(pin.seq,"tip"),65536).get("file_sha")!=pin.tip or not _empty_boss_sidecar(d,boss) \
			or not _stable_directory(d):
		return R.bad("live_cut_changed")
	var evidence:={"format":FORMAT,"profile_id":pin.profile,"store":pin.store,"epoch":pin.epoch,
		"genesis":pin.genesis,"tip":pin.tip,"event":event,"heads":_heads(s),"role":origin,
		"earned_item":relic_id,"beacon_item":second_beacon,"route":s.path.duplicate(),"boss_ticket":boss,
		"initial_state_sha":A.digest(legacy.state),"kernel_sha":K.EXEC_SHA,"registry_sha":R.RULE_SHA}
	return {"ok":true,"evidence":evidence,"admission":A.digest(evidence),"opened":s}

static func verify_closed(dir:String,pin:Variant)->Dictionary:
	var checked:=_inspect_verified(dir,pin)
	if not checked.ok: return checked
	return {"ok":true,"verified":true,"evidence":checked.evidence,"admission":checked.admission,
		"durable":false,"can_execute":false,"settles":false}
