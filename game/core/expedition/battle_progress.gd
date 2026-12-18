extends RefCounted
## Fixed-width append-only transcript for one authorised encounter.
const C := preload("res://core/combat/fixture_combat.gd")
const WardStudy := preload("res://training/ward_v1_trial/ward_kernel.gd")
const FOLDER := "battle_progress"
const FIELDS := 14
const HASH := 32
const ROW := FIELDS + HASH

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"error":error}

static func _sha(bytes: PackedByteArray) -> PackedByteArray:
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(bytes)
	return sha.finish()

static func _seed(ticket: Dictionary) -> PackedByteArray:
	return _sha(("battle_progress_v1:"+ticket.challenge).to_ascii_buffer())

static func _dir(root: DirAccess) -> DirAccess:
	if not root.dir_exists(FOLDER) or root.is_link(FOLDER):
		return null
	return DirAccess.open(root.get_current_dir().path_join(FOLDER))

static func _name(ticket: Dictionary) -> String:
	return ticket.challenge+".frames"

static func exists(root: DirAccess, ticket: Dictionary) -> bool:
	var dir := _dir(root)
	var name := _name(ticket)
	return dir != null and not dir.is_link(name) and dir.file_exists(name)

# Must be called under route.lock, BEFORE publishing the event that requires
# this file. No nonempty file may exist for a not-yet-opened attempt.
static func prepare(root: DirAccess, ticket: Dictionary) -> bool:
	if root.is_link(FOLDER):
		return false
	if not root.dir_exists(FOLDER) and root.make_dir(FOLDER) != OK:
		return false
	var dir := _dir(root)
	if dir == null:
		return false
	var name := _name(ticket)
	if dir.is_link(name) or dir.dir_exists(name):
		return false
	var path := dir.get_current_dir().path_join(name)
	if dir.file_exists(name):
		var old := FileAccess.open(path,FileAccess.READ)
		return old != null and old.get_length() == 0
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		return false
	file.flush()
	file.close()
	return true

static func _encode(frame: Dictionary) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(FIELDS)
	for i in C.FRAME_KEYS.size():
		data.encode_s16(i*2,frame[C.FRAME_KEYS[i]])
	return data

static func _decode(data: PackedByteArray) -> Dictionary:
	var frame := {}
	for i in C.FRAME_KEYS.size():
		frame[C.FRAME_KEYS[i]]=data.decode_s16(i*2)
	return frame

# Only reachable state, never a deserialised HP/resource snapshot.
static func read(root: DirAccess, ticket: Dictionary) -> Dictionary:
	if not exists(root,ticket):
		return _bad("battle_progress_missing")
	var path := _dir(root).get_current_dir().path_join(_name(ticket))
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() > ROW*C.MAX_TICK:
		return _bad("battle_progress_length")
	var data := file.get_buffer(file.get_length())
	if data.size() != file.get_length():
		return _bad("battle_progress_read")
	var rolling := _seed(ticket)
	var resolver:=WardStudy.bind(ticket)
	if resolver.is_empty():
		return _bad("battle_progress_context")
	var state:Dictionary=resolver.initial
	var frames := []
	var pos := 0
	while pos+ROW <= data.size():
		var payload := data.slice(pos,pos+FIELDS)
		rolling = _sha(rolling+payload)
		if rolling != data.slice(pos+FIELDS,pos+ROW):
			return _bad("battle_progress_checksum")
		var frame := _decode(payload)
		var step:Dictionary=resolver.advance.call(state,frame)
		if not step.ok:
			return _bad("battle_progress_replay")
		state = step.state
		frames.append(frame)
		pos += ROW
	# A shorter final write could not have been acknowledged to the Duel.
	# A full-sized inconsistent record is NOT an interrupted suffix.
	if pos != data.size() and state.outcome != "running":
		return _bad("battle_progress_after_terminal")
	return {"ok":true,"frames":frames,"state":state,"chain":rolling,"resolver":resolver}

static func append(root: DirAccess, ticket: Dictionary, cached: Dictionary, frame: Dictionary, phase: Callable) -> Dictionary:
	if not exists(root,ticket):
		return _bad("battle_progress_missing")
	var resolver:Variant=cached.get("resolver")
	if not resolver is Dictionary or typeof(resolver.get("matches"))!=TYPE_CALLABLE \
			or typeof(resolver.get("advance"))!=TYPE_CALLABLE or not resolver.matches.is_valid() \
			or not resolver.advance.is_valid() or not resolver.matches.call(ticket):
		return _bad("battle_progress_context")
	var step:Dictionary=resolver.advance.call(cached.state,frame)
	if not step.ok:
		return _bad("battle_frame_"+step.error)
	var pos: int = cached.frames.size()*ROW
	var name := _name(ticket)
	var path := _dir(root).get_current_dir().path_join(name)
	var file := FileAccess.open(path,FileAccess.READ_WRITE)
	if file == null:
		return _bad("battle_progress_write")
	var length := file.get_length()
	if length < pos or length >= pos+ROW:
		return _bad("battle_progress_stale")
	if pos > 0:
		file.seek(pos-HASH)
		if file.get_buffer(HASH) != cached.chain:
			return _bad("battle_progress_stale")
	# Remove only a fractional record, never a complete accepted tick.
	if length != pos and file.resize(pos) != OK:
		return _bad("battle_progress_tail")
	file.seek(pos)
	var payload := _encode(frame)
	var rolling := _sha(cached.chain+payload)
	var row := payload+rolling
	if phase.is_valid():
		file.store_buffer(payload)
		file.flush()
		if phase.call("battle_partial",name): return _bad("battle_progress_interrupted")
		file.store_buffer(rolling)
	else:
		file.store_buffer(row)
	file.flush()
	if file.get_error() != OK:
		return _bad("battle_progress_write")
	if phase.is_valid() and phase.call("battle_flushed",name):
		return _bad("battle_progress_interrupted")
	file.seek(pos)
	if file.get_buffer(ROW) != row or file.get_length() != pos+ROW:
		return _bad("battle_progress_readback")
	file.close()
	return {"ok":true,"state":step.state,"chain":rolling}
