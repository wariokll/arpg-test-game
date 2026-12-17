extends RefCounted
## Small, private presentation settings. A line append preserves unknown keys
## byte-for-byte, and never requires replacing a file on Windows. The game
## journal is a separate sibling namespace; no caller-supplied path is used.
const FILE := "visual_preferences.cfg"
const LOCK := "visual_preferences.lock"
const MAX_BYTES := 65536
const KEY := "reduced_effects"

static func _bad() -> Dictionary:
	return {"ok":false,"reduced":false}

static func _key_is_plain(k: String) -> bool:
	if k.is_empty() or k.length()>100: return false
	for c in k:
		if not "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-".contains(c):
			return false
	return true

static func _is_utf8(bytes: PackedByteArray) -> bool:
	var pending := 0
	var low := 0x80
	var high := 0xbf
	for byte: int in bytes:
		if pending>0:
			if byte<low or byte>high: return false
			pending-=1
			low=0x80
			high=0xbf
		elif byte<0x80:
			if byte<32 and byte not in [9,10,13]: return false
		elif byte>=0xc2 and byte<=0xdf:
			pending=1
		elif byte>=0xe0 and byte<=0xef:
			pending=2
			if byte==0xe0: low=0xa0 # No overlong byte sequences.
			if byte==0xed: high=0x9f # UTF-16 surrogate values are not UTF-8.
		elif byte>=0xf0 and byte<=0xf4:
			pending=3
			if byte==0xf0: low=0x90
			if byte==0xf4: high=0x8f # No scalars beyond U+10FFFF.
		else:
			return false
	return pending==0

static func _decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size()>MAX_BYTES: return _bad()
	if bytes.is_empty(): return {"ok":true,"reduced":false}
	# A partially appended or invalid UTF-8 record is never mistaken for a
	# complete setting. Don't try to repair or overwrite the user's file.
	if not _is_utf8(bytes): return _bad()
	var plain := bytes.get_string_from_utf8()
	if not plain.ends_with("\n"): return _bad()
	var reduced := false
	for raw: String in plain.split("\n"):
		var line := raw.trim_suffix("\r")
		for c in line:
			if c.unicode_at(0)<32 and c!="\t": return _bad()
		if line.strip_edges().is_empty() or line.strip_edges().begins_with("#") or line.strip_edges().begins_with(";"):
			continue
		var eq := line.find("=")
		if eq<1 or not _key_is_plain(line.left(eq).strip_edges()): return _bad()
		if line.left(eq).strip_edges()!=KEY: continue
		var value := line.substr(eq+1).strip_edges()
		if value not in ["true","false"]: return _bad()
		reduced = value=="true" # Last complete assignment wins.
	return {"ok":true,"reduced":reduced}

static func _read(root: DirAccess) -> Dictionary:
	if root==null or root.is_link(FILE) or root.dir_exists(FILE): return _bad()
	if not root.file_exists(FILE): return {"ok":true,"reduced":false,"size":0,"missing":true}
	var file := FileAccess.open("user://"+FILE,FileAccess.READ)
	if file==null or file.get_length()>MAX_BYTES: return _bad()
	var size := file.get_length()
	var raw := file.get_buffer(size)
	if raw.size()!=size: return _bad()
	var out := _decode(raw)
	out.merge({"size":size,"missing":false})
	return out

static func load_user_setting() -> Dictionary:
	return _read(DirAccess.open("user://"))

static func save_user_setting(reduced: bool) -> bool:
	var root := DirAccess.open("user://")
	if root==null or root.is_link(LOCK) or root.make_dir(LOCK)!=OK: return false
	var result := _append(root,reduced)
	var removed := root.remove(LOCK)==OK
	return result and removed

static func _append(root: DirAccess, reduced: bool) -> bool:
	var original := _read(root)
	if not original.ok: return false
	if not original.missing and original.reduced==reduced: return true
	var value := KEY+"="+("true" if reduced else "false")+"\n"
	var row := value.to_utf8_buffer()
	if original.size+row.size()>MAX_BYTES: return false
	var mode := FileAccess.WRITE if original.missing else FileAccess.READ_WRITE
	if root.is_link(FILE) or root.dir_exists(FILE): return false
	var file := FileAccess.open("user://"+FILE,mode)
	if file==null or file.get_length()!=original.size: return false
	file.seek_end()
	var written := file.store_buffer(row)
	file.flush()
	if not written or file.get_error()!=OK: return false
	file.close()
	var checked := _read(root)
	return checked.ok and checked.reduced==reduced and checked.size==original.size+row.size()
