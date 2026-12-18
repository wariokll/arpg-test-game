extends "res://ui/expedition_host/committed_campaign.gd"
## Source-only pilot journal. No default launcher or archive is modified.
const WaterReplay := preload("res://training/spillway_probe/replay.gd")
const WaterCore := preload("res://core/combat/fixture_combat.gd")
const SLOT := "water_crossing_v1"
const DEDICATED_HOME := "quarry_crossing"
const FORMAT_WATER := "expedition_spillway_campaign/1"
const WATER_RULE := "spillway_transit/1"
const PHASE_WATER := "crossing"
const SCOPE_FILE := "scope.bin"
const MAX_SCOPE := 4096
const PINNED_SRC := [
	"core/combat/fixture_combat.gd",
	"core/combat/quarry_boss.gd",
	"core/combat/quarry_elite.gd",
	"core/combat/signature_rules.gd",
	"core/content/catalog.gd",
	"core/content/catalog_v1.json",
	"core/expedition/authority.gd",
	"core/expedition/battle_progress.gd",
	"core/expedition/coordinator.gd",
	"core/expedition/signature_policy.gd",
	"core/items/item_catalog.gd",
	"core/items/items.gd",
	"core/meta/checkpoint_store.gd",
	"core/meta/expedition.gd",
	"core/meta/threat_policy.gd",
	"core/skills/skill_frames_v2.gd",
	"core/world/builtin_catalog.gd",
	"core/world/expedition_graph.gd",
	"training/boss_false_trail/trail_replay.gd",
	"training/boss_ward/ward_replay.gd",
	"training/expedition_v2_stage/boundary.gd",
	"training/spillway_probe/campaign_coordinator.gd",
	"training/spillway_probe/replay.gd",
	"training/spillway_probe/spillway.gd",
	"training/ward_v1_trial/ward_kernel.gd",
	"ui/expedition_host/committed_campaign.gd",
]
var _slot_path := ""
var _scope := {}
var _scope_bytes := PackedByteArray()
var _scope_sha := ""
var _creating := false

static func source_pin() -> String:
	var rows := PackedStringArray(["arpg/spillway campaign source/1"])
	for path: String in PINNED_SRC:
		var digest := FileAccess.get_sha256("res://"+path)
		if digest.length()!=64: return ""
		rows.append(path+" "+digest)
	return "\n".join(rows).sha256_text()

static func _hex_word(x: Variant, n: int) -> bool:
	if not x is String or x.length()!=n: return false
	for c in x:
		if not "0123456789abcdef".contains(c): return false
	return true

static func _safe_chain(path: String) -> bool:
	if not path.is_absolute_path() or path!=path.simplify_path() or path.ends_with("/"):return false
	var p := path
	for i: int in range(32):
		var parent := p.get_base_dir()
		if parent.is_empty() or parent==p:return false
		var d := DirAccess.open(parent)
		if d==null or d.is_link(p.get_file()):return false
		if parent=="/" or parent.ends_with(":/"):return true
		p=parent
	return false

static func profile_slot()->String:
	var user := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	return user.path_join(DEDICATED_HOME).path_join(SLOT)

# A matching leaf name is not authority to write in another profile directory.
# Check the fixed namespace before *any* creation, including the home itself.
static func _dedicated_slot(path:String,creating:bool)->bool:
	if path!=profile_slot():return false
	var home:=path.get_base_dir()
	if not _safe_chain(home):return false
	var user:=Store._root(home.get_base_dir())
	if user==null or user.is_link(DEDICATED_HOME) or user.file_exists(DEDICATED_HOME):return false
	if not user.dir_exists(DEDICATED_HOME):return creating
	var d:=Store._root(home)
	if d==null or not d.get_files().is_empty():return false
	if creating:return d.get_directories().is_empty()
	return d.get_directories()==PackedStringArray([SLOT]) and _safe_chain(path)

static func _genesis(raw:Dictionary, owner:String)->Dictionary:
	return {"format":FORMAT,"adapter":A.ADAPTER,"profile_id":owner,"items":[],"catalog":A.digest(raw)}

static func _new_scope(raw:Dictionary,nonce:String,pin:String)->Dictionary:
	var owner := "water_"+nonce
	return {"format":FORMAT_WATER,"policy":WATER_RULE,"source":pin,"nonce":nonce,"profile":owner,"genesis":A.digest(_genesis(raw,owner))}

static func _read_scope_bytes(path:String)->PackedByteArray:
	var outer := Store._root(path)
	if outer==null or outer.is_link(SCOPE_FILE) or not outer.file_exists(SCOPE_FILE):return PackedByteArray()
	var f := FileAccess.open(path.path_join(SCOPE_FILE),FileAccess.READ)
	if f==null or f.get_length()<1 or f.get_length()>MAX_SCOPE:return PackedByteArray()
	return f.get_buffer(f.get_length())

func _scope_live()->bool:
	if _slot_path.is_empty() or _scope_bytes.is_empty() or _scope_sha.length()!=64 \
			or _root!=_slot_path.path_join("route") or not _dedicated_slot(_slot_path,false) or not _safe_chain(_root):return false
	var outer := Store._root(_slot_path)
	return outer!=null and outer.get_files()==PackedStringArray([SCOPE_FILE]) \
		and outer.get_directories()==PackedStringArray(["route"]) and _read_scope_bytes(_slot_path)==_scope_bytes

func open_session(_dir:String,_item_catalog:Dictionary,_id:String,_starting_items:Array=[],_ward:=false)->Dictionary:
	return _bad("water_use_explicit_profile")

func open_committed(_dir:String,_raw_catalog:Dictionary,_id:String)->Dictionary:
	return _bad("water_use_explicit_profile")

func create_water(slot_path:String,raw:Dictionary)->Dictionary:
	if not _slot_path.is_empty() or not _dedicated_slot(slot_path,true):return _bad("water_scope_path")
	var pin := source_pin()
	if pin.is_empty() or not Catalog.prepare(raw).ok:return _bad("water_scope_creation")
	var home := slot_path.get_base_dir()
	var user := Store._root(home.get_base_dir())
	if user==null or (not user.dir_exists(DEDICATED_HOME) and user.make_dir(DEDICATED_HOME)!=OK):
		return _bad("water_scope_creation")
	if not _dedicated_slot(slot_path,true):return _bad("water_scope_path")
	var parent := Store._root(home)
	if parent==null or parent.file_exists(SLOT) or parent.dir_exists(SLOT) or parent.is_link(SLOT) or parent.make_dir(SLOT)!=OK:
		return _bad("water_slot_exists")
	var nonce := Crypto.new().generate_random_bytes(16).hex_encode()
	var outer := Store._root(slot_path)
	if not _hex_word(nonce,32) or outer==null or outer.make_dir("route")!=OK:return _bad("water_creation_incomplete")
	var bytes := var_to_bytes(_new_scope(raw,nonce,pin))
	var f := FileAccess.open(slot_path.path_join("pending.scope"),FileAccess.WRITE)
	if f==null or not f.store_buffer(bytes):return _bad("water_creation_incomplete")
	f.flush()
	f.close()
	if FileAccess.get_file_as_bytes(slot_path.path_join("pending.scope"))!=bytes or outer.file_exists(SCOPE_FILE) \
			or outer.dir_exists(SCOPE_FILE) or outer.is_link(SCOPE_FILE) or outer.rename("pending.scope",SCOPE_FILE)!=OK:
		return _bad("water_creation_incomplete")
	return _attach_water(slot_path,raw,pin,true)

func open_water(slot_path:String,raw:Dictionary)->Dictionary:
	if not _slot_path.is_empty() or not _dedicated_slot(slot_path,false) or not _safe_chain(slot_path.path_join("route")):
		return _bad("water_scope_path")
	var pin := source_pin()
	if pin.is_empty():return _bad("water_source_missing")
	return _attach_water(slot_path,raw,pin,false)

func _attach_water(path:String,raw:Dictionary,pin:String,create:bool)->Dictionary:
	var bytes := _read_scope_bytes(path)
	if bytes.is_empty():return _bad("water_scope_missing")
	var data: Variant = bytes_to_var(bytes)
	if not data is Dictionary or not _hex_word(data.get("nonce"),32) or var_to_bytes(data)!=bytes \
			or not _typed_equal(data,_new_scope(raw,data.nonce,pin)):
		return _bad("water_scope_mismatch")
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256)!=OK or hash.update(bytes)!=OK:return _bad("water_scope_hash")
	_scope_sha=hash.finish().hex_encode()
	_slot_path=path
	_scope_bytes=bytes
	_scope=data
	_creating=create
	_admitting=not create
	var result := super.open_session(path.path_join("route"),raw,data.profile,[],false)
	_admitting=false
	if result.ok and create:
		result=super.dispatch({"kind":"water_enroll","scope":_scope_sha})
	_creating=false
	if not result.ok or _state.get("water_admitted")!=_scope_sha:
		_state={}
		return result if not result.ok else _bad("water_enrollment_missing")
	return view()

func _work(d:DirAccess,cmd:Dictionary,opening:bool,live_dispatch:bool)->Dictionary:
	if _ward_study or _profile_id!=_scope.get("profile") or not _scope_live():return _bad("water_scope_changed")
	if d.file_exists("genesis"):
		var gen := _read(d,"genesis")
		if gen.get("digest")!=_scope.genesis or not _typed_equal(gen.get("data"),_genesis(_raw,_profile_id)):
			return _bad("water_genesis_mismatch")
	elif not _creating or not opening or d.is_link("genesis"):
		return _bad("water_genesis_missing")
	var result := super._work(d,cmd,opening,live_dispatch)
	if result.ok and opening and not _creating and _state.get("water_admitted")!=_scope_sha:
		_state={}
		return _bad("water_enrollment_missing")
	return result

func crossing_ticket()->Dictionary:
	return _state.get("water_ticket",{}).duplicate(true) if _state.get("phase")==PHASE_WATER else {}

func view()->Dictionary:
	var v := super.view()
	if v.ok and _state.get("water_admitted")==_scope_sha:
		v["water_policy"]=WATER_RULE
		v["crossing_ticket"]=crossing_ticket()
		v["crossing_receipt"]=_state.get("water_receipt",{}).duplicate(true)
	return v

func dispatch(command:Dictionary)->Dictionary:
	if command.get("kind")=="water_enroll":return _bad("water_enroll_internal")
	if command.get("kind")=="water_complete" and (not command.get("frames") is Array \
			or command.frames.is_empty() or command.frames.size()>WaterCore.MAX_TICK):
		return _bad("water_tape_length")
	return super.dispatch(command)

func record_battle_frame(frame:Dictionary,ticket:Dictionary)->Dictionary:
	if not _scope_live():return _bad("water_scope_changed")
	return super.record_battle_frame(frame,ticket)

func _water_ticket(s:Dictionary,enter:Dictionary)->Dictionary:
	var context := {"policy":WATER_RULE,"scope":_scope_sha,"profile":_profile_id,"genesis":_scope.genesis,
		"run_id":s.graph.run_id,"seed":s.graph.seed,"origin":s.archetype,"node":s.node,
		"path":s.path.duplicate(),"entry":A.digest(enter),"heads":_heads(s)}
	context["challenge"]=A.digest(["arpg/spillway/ticket/1",context])
	return context

func _reduce_route(prev:Dictionary,cmd:Dictionary,append_seq:=0)->Dictionary:
	var kind: Variant = cmd.get("kind")
	if kind=="water_enroll":
		if (append_seq!=0 and (not _creating or append_seq!=1)) or prev.has("water_admitted") \
				or prev.phase!="hub" or not prev.graph.is_empty() or prev.profile.payload.id!=_profile_id \
				or prev.profile.revision!=0 or not _typed_equal(cmd,{"kind":"water_enroll","scope":_scope_sha}):
			return _bad("water_enrollment_invalid")
		var enrolled := prev.duplicate(true)
		enrolled["water_admitted"]=_scope_sha
		return {"ok":true,"state":enrolled,"ops":[]}
	if prev.get("water_admitted")!=_scope_sha:return _bad("water_enrollment_missing")
	if kind=="water_complete":
		if not A._shape(cmd,["kind","ticket","frames"]) or prev.phase!=PHASE_WATER or prev.node!="spillway" \
				or not _typed_equal(cmd.ticket,prev.get("water_ticket")) or not cmd.frames is Array or cmd.frames.is_empty() \
				or cmd.frames.size()>WaterCore.MAX_TICK:
			return _bad("water_wrong_ticket")
		var played := WaterReplay.replay(prev.archetype,cmd.frames)
		if not played.get("ok",false) or played.get("result")!="crossed" or played.get("tick")!=cmd.frames.size():
			return _bad("water_not_crossed")
		var finished := prev.duplicate(true)
		finished.phase="choose"
		finished.last_receipts=[]
		finished.erase("water_ticket")
		finished["water_receipt"]={"challenge":cmd.ticket.challenge,"ticks":played.tick,"tape_sha":A.digest(cmd.frames),"next":"breach"}
		return {"ok":true,"state":finished,"ops":[]}
	if prev.phase==PHASE_WATER:return _bad("water_crossing_pending")
	var entering: bool = kind=="enter" and cmd.get("to")=="spillway"
	if entering and append_seq>0 and append_seq+1>MAX_RECORDS:return _bad("water_terminal_unreserved")
	var step := super._reduce_route(prev,cmd,append_seq)
	if not step.ok:return step
	if entering:
		var s: Dictionary = step.state
		var stage: Dictionary = s.graph.nodes.spillway
		if prev.node!="beacon" or s.phase!="battle" or s.node!="spillway" or stage.role!="traversal" \
				or stage.profile!="spillway" or stage.next!=["breach"] or not stage.drop_ids.is_empty() or not step.ops.is_empty():
			return _bad("water_invalid_entry")
		s.phase=PHASE_WATER
		s.challenge=""
		s.erase("open_battle")
		s.erase("water_receipt")
		s["water_ticket"]=_water_ticket(s,cmd)
	elif kind=="launch":
		step.state.erase("water_ticket")
		step.state.erase("water_receipt")
	return step
