extends RefCounted

# Single cooperating writer; Linux process-crash boundary, NOT power-loss durable.
const Meta := preload("res://core/meta/expedition.gd")
const LOCK := "writer.lock"
const VERSION := "checkpoint_v1"
const BOUND := 16 * 1024 * 1024
const MAX_GENERATIONS := 999999999
const SUFFIXES := ["profile", "run", "commit", "pending"]

static func _error(reason: String, last_complete: Dictionary = {}) -> Dictionary:
	var result := {"ok":false, "error":reason}
	if not last_complete.is_empty():
		result.last_complete = last_complete
	return result

static func _root(root: String) -> DirAccess:
	if not root.is_absolute_path() or root.begins_with("res://") or root.begins_with("user://") or root != root.simplify_path():
		return null
	var project := ProjectSettings.globalize_path("res://../").simplify_path().trim_suffix("/")
	if root == project or root.begins_with(project + "/"):
		return null
	var parent := DirAccess.open(root.get_base_dir())
	if parent == null or parent.is_link(root.get_file()):
		return null
	var dir := DirAccess.open(root)
	if dir != null:
		dir.include_hidden = true
	return dir

static func _name(generation: int, part: String) -> String:
	return "%09d.%s" % [generation,part]

static func _sha(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

static func _hex(value: Variant) -> bool:
	if not value is String or value.length() != 64:
		return false
	for i in value.length():
		if not "0123456789abcdef".contains(value[i]):
			return false
	return true

static func _read(dir: DirAccess, name: String) -> PackedByteArray:
	if dir.is_link(name) or not dir.file_exists(name):
		return PackedByteArray()
	var file := FileAccess.open(dir.get_current_dir().path_join(name),FileAccess.READ)
	if file == null:
		return PackedByteArray()
	var size := file.get_length()
	if size <= 0 or size > BOUND:
		file.close()
		return PackedByteArray()
	var contents := file.get_buffer(size)
	file.close()
	return contents if contents.size() == size else PackedByteArray()

static func _write(dir: DirAccess, name: String, bytes: PackedByteArray) -> bool:
	# Names are never opened in truncating mode if already present. Only the
	# mkdir lock holder can publish here; the directory must otherwise be private.
	if bytes.is_empty() or bytes.size() > BOUND or dir.is_link(name) or dir.file_exists(name) or dir.dir_exists(name):
		return false
	var file := FileAccess.open(dir.get_current_dir().path_join(name),FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var complete := file.get_error() == OK
	file.close()
	return complete and _read(dir,name) == bytes

static func _valid_pair(profile: Variant, run: Variant) -> bool:
	if not Meta._valid_slot(profile,Meta.PS) or not Meta._valid_slot(run,Meta.RS):
		return false
	var p: Dictionary = profile.payload
	var r: Dictionary = run.payload
	return Meta._id(p.get("id")) and p.get("id") == r.get("owner") and r.get("profile_head") == profile.content_id and r.get("journal") is Dictionary

static func _generation(dir: DirAccess, g: int, prior: String) -> Dictionary:
	var m_bytes := _read(dir,_name(g,"commit"))
	if m_bytes.is_empty():
		return _error("commit_unreadable")
	if m_bytes.size() <= 64:
		return _error("marker_checksum")
	var encoded := m_bytes.slice(64)
	if m_bytes.slice(0,64).get_string_from_ascii() != _sha(encoded):
		return _error("marker_checksum")
	var marker: Variant = bytes_to_var(encoded)
	if not Meta._shape(marker,["schema","generation","prior","profile_sha","run_sha","receipt"]) 			or marker.schema != VERSION or not marker.generation is int or marker.generation != g 			or marker.prior != prior or not _hex(marker.profile_sha) or not _hex(marker.run_sha) 			or not marker.receipt is Dictionary:
		return _error("commit_metadata")
	var p_bytes := _read(dir,_name(g,"profile"))
	var r_bytes := _read(dir,_name(g,"run"))
	if p_bytes.is_empty() or r_bytes.is_empty() or _sha(p_bytes) != marker.profile_sha or _sha(r_bytes) != marker.run_sha:
		return _error("snapshot_hash")
	var profile: Variant = bytes_to_var(p_bytes)
	var run: Variant = bytes_to_var(r_bytes)
	if not _valid_pair(profile,run) or run.revision != g or profile.revision > run.revision:
		return _error("snapshot_pair")
	var receipt: Dictionary = marker.receipt
	if g == 0:
		if not receipt.is_empty() or run.payload.get("stage") != "hub" or not run.payload.journal.is_empty():
			return _error("genesis_receipt")
	else:
		var journal_entry: Variant = run.payload.journal.get(receipt.get("op_id"))
		if not journal_entry is Dictionary or journal_entry.get("receipt") != receipt 				or receipt.get("run_rev") != g or receipt.get("profile_rev") != profile.revision 				or receipt.get("profile_id") != profile.payload.id or receipt.get("run_id") != run.payload.get("id"):
			return _error("commit_receipt")
	return {"ok":true,"generation":g,"marker_sha":_sha(m_bytes),"profile":profile,"run":run,
		"head":[profile.content_id,run.content_id],"receipt":receipt}

static func _scan(dir: DirAccess) -> Dictionary:
	var found := {}
	var highest := -1
	for name in dir.get_files():
		var bits := name.split(".")
		if bits.size() != 2 or bits[0].length() != 9 or not bits[0].is_valid_int() 				or not bits[1] in SUFFIXES or dir.is_link(name):
			return _error("unexpected_entry")
		var number := int(bits[0])
		if number < 0 or name != _name(number,bits[1]):
			return _error("unexpected_entry")
		if not found.has(number):
			found[number] = []
		found[number].append(bits[1])
		highest = maxi(highest,number)
	var output := {}
	var prior := ""
	for g in range(highest + 1):
		var parts: Array = found.get(g,[])
		if not "commit" in parts:
			return _error("incomplete_generation" if g == highest else "generation_gap",output)
		if "pending" in parts:
			return _error("pending_with_commit",output)
		var candidate := _generation(dir,g,prior)
		if not candidate.ok:
			return _error(candidate.error,output)
		if g > 0 and (candidate.profile.payload.id != output.profile.payload.id 				or candidate.profile.revision < output.profile.revision 				or candidate.profile.revision > output.profile.revision + 1 				or (candidate.profile.revision == output.profile.revision and candidate.profile.content_id != output.profile.content_id)):
			return _error("profile_chain",output)
		output = candidate
		prior = output.marker_sha
	for name in dir.get_directories():
		if name != LOCK or dir.is_link(name):
			return _error("unexpected_entry",output)
	return _error("empty") if output.is_empty() else output

# A recovery diagnostic. Even while a lock exists it can show the last whole
# independently verified pair; do not consume it as authoritative/a write base.
static func inspect(root: String) -> Dictionary:
	var dir := _root(root)
	if dir == null:
		return _error("private_root_required")
	var result := _scan(dir)
	result.lock_present = dir.dir_exists(LOCK) or dir.is_link(LOCK)
	return result

static func load(root: String) -> Dictionary:
	var diagnostic := inspect(root)
	if diagnostic.get("lock_present",false):
		return _error("locked")
	# Do not silently fall back and rewrite after a missing/corrupt tail.
	if not diagnostic.ok:
		return _error(diagnostic.error)
	return diagnostic

static func _publish(dir: DirAccess, previous: Dictionary, profile: Dictionary, run: Dictionary, receipt: Dictionary, phase: Callable) -> Dictionary:
	var g: int = run.revision
	if g < 0 or g > MAX_GENERATIONS:
		return _error("store_full")
	for ext in SUFFIXES:
		var target := _name(g,ext)
		if dir.is_link(target) or dir.file_exists(target) or dir.dir_exists(target):
			return _error("target_exists")
	var p_bytes := var_to_bytes(profile)
	var r_bytes := var_to_bytes(run)
	var marker := {"schema":VERSION,"generation":g,"prior":previous.get("marker_sha",""),
		"profile_sha":_sha(p_bytes),"run_sha":_sha(r_bytes),"receipt":receipt}
	var encoded := var_to_bytes(marker)
	var m_bytes := _sha(encoded).to_ascii_buffer() + encoded
	if p_bytes.size() > BOUND or r_bytes.size() > BOUND or m_bytes.size() > BOUND:
		return _error("snapshot_too_large")
	if not _write(dir,_name(g,"profile"),p_bytes):
		return _error("profile_write")
	if phase.is_valid():
		phase.call("after_profile")
	if not _write(dir,_name(g,"run"),r_bytes):
		return _error("run_write")
	if not _write(dir,_name(g,"pending"),m_bytes):
		return _error("pending_write")
	if phase.is_valid():
		phase.call("before_marker")
	if dir.rename(_name(g,"pending"),_name(g,"commit")) != OK:
		return _error("marker_publish")
	if phase.is_valid():
		phase.call("after_marker")
	return _generation(dir,g,marker.prior)

static func _unlock(dir: DirAccess, result: Dictionary) -> Dictionary:
	if dir.remove(LOCK) != OK:
		return _error("unlock_failed")
	return result

# Root must be an existing, private directory dedicated only to this store.
# 'phase' is an optional test instrumentation hook, never in serialized data.
static func initialize(root: String, pair: Dictionary, phase: Callable = Callable()) -> Dictionary:
	var dir := _root(root)
	if dir == null:
		return _error("private_root_required")
	if not _valid_pair(pair.get("profile"),pair.get("run")) or pair.profile.revision != 0 			or pair.run.revision != 0 or pair.run.payload.get("stage") != "hub" or not pair.run.payload.journal.is_empty():
		return _error("invalid_genesis")
	if dir.make_dir(LOCK) != OK:
		return _error("lock_unavailable")
	var existing := _scan(dir)
	if existing.get("error") != "empty":
		return _unlock(dir,_error("not_empty"))
	return _unlock(dir,_publish(dir,{},pair.profile,pair.run,{},phase))

static func commit(root: String, raw: Dictionary, op: Dictionary, expected_heads: Array, phase: Callable = Callable()) -> Dictionary:
	var dir := _root(root)
	if dir == null:
		return _error("private_root_required")
	if dir.make_dir(LOCK) != OK:
		return _error("lock_unavailable")
	var current := _scan(dir)
	if not current.ok:
		return _unlock(dir,_error(current.error))
	var plan := Meta.propose(raw,current.profile,current.run,op)
	if not plan.ok:
		return _unlock(dir,_error(plan.error))
	if plan.retry:
		# A retry returns the prior receipt and current generations, no writes.
		current.receipt = plan.receipt
		current.retry = true
		return _unlock(dir,current)
	if expected_heads != current.head or not Meta.matches_base(current.profile,current.run,plan):
		return _unlock(dir,_error("stale_heads"))
	var committed := _publish(dir,current,plan.profile,plan.run,plan.receipt,phase)
	if committed.ok:
		committed.retry = false
	return _unlock(dir,committed)
