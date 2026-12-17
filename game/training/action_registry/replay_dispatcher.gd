extends RefCounted
## Isolated replay routing prototype; no authority, ticket, WAL, or scene
## currently calls it. The caller pins the protocol and context independently
## of the untrusted recording. Never infer a version from a frame or retry it.
const Core := preload("res://core/combat/fixture_combat.gd")
const Registry := preload("res://training/action_registry/registry.gd")

const V1 := "combat_v1"
const V2 := "training-action-registry-v2"
const V1_CONTEXT := ["origin","encounter","threat","rule_ids"]
const V2_CONTEXT := ["trusted_context","stamp","expected_sha"]

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"state":{},"trace":[],"error":error}

static func _exact(context: Variant, keys: Array) -> bool:
	if typeof(context)!=TYPE_DICTIONARY or context.size()!=keys.size() or not context.has_all(keys):
		return false
	for k in context:
		if typeof(k)!=TYPE_STRING:
			return false
	return true

## Protocol IDs are immutable public selector strings; the recording itself
## contains only that version's existing frames. Native results are forwarded
## unchanged (including errors after a valid prefix, not just success).
static func replay(protocol: Variant, context: Variant, frames: Variant) -> Dictionary:
	if typeof(protocol)!=TYPE_STRING or protocol not in [V1,V2]:
		return _bad("unsupported_protocol")
	if typeof(frames)!=TYPE_ARRAY:
		return _bad("frames_shape")
	match protocol:
		V1:
			if not _exact(context,V1_CONTEXT) or typeof(context.origin)!=TYPE_STRING or typeof(context.encounter)!=TYPE_STRING:
				return _bad("protocol_context")
			# Same legacy replay and exact serialization. Core owns axis,
			# role, selected signature, threat and InputFrame validation.
			return Core.replay(context.origin,frames,context.encounter,context.threat,context.rule_ids)
		V2:
			if not _exact(context,V2_CONTEXT) or typeof(context.trusted_context)!=TYPE_DICTIONARY \
				or context.trusted_context.get("ruleset_id")!=V2 or typeof(context.expected_sha)!=TYPE_STRING:
				return _bad("protocol_context")
			# A self-consistent stamped replacement is not authority: the
			# held expected SHA and trusted context come from outside frames.
			var lock := Registry.bind(context.stamp,context.trusted_context,context.expected_sha)
			if lock==null:
				return _bad("protocol_lock")
			return Registry.replay(lock.origin_id(),lock,frames)
	return _bad("unsupported_protocol")
