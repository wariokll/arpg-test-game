extends "res://core/expedition/coordinator.gd"
## Keep ordinary recovery semantics and the accepted earned-kit manifest.
## Only the explicit Continue selection uses this non-repairing admission.

var _admitting := false

func open_committed(dir: String, raw: Dictionary, profile_id: String) -> Dictionary:
	_admitting=true
	var result := super.open_session(dir,raw,profile_id,[],true)
	_admitting=false
	if not result.ok:
		_state={}
		_route_seq=0
		_tip_file_sha=""
	return result

func _work(d: DirAccess, cmd: Dictionary, opening: bool, live_dispatch: bool) -> Dictionary:
	if not _admitting:
		return super._work(d,cmd,opening,live_dispatch)
	if not opening or live_dispatch or not cmd.is_empty():
		return _bad("campaign_open_only")
	# The parent's route lock is already held. Its only directory creation
	# during replay would be a missing ledger; never enter it on that branch.
	if not d.file_exists("genesis") or not d.file_exists(_entry(0,"tip")) \
			or not d.dir_exists("ledger") or d.is_link("ledger"):
		return _bad("campaign_journal_incomplete")
	var result := super._work(d,cmd,opening,live_dispatch)
	if not result.ok:
		if result.error in ["genesis_write","genesis_tip_unconfirmed","tip_recovery_unconfirmed"]:
			return _bad("campaign_journal_incomplete")
		return result
	if _state.phase=="battle" and _state.get("open_battle","")==_state.challenge:
		var ticket := A.ticket(_state)
		var frames := Progress.read(d,ticket)
		if not frames.ok: return frames
		# Normal WAL recovery permits a fractional, not-yet-acknowledged
		# suffix. Admission must be a complete cold read, not promise repair.
		var folder := Progress._dir(d)
		if folder==null: return _bad("battle_progress_missing")
		var f := FileAccess.open(folder.get_current_dir().path_join(Progress._name(ticket)),FileAccess.READ)
		if f==null or f.get_length()!=frames.frames.size()*Progress.ROW:
			return _bad("campaign_battle_incomplete")
	return result

func _write(d: DirAccess, name: String, data: Dictionary) -> bool:
	# Block all route writes while the existing reader validates history,
	# including its normal forward recovery of an unmarked final event.
	return false if _admitting else super._write(d,name,data)

func _sync(init: Dictionary, ops: Array, s: Dictionary, can_initialize: bool) -> Dictionary:
	if not _admitting:
		return super._sync(init,ops,s,can_initialize)
	var verified := Store.load(_root.path_join("ledger"))
	if not verified.ok:
		return _bad("campaign_projection_unconfirmed" if verified.error=="empty" else "ledger_"+str(verified.error))
	if not _typed_equal(verified.head,_heads(s)):
		return _bad("campaign_projection_unconfirmed")
	return {"ok":true}
