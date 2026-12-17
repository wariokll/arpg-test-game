extends RefCounted
## Training-only reference format. No session/scene/writer imports this module.
const Codec := preload("res://core/skills/skill_frames_v2.gd")
const Registry := preload("res://training/action_registry/registry.gd")
const HEADER_BYTES := 40
const ROW_BYTES := Codec.WIDTH+32
const MAGIC := [65,82,80,71,86,50,80,0]

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"error":error}

static func sha(data: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(data)
	return h.finish()

## Call only after Registry.bind has validated a trusted context and stamp.
static func header(context: Dictionary, lock: Codec.Lock) -> PackedByteArray:
	var t := "arpg/training/v2-progress/1\n%s\n%s\n%s\n%s\n" % [
		lock.ruleset_id(),context.ticket_scope,lock.ruleset_sha(),lock.digest()]
	return PackedByteArray(MAGIC)+sha(t.to_ascii_buffer())

static func initial_chain(raw_header: PackedByteArray) -> PackedByteArray:
	return sha("arpg/training/v2-progress-chain/1\n".to_ascii_buffer()+raw_header)

static func row(previous: PackedByteArray, raw_frame: PackedByteArray) -> PackedByteArray:
	if previous.size()!=32 or raw_frame.size()!=Codec.WIDTH:
		return PackedByteArray()
	return raw_frame+sha(previous+raw_frame)

## ACK index and chain have a trusted source separate from untrusted tape.
## A physically complete row before ACK may be replayed, never substituted.
static func recover(data: PackedByteArray, context: Dictionary, stamp: Variant, expected_sha: String,
		ack: Dictionary) -> Dictionary:
	var lock := Registry.bind(stamp,context,expected_sha)
	if lock==null:
		return _bad("training_lock")
	if not ack.has_all(["tick","chain"]) or not ack.tick is int or ack.tick<0 or ack.tick>Codec.MAX_TICK \
			or not ack.chain is PackedByteArray or ack.chain.size()!=32:
		return _bad("training_ack_shape")
	if data.size()<HEADER_BYTES:
		return _bad("header_incomplete")
	if data.size()>HEADER_BYTES+ROW_BYTES*Codec.MAX_TICK:
		return _bad("training_length")
	var expected := header(context,lock)
	if data.slice(0,HEADER_BYTES)!=expected:
		return _bad("training_header")
	@warning_ignore("integer_division")
	var complete := (data.size()-HEADER_BYTES)/ROW_BYTES
	if ack.tick>complete:
		return _bad("training_rollback")
	var chain := initial_chain(expected)
	if ack.tick==0 and chain!=ack.chain:
		return _bad("training_ack_chain")
	var state := Registry.initial(lock.origin_id(),lock)
	var frames := []
	for i in complete:
		var start := HEADER_BYTES+i*ROW_BYTES
		var wire := data.slice(start,start+Codec.WIDTH)
		chain=sha(chain+wire)
		if data.slice(start+Codec.WIDTH,start+ROW_BYTES)!=chain:
			return _bad("training_checksum")
		if ack.tick==i+1 and chain!=ack.chain:
			return _bad("training_ack_chain")
		var step := Registry.advance(state,lock,wire)
		if not step.ok:
			return _bad("training_frame_"+step.error)
		state=step.state
		frames.append(wire)
	return {"ok":true,"state":state,"frames":frames,"chain":chain,
		"tail":data.size()-HEADER_BYTES-ROW_BYTES*complete}
