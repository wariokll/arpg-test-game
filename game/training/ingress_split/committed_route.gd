extends "res://ui/expedition_host/committed_campaign.gd"
## Source-only expedition proof. Not mounted by the normal scene.
const Rule := preload("res://training/ingress_split/rules.gd")
const HOME := "quarry_ingress"
const SLOT := "ingress_split_v1"
const DISK_FORMAT := "expedition_ingress_journal/1"
const POLICY := "quarry_first_approach/1"
const PHASE := "ingress"
const SOURCES := [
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
	"training/ingress_split/committed_route.gd",
	"training/ingress_split/rules.gd",
	"training/ward_v1_trial/ward_kernel.gd",
	"ui/expedition_host/committed_campaign.gd",
]

var _bound := {}
var _creating := false

static func profile_slot() -> String:
	return ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/").path_join(HOME).path_join(SLOT)

static func source_pin() -> String:
	var p := PackedStringArray([POLICY])
	for path: String in SOURCES:
		var sha := FileAccess.get_sha256("res://"+path)
		if sha.length()!=64: return ""
		p.append(path+" "+sha)
	return "\n".join(p).sha256_text()

static func _hex(x: Variant, size: int) -> bool:
	if not x is String or x.length()!=size: return false
	for c in x:
		if not "0123456789abcdef".contains(c): return false
	return true

static func _safe_chain(path: String) -> bool:
	if not path.is_absolute_path() or path!=path.simplify_path(): return false
	var p := path
	for _i: int in range(32):
		var parent := p.get_base_dir()
		if parent.is_empty() or parent==p: return false
		var d := DirAccess.open(parent)
		if d==null or d.is_link(p.get_file()): return false
		if parent=="/" or parent.ends_with(":/"): return true
		p=parent
	return false

static func _slot_ok(path: String, creating: bool) -> bool:
	if path!=profile_slot(): return false
	var home := path.get_base_dir()
	var user := Store._root(home.get_base_dir())
	if user==null or not _safe_chain(home) or user.file_exists(HOME): return false
	if not user.dir_exists(HOME): return creating
	var d := Store._root(home)
	if d==null or not d.get_files().is_empty(): return false
	if creating: return d.get_directories().is_empty() and not d.is_link(SLOT)
	return d.get_directories()==PackedStringArray([SLOT]) and _safe_chain(path)

static func _logical(raw: Dictionary, nonce: String) -> Dictionary:
	return {"format":FORMAT,"adapter":A.ADAPTER,"profile_id":"ingress_"+nonce,"items":[],"catalog":A.digest(raw)}

static func _physical(raw: Dictionary, nonce: String, pin: String) -> Dictionary:
	var g := _logical(raw,nonce)
	g["format"]=DISK_FORMAT
	g["policy"]=POLICY
	g["source"]=pin
	g["nonce"]=nonce
	return g

func open_session(_dir:String,_catalog:Dictionary,_id:String,_starting_items:Array=[],_ward:=false)->Dictionary:
	return _bad("ingress_use_explicit_profile")

func open_committed(_dir:String,_catalog:Dictionary,_id:String)->Dictionary:
	return _bad("ingress_use_explicit_profile")

func create_ingress(path: String, raw: Dictionary) -> Dictionary:
	if not _bound.is_empty() or not _slot_ok(path,true): return _bad("ingress_scope_path")
	var pin := source_pin()
	var nonce := Crypto.new().generate_random_bytes(16).hex_encode()
	if not Catalog.prepare(raw).ok or pin.is_empty() or not _hex(nonce,32): return _bad("ingress_scope_creation")
	var home := path.get_base_dir()
	var user := Store._root(home.get_base_dir())
	if user==null or (not user.dir_exists(HOME) and user.make_dir(HOME)!=OK): return _bad("ingress_scope_creation")
	if not _slot_ok(path,true): return _bad("ingress_scope_path")
	var parent := Store._root(home)
	if parent==null or parent.make_dir(SLOT)!=OK: return _bad("ingress_slot_exists")
	_bound=_physical(raw,nonce,pin)
	_creating=true
	var result := super.open_session(path,raw,_bound.profile_id,[],false)
	_creating=false
	if not result.ok: _state={}
	return result

func open_ingress(path: String, raw: Dictionary) -> Dictionary:
	if not _bound.is_empty() or not _slot_ok(path,false): return _bad("ingress_scope_path")
	var pin := source_pin()
	var d := Store._root(path)
	if pin.is_empty() or d==null: return _bad("ingress_scope_missing")
	_root=path
	# Physical genesis is recognized before any inherited read can repair.
	var g := super._read(d,"genesis")
	var raw_g: Variant = g.get("data")
	if not raw_g is Dictionary or not _hex(raw_g.get("nonce"),32) or not _typed_equal(raw_g,_physical(raw,raw_g.nonce,pin)):
		return _bad("ingress_genesis_mismatch")
	_bound=raw_g
	_admitting=true
	var result := super.open_session(path,raw,_bound.profile_id,[],false)
	_admitting=false
	if not result.ok: _state={}
	return result

func _scope(d: DirAccess) -> bool:
	if _bound.is_empty() or _ward_study or _profile_id!=_bound.profile_id or not _slot_ok(_root,false): return false
	if not d.file_exists("genesis"):
		return _creating and not d.is_link("genesis") and not d.dir_exists("genesis")
	return _typed_equal(super._read(d,"genesis").get("data"),_bound)

func _locked(cmd: Dictionary, opening: bool, live_dispatch: bool=false) -> Dictionary:
	var d := Store._root(_root) if _slot_ok(_root,false) else null
	if d==null or not _scope(d):
		_state={}
		return _bad("ingress_scope_changed")
	return super._locked(cmd,opening,live_dispatch)

func _work(d: DirAccess, cmd: Dictionary, opening: bool, live_dispatch: bool) -> Dictionary:
	if not _scope(d): return _bad("ingress_scope_changed")
	return super._work(d,cmd,opening,live_dispatch)

func _read(d: DirAccess, name: String) -> Dictionary:
	var physical := super._read(d,name)
	if name!="genesis" or physical.is_empty(): return physical
	if not _typed_equal(physical.data,_bound): return {}
	# Keep the PHYSICAL genesis digest as tip-0/event-1 chain parent.
	return {"digest":physical.digest,"data":_logical(_raw,_bound.nonce)}

func _write(d: DirAccess, name: String, data: Dictionary) -> bool:
	if name!="genesis": return super._write(d,name,data)
	return _creating and _typed_equal(data,_logical(_raw,_bound.nonce)) and super._write(d,name,_bound)

func ingress_ticket() -> Dictionary:
	return _state.get("ingress_ticket",{}).duplicate(true) if _state.get("phase")==PHASE else {}

func view() -> Dictionary:
	var out := super.view()
	if out.ok:
		out["ingress_ticket"]=ingress_ticket()
		out["ingress_receipt"]=_state.get("ingress_receipt",{}).duplicate(true)
	return out

func dispatch(command: Dictionary) -> Dictionary:
	if command.get("kind")=="ingress_complete" and (not command.get("frames") is Array \
			or command.frames.is_empty() or command.frames.size()>A.C.MAX_TICK):
		return _bad("ingress_tape_length")
	var out := super.dispatch(command)
	if out.get("ok",false) and command.get("kind")=="ingress_complete":
		var t: Dictionary = command.ticket
		var expected := _receipt(t,command.frames)
		if out.phase!="choose" or out.run_id!=t.run_id or out.node!=t.node or not _typed_equal(out.ingress_receipt,expected):
			return _bad("ingress_completion_stale")
	return out

func _ticket(s: Dictionary, entry: Dictionary) -> Dictionary:
	var t := {"policy":POLICY,"rules":Rule.version_for(s.archetype),"source":_bound.source,"scope":A.digest(_bound),
		"profile":_profile_id,"run_id":s.graph.run_id,"seed":s.graph.seed,"origin":s.archetype,"node":s.node,
		"path":s.path.duplicate(),"heads":_heads(s),"entry":A.digest(entry)}
	t["challenge"]=A.digest(["ingress/ticket/1",t])
	return t

func _receipt(t: Dictionary, frames: Array) -> Dictionary:
	return {"challenge":t.challenge,"ticks":frames.size(),"tape":A.digest(frames),"next":"beacon"}

func _reduce_route(prev: Dictionary, cmd: Dictionary, append_seq:=0) -> Dictionary:
	match cmd.get("kind"):
		"launch":
			if prev.phase!="hub" or not prev.graph.is_empty() or cmd.has("threat_stamp") or cmd.has(S.STAMP_KEY) or cmd.get("selection")!={} or cmd.get("insured")!="":
				return _bad("ingress_first_empty_launch_only")
			var launched := super._reduce_route(prev,cmd,append_seq)
			if not launched.ok: return launched
			var choices: Array = launched.state.graph.nodes.landing.next.duplicate()
			choices.sort()
			return launched if choices==["floodgate","gallery"] else _bad("ingress_unsupported_landing")
		"enter":
			if prev.phase!="choose": return _bad("ingress_wrong_phase")
			if prev.node=="landing":
				if not cmd.get("to") is String or not Rule.admitted(cmd.to):
					return _bad("ingress_wrong_room")
				if append_seq>0 and append_seq+3>MAX_RECORDS: return _bad("ingress_terminal_unreserved")
				var entered := super._reduce_route(prev,cmd,append_seq)
				if not entered.ok: return entered
				var s: Dictionary = entered.state
				var node: Dictionary = s.graph.nodes[s.node]
				if s.phase!="battle" or node.role!="approach" or node.profile!=s.node or node.next!=["beacon"] or not node.drop_ids.is_empty() or not entered.ops.is_empty():
					return _bad("ingress_invalid_entry")
				s.phase=PHASE
				s.challenge=""
				s.erase("open_battle")
				s["ingress_ticket"]=_ticket(s,cmd)
				return entered
			if not Rule.admitted(prev.node) or cmd.get("to")!="beacon" or not prev.has("ingress_receipt"):
				return _bad("ingress_beacon_only")
			return super._reduce_route(prev,cmd,append_seq)
		"ingress_complete":
			if not A._shape(cmd,["kind","ticket","frames"]) or prev.phase!=PHASE or not Rule.admitted(prev.node) \
					or not _typed_equal(cmd.ticket,prev.get("ingress_ticket")) or not cmd.frames is Array \
					or cmd.frames.is_empty() or cmd.frames.size()>A.C.MAX_TICK:
				return _bad("ingress_wrong_ticket")
			var state: Dictionary = A.C.initial_state(prev.archetype,"fixture")
			for frame: Variant in cmd.frames:
				var step := Rule.advance(prev.node,state,frame)
				if not step.ok: return _bad("ingress_invalid_tape")
				state=step.state
			if state.outcome!="victory": return _bad("ingress_not_won")
			# Only a real approach victory grants its sole Beacon edge. No
			# fixture battle result or economy event is forged.
			var won := prev.duplicate(true)
			won.phase="choose"
			won.last_battle="victory"
			won.last_receipts=[]
			won.erase("ingress_ticket")
			won["ingress_receipt"]=_receipt(cmd.ticket,cmd.frames)
			return {"ok":true,"state":won,"ops":[]}
		"secure":
			if prev.phase!="offer" or prev.node!="beacon" or not prev.has("ingress_receipt"): return _bad("ingress_beacon_only")
			return super._reduce_route(prev,cmd,append_seq)
	return _bad("ingress_outside_pilot")
