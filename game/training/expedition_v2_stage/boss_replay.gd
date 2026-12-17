extends RefCounted
## Staged compatibility probe against the real quarry boss. No I/O or launch.
const B := preload("res://training/expedition_v2_stage/boundary.gd")
const V := preload("res://core/skills/skill_frames_v2.gd")
const C := preload("res://core/combat/fixture_combat.gd")
const CONTENT: JSON = preload("res://core/content/catalog_v1.json")
const CATALOG_SHA := "83eb3b7001e3d8a850d2590a0c7233448a62b5f4e058258fa3be3579b716ae9a"
static var _catalog_valid := JSON.stringify(CONTENT.data,"",true,true).sha256_text() == CATALOG_SHA
const DOMAIN := "arpg/staged-quarry-boss-baseline/1\n"
const MANIFEST_SHA := "b21497d62af9b8a137a05704be833e3f36ab85af1dbb90e6d58e634c772c443d"

static func _reject(reason: String, tick := 0) -> Dictionary:
	return {"ok":false,"error":reason,"tick":tick}

static func replay(marker: Variant, launch: Variant, held_launch_sha: Variant,
		attempt: Variant, ticket: Variant, raw: Variant, require_terminal := true) -> Dictionary:
	if not raw is PackedByteArray or raw.is_empty() or raw.size() % V.WIDTH != 0 or raw.size() > V.MAX_TICK * V.WIDTH:
		return _reject("frame_tape_size")
	if not _catalog_valid:
		return _reject("catalog_manifest_mismatch")
	var bound := B.bind(marker, launch, held_launch_sha, MANIFEST_SHA, attempt, ticket)
	if not bound.ok:
		return _reject(bound.error)
	var lock: V.Lock = bound.lock
	var optional := "guard" if lock.origin_id() == "counter" else "mine"
	for ordinal in V.SLOT_COUNT:
		if lock.skill_at(ordinal) not in ["", optional]:
			return _reject("unsupported_boss_skill")
	var state := C.initial_state(lock.origin_id(), "quarry_boss", attempt.threat)
	var pressed := V.NONE
	for offset in range(0, raw.size(), V.WIDTH):
		if state.outcome != "running":
			return _reject("post_terminal_frame", state.tick + 1)
		var decoded := V.decode(raw.slice(offset, offset + V.WIDTH), lock, state.tick + 1, pressed)
		if not decoded.ok:
			return _reject(decoded.error, state.tick + 1)
		var f: V.Frame = decoded.frame
		var bits := 0
		if f.edge == V.PRESS or (f.edge == V.HOLD and f.skill_id == "light"):
			match f.skill_id:
				"light": bits = C.LIGHT
				"dash": bits = C.DASH
				"guard": bits = C.GUARD
				"mine": bits = C.PLACE
				_: return _reject("unsupported_boss_skill", f.tick)
		var result := C.step(state, {"tick":f.tick,"actor_id":f.actor_id,
			"move_x":f.move.x,"move_y":f.move.y,"aim_x":f.aim.x,"aim_y":f.aim.y,"action_bits":bits})
		if not result.ok:
			return _reject(str(result.error), f.tick)
		state = result.state
		pressed = f.next_pressed
	if state.outcome == "running" and require_terminal:
		return _reject("nonterminal", state.tick)
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update((DOMAIN + bound.challenge + "\n").to_utf8_buffer())
	h.update(raw)
	return {"ok":true,"state":state,"pressed":pressed,"proof_sha":h.finish().hex_encode()}
