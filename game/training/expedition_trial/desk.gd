extends RefCounted
## Ephemeral one-battle training desk. Deliberately not a campaign Authority,
## not a recovery path, and not an implementation of any journal or reward IO.
const V:=preload("res://core/skills/skill_frames_v2.gd")
const R:=preload("res://training/action_registry/registry.gd")
const EXACT_KEYS:=["version","kind","encounter","origin","stamp","challenge"]
const KIND:="training_ticket_v2"
const SCOPE_DOMAIN:="arpg/training/ticket-scope/1\n"
const CHALLENGE_DOMAIN:="arpg/training/challenge/1\n"
const RECEIPT_DOMAIN:="arpg/training/receipt/1\n"
const ARENA:="fixture"

var _phase:="selection"
var _trusted:Dictionary={}
var _selected:Dictionary={}
var _ticket:Dictionary={}
var _receipt:Dictionary={}
var _accepted:=0

static func create(profile_id:String, desk_serial:int)->RefCounted:
	if desk_serial<1 or desk_serial>2147483647: return null
	var context={"profile_id":profile_id,"origin":"counter",
		"ticket_scope":(SCOPE_DOMAIN+profile_id+"\n"+str(desk_serial)+"\n").sha256_text(),
		"ruleset_id":V.REGISTRY_RULESET,"ruleset_sha":R.rules_sha()}
	# Ask the existing codec to check profile alphabet and context; no weaker copy.
	if V.make_stamp(context,["","","",""]).is_empty(): return null
	var session:=new()
	session._trusted=context
	return session

static func _bad(reason:String)->Dictionary:
	return {"ok":false,"error":reason}

func view()->Dictionary:
	return {"phase":_phase,"accepted":_accepted,"origin":_selected.get("origin",""),
		"slots":_selected.get("slots",[]).duplicate(),"receipt":_receipt.duplicate(true)}

func select(origin:String,kit:Array)->Dictionary:
	if _phase!="selection": return _bad("already_frozen")
	if kit.size()!=V.SLOT_COUNT or "" in kit: return _bad("incomplete_kit")
	var trusted:=_trusted.duplicate()
	trusted.origin=origin
	var stamp:=V.make_stamp(trusted,kit)
	if stamp.is_empty(): return _bad("invalid_kit")
	_trusted=trusted
	_selected=stamp
	return {"ok":true,"error":""}

static func _challenge(stamp:Dictionary)->String:
	return (CHALLENGE_DOMAIN+ARENA+"\n"+str(stamp.ticket_scope)+"\n"+str(stamp.sha)+"\n").sha256_text()

func issue()->Dictionary:
	if _phase!="selection" or _selected.is_empty(): return _bad("not_ready_to_issue")
	_ticket={"version":V.VERSION,"kind":KIND,"encounter":ARENA,"origin":_selected.origin,
		"stamp":_selected.duplicate(true),"challenge":_challenge(_selected)}
	_phase="issued"
	return {"ok":true,"error":"","ticket":_ticket.duplicate(true)}

func _check(ticket:Variant)->V.Lock:
	if not V._exact_map(ticket,EXACT_KEYS): return null
	if typeof(ticket.version)!=TYPE_INT or ticket.version!=V.VERSION: return null
	for key in ["kind","encounter","origin","challenge"]:
		if typeof(ticket[key])!=TYPE_STRING or ticket[key]!=_ticket.get(key): return null
	var lock:=R.bind(ticket.stamp,_trusted,_selected.sha)
	if lock==null or _challenge(ticket.stamp)!=_ticket.challenge:
		return null
	return lock

func open(ticket:Variant)->Dictionary:
	if _phase!="issued": return _bad("not_issued")
	var frozen:=_check(ticket)
	if frozen==null: return _bad("ticket_mismatch")
	var initial:=R.initial(_selected.origin,frozen)
	if initial.is_empty(): return _bad("initial_state")
	_phase="combat"
	# These are detached client planning data, not substitute settlement evidence.
	return {"ok":true,"error":"","context":_trusted.duplicate(),"expected_stamp":_selected.sha,"preview":initial}

static func _receipt_id(challenge:String,frames:Array)->String:
	# All accepted replay frames already passed strict WIDTH/version checking.
	var bytes:PackedByteArray=(RECEIPT_DOMAIN+challenge+"\n").to_utf8_buffer()
	for raw:PackedByteArray in frames: bytes.append_array(raw)
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()

func submit(ticket:Variant,frames:Variant)->Dictionary:
	if _phase=="settled": return _bad("already_settled")
	if _phase!="combat": return _bad("not_open")
	var lock:=_check(ticket)
	if lock==null: return _bad("ticket_mismatch")
	if typeof(frames)!=TYPE_ARRAY: return _bad("frame_list")
	var replay:=R.replay(_selected.origin,lock,frames)
	if not replay.ok: return _bad("invalid_replay:"+replay.error)
	var terminal:Dictionary=replay.state.duel
	if terminal.outcome=="running": return _bad("non_terminal")
	var effects:Array[String]=[]
	for entry:Dictionary in replay.trace:
		for effect:String in entry.effects:
			effects.append(effect)
	_receipt={"receipt_id":_receipt_id(_ticket.challenge,frames),"outcome":terminal.outcome,"tick":terminal.tick,
		"player_hp":terminal.hp,"enemy_hp":terminal.enemy_hp,"effects":effects,"training_credit":int(terminal.outcome=="victory")}
	# Return no signal before this in-memory one-way transition. It can neither
	# be run twice nor become a source of campaign loot.
	_phase="settled"
	_accepted+=1
	return {"ok":true,"error":"","receipt":_receipt.duplicate(true)}
