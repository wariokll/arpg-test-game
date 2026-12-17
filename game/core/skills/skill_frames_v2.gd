extends RefCounted
## Experimental V2 only. Not connected to any expedition, UI, replay or WAL.
## SHA binds data to an already-authorized context; it is NOT authentication.
const VERSION := 2
const ACTOR := 1
const MAX_TICK := 3600
const WIDTH := 7
const SHARED_LIGHT := 1
const SHARED_DASH := 2
const FIRST_OPTIONAL := 3  # values 3..6 mean camp slots X / Y / LB / RB
const LAST_OPTIONAL := 6
const NONE := 0
const PRESS := 1
const HOLD := 2
const RELEASE := 3
const SLOT_COUNT := 4
const RULESET := "training-input-pair-v2"
const REGISTRY_RULESET := "training-action-registry-v2"
const WIRE_KEYS := ["version","tick","actor_id","move_x","move_y","aim_x","aim_y","action_slot","edge"]
const STAMP_KEYS := ["version","profile_id","origin","ticket_scope","ruleset_id","ruleset_sha","slots","sha"]
const CONTEXT_KEYS := ["profile_id","origin","ticket_scope","ruleset_id","ruleset_sha"]
const ORIGIN_WHITELIST := {
	"counter": ["guard","shove","stone_debt"],
	"trapper": ["mine","return_thread","false_trail"],
}
const REGISTRY_WHITELIST := {
	"counter": ["guard","shove","stone_debt","break_stride","shoulder_vault","ward_post"],
	"trapper": ["mine","return_thread","false_trail","draw_snare","retract_mine","slip_knot"],
}
const DOMAIN := "arpg/skill-loadout/v2\n"

class Frame extends RefCounted:
	var tick:int
	var actor_id:int
	var move:Vector2i
	var aim:Vector2i
	var action_slot:int
	var edge:int
	var skill_id:String # resolved by authorized slot map, never accepted on wire
	var next_pressed:int
	func to_map()->Dictionary:
		return {"version":2,"tick":tick,"actor_id":actor_id,"move_x":move.x,"move_y":move.y,
			"aim_x":aim.x,"aim_y":aim.y,"action_slot":action_slot,"edge":edge}

class Verdict extends RefCounted:
	var ok:bool = false
	var error:String = ""
	var frame:Frame

class Lock extends RefCounted:
	## Strings are immutable; arrays across the validation boundary are never shared.
	## Engine code is trusted, but callers cannot make a replacement stamp valid by self-hashing it.
	var _canonical:String
	var _trusted_sha:String
	func skill_at(ordinal:int)->String:
		if ordinal<0 or ordinal>=4: return ""
		var fields:=_canonical.split("\n",true)
		if fields.size()!=8: return ""
		return fields[6].split("|",true,3)[ordinal]
	func digest()->String:
		return _trusted_sha if _canonical.sha256_text()==_trusted_sha else ""
	func _field(index:int)->String:
		var fields:=_canonical.split("\n",true)
		return fields[index] if fields.size()==8 else ""
	func origin_id()->String: return _field(2)
	func ruleset_id()->String: return _field(4)
	func ruleset_sha()->String: return _field(5)

static func _exact_map(data:Variant, keys:Array)->bool:
	if typeof(data)!=TYPE_DICTIONARY or data.size()!=keys.size(): return false
	for key in keys:
		if not data.has(key): return false
	for key in data:
		if typeof(key)!=TYPE_STRING: return false
	return true

static func _id(data:Variant, limit:int)->bool:
	if typeof(data)!=TYPE_STRING or data.is_empty() or data.length()>limit: return false
	for ch in data:
		if not "abcdefghijklmnopqrstuvwxyz0123456789_-".contains(ch): return false
	return true

static func _hex64(data:Variant)->bool:
	if typeof(data)!=TYPE_STRING or data.length()!=64: return false
	for ch in data:
		if not "0123456789abcdef".contains(ch): return false
	return true

static func _valid_context(context:Variant)->bool:
	return (_exact_map(context,CONTEXT_KEYS) and _id(context.profile_id,96)
		and typeof(context.origin)==TYPE_STRING and ORIGIN_WHITELIST.has(context.origin)
		and _hex64(context.ticket_scope) and typeof(context.ruleset_id)==TYPE_STRING and context.ruleset_id in [RULESET,REGISTRY_RULESET]
		and _hex64(context.ruleset_sha))

static func _valid_slots(origin:String, ruleset:String, slots:Variant)->bool:
	if typeof(slots)!=TYPE_ARRAY or slots.size()!=SLOT_COUNT: return false
	var allowed:Dictionary=REGISTRY_WHITELIST if ruleset==REGISTRY_RULESET else ORIGIN_WHITELIST
	var seen:Dictionary={}
	for skill in slots:
		if typeof(skill)!=TYPE_STRING: return false
		if skill=="": continue
		if skill not in allowed[origin] or seen.has(skill): return false
		seen[skill]=true
	return true

static func _slot_bytes(slots:Array)->String:
	return "|".join(PackedStringArray(slots))

static func _canonical_text(context:Dictionary, slots:Array)->String:
	# All parts use a strict ASCII alphabet excluding newlines and pipes. Include
	# empty slots and their order; never use Variant or dictionary serialization.
	return DOMAIN+"\n".join(PackedStringArray([context.profile_id,context.origin,context.ticket_scope,
		context.ruleset_id,context.ruleset_sha,_slot_bytes(slots)]))+"\n"

## Only authority may call this with resolved, owned and entitled choices.
static func make_stamp(trusted_context:Variant, slots:Variant)->Dictionary:
	if not _valid_context(trusted_context) or not _valid_slots(trusted_context.origin,trusted_context.ruleset_id,slots): return {}
	var stamp:Dictionary=trusted_context.duplicate()
	stamp["version"]=VERSION
	stamp["slots"]=slots.duplicate()
	stamp["sha"]=_canonical_text(trusted_context,stamp.slots).sha256_text()
	return stamp

## Expected SHA and context must come from the already-committed authority, not the incoming packet.
static func validate_lock(stamp:Variant, trusted_context:Variant, expected_sha:Variant)->Lock:
	if not _exact_map(stamp,STAMP_KEYS) or not _valid_context(trusted_context) or not _hex64(expected_sha): return null
	if typeof(stamp.version)!=TYPE_INT or stamp.version!=VERSION or not _hex64(stamp.sha) or stamp.sha!=expected_sha: return null
	for key in CONTEXT_KEYS:
		if typeof(stamp[key])!=TYPE_STRING or stamp[key]!=trusted_context[key]: return null
	if not _valid_slots(trusted_context.origin,trusted_context.ruleset_id,stamp.slots) or _canonical_text(trusted_context,stamp.slots).sha256_text()!=expected_sha: return null
	var lock:=Lock.new()
	lock._canonical=_canonical_text(trusted_context,stamp.slots)
	lock._trusted_sha=expected_sha
	return lock

static func _fail(reason:String)->Verdict:
	var result:=Verdict.new()
	result.error=reason
	return result

static func _axis(n:int)->bool:
	return n>=-1 and n<=1

static func _resolve(lock:Lock, ordinal:int)->String:
	if ordinal==SHARED_LIGHT: return "light"
	if ordinal==SHARED_DASH: return "dash"
	return lock.skill_at(ordinal-FIRST_OPTIONAL)

## previous_pressed and expected_tick come from the accepted prefix of the same ticket.
## Start at tick 1 / previous NONE; there is one transition per frame.
static func parse(wire:Variant, lock:Lock, expected_tick:int, previous_pressed:int)->Verdict:
	if lock==null or not _hex64(lock.digest()): return _fail("missing_authorized_lock")
	if not _exact_map(wire,WIRE_KEYS): return _fail("frame_shape")
	for key in WIRE_KEYS:
		if typeof(wire[key])!=TYPE_INT: return _fail("frame_type")
	if wire.version!=VERSION: return _fail("frame_version")
	if wire.tick!=expected_tick or wire.tick<1 or wire.tick>MAX_TICK or wire.actor_id!=ACTOR:
		return _fail("frame_identity")
	for axis in [wire.move_x,wire.move_y,wire.aim_x,wire.aim_y]:
		if not _axis(axis): return _fail("axis")
	if previous_pressed<0 or previous_pressed>LAST_OPTIONAL or (previous_pressed!=NONE and _resolve(lock,previous_pressed)==""):
		return _fail("prefix_action")
	var slot:int=wire.action_slot
	var edge:int=wire.edge
	if slot<0 or slot>LAST_OPTIONAL or edge<NONE or edge>RELEASE: return _fail("action")
	var skill:=_resolve(lock,slot) if slot!=NONE else ""
	if slot!=NONE and skill=="": return _fail("empty_slot")
	var next_pressed:=previous_pressed
	match edge:
		NONE:
			if slot!=NONE or previous_pressed!=NONE: return _fail("edge")
		PRESS:
			if slot==NONE or previous_pressed!=NONE: return _fail("edge")
			var requires_aim:=skill in ["light","dash","shove","false_trail","break_stride","draw_snare","shoulder_vault","ward_post","slip_knot"] or (skill=="mine" and lock.ruleset_id()==REGISTRY_RULESET)
			if requires_aim and wire.aim_x==0 and wire.aim_y==0:
				return _fail("missing_aim")
			next_pressed=slot
		HOLD:
			if slot==NONE or slot!=previous_pressed: return _fail("edge")
			if skill=="light" and wire.aim_x==0 and wire.aim_y==0 and lock.ruleset_id()==REGISTRY_RULESET:
				return _fail("missing_aim")
		RELEASE:
			if slot==NONE or slot!=previous_pressed: return _fail("edge")
			next_pressed=NONE
	var typed:=Frame.new()
	typed.tick=wire.tick
	typed.actor_id=wire.actor_id
	typed.move=Vector2i(wire.move_x,wire.move_y)
	typed.aim=Vector2i(wire.aim_x,wire.aim_y)
	typed.action_slot=slot
	typed.edge=edge
	typed.skill_id=skill
	typed.next_pressed=next_pressed
	var result:=Verdict.new()
	result.ok=true
	result.frame=typed
	return result

## Binary canonical wire: version, uint16 LE tick, actor, four ternary axes in one byte,
## logical action slot and edge. One frame, not an authenticated envelope.
static func encode(wire:Variant, lock:Lock, expected_tick:int, previous_pressed:int)->PackedByteArray:
	var valid:=parse(wire,lock,expected_tick,previous_pressed)
	if not valid.ok: return PackedByteArray()
	var f:=valid.frame
	var axes:=(f.move.x+1)+3*(f.move.y+1)+9*(f.aim.x+1)+27*(f.aim.y+1)
	return PackedByteArray([VERSION,f.tick&255,f.tick>>8,ACTOR,axes,f.action_slot,f.edge])

static func decode(raw:Variant, lock:Lock, expected_tick:int, previous_pressed:int)->Verdict:
	if typeof(raw)!=TYPE_PACKED_BYTE_ARRAY or raw.size()!=WIDTH: return _fail("frame_size")
	if raw[0]!=VERSION: return _fail("frame_version")
	var axes:int=raw[4]
	if axes>80: return _fail("axis")
	@warning_ignore("integer_division")
	var wire:Dictionary={"version":raw[0],"tick":raw[1]+(raw[2]<<8),"actor_id":raw[3],
		"move_x":axes%3-1,"move_y":(axes/3)%3-1,"aim_x":(axes/9)%3-1,"aim_y":(axes/27)%3-1,
		"action_slot":raw[5],"edge":raw[6]}
	return parse(wire,lock,expected_tick,previous_pressed)
