extends RefCounted
## Private one-arena proof. Reuses Coordinator's non-replacing record writer;
## nothing here participates in ordinary journal projection or settlement.
const Opening:=preload("room_opening.gd")
const Study:=Opening.Study
const Camp:=Opening.Camp
const Co:=Study.Co
const A:=Opening.A
const R:=Opening.R
const Gate:=Study.Gate
const VERSION:="quarry-private-retension-journal/1"
const ROOT_NAME:="retension_wal"
const LIMIT:=160
const NAME:="genesis"
const LOCK:="route.lock"
const PENDING:="route.pending"

class Session extends RefCounted:
	var _dir:String
	var _camp:Co
	var _scope:Dictionary
	var _bound:Study.Bound
	var _rules:Co
	var _head:Dictionary
	var _names:PackedStringArray
	var _blocked:=false

	func _init(path:String,camp:Co,scope:Dictionary,bound:Study.Bound,pin:Dictionary,names:PackedStringArray)->void:
		_dir=path
		_camp=camp
		_scope=scope.duplicate(true)
		_bound=bound
		_head=pin.duplicate()
		_names=names
		_rules=Co.new()
		_rules._root=path

	func context()->Dictionary:return _scope.duplicate(true)
	func view()->Dictionary:return _bound.view()
	func preview(aim:Vector2i)->Dictionary:return _bound.preview(aim)
	func receipt()->Dictionary:return _head.duplicate()
	func blocked()->bool:return _blocked

	func step(frame:Variant)->Dictionary:
		if _blocked:return R.bad("retension_journal_blocked")
		if _head.seq>=LIMIT:return R.bad("retension_journal_limit")
		if not _camp_current(_camp,_scope):return R.bad("retension_journal_camp_moved")
		var trial:=_bound.fork()
		var result:=trial.step(frame)
		if not result.ok:return result
		var d:=_root(_camp,_dir)
		if not Gate._stable_directory(d) or d.make_dir(LOCK)!=OK:
			_blocked=true
			return R.bad("retension_journal_busy")
		var next:=_name(_head.seq+1)
		var prev:=Gate._record(d,NAME if _head.seq==0 else _name(_head.seq),65536)
		var data:=_row(_scope,_head,frame,result)
		var dirs:=d.get_directories()
		var names:=d.get_files()
		names.sort()
		var good:bool=R.Typed._typed_equal(Array(dirs),[LOCK]) and R.Typed._typed_equal(names,_names) \
			and prev.get("digest")==_head.tip and _camp_current(_camp,_scope) \
			and _rules._write(d,next,data)
		var written:=Gate._record(d,next,65536) if good else {}
		var released:=d.remove(LOCK)==OK
		if not released or not R.Typed._typed_equal(written.get("data"),data):
			_blocked=true
			return R.bad("retension_journal_unconfirmed")
		# Do not advance the admitted in-memory state before disk verification.
		_head={"seq":_head.seq+1,"tip":written.digest}
		_names.append(next)
		_names.sort()
		_bound=trial
		return result

	static func _name(seq:int)->String:return "%06d.frame"%seq

	static func _row(scope:Dictionary,pin:Dictionary,frame:Dictionary,applied:Dictionary)->Dictionary:
		return {"version":VERSION,"scope_sha":A.digest(scope),"seq":pin.seq+1,"prev":pin.tip,
			"frame":frame,"step_sha":A.digest(applied)}

	static func _camp_current(co:Co,scope:Dictionary)->bool:
		if co==null or co._route_seq!=Camp.CUT or co._tip_file_sha!=scope.get("camp_tip"):return false
		var d:=Co.Store._root(co._root)
		if not Camp._exact_cut(d):return false
		var t:=Gate._record(d,Gate._name(Camp.CUT,"tip"),65536)
		return t.get("file_sha")==scope.camp_tip

	static func _root(co:Co,path:String)->DirAccess:
		if co==null or co._root==path or co._root.get_base_dir()!=path.get_base_dir() or path.get_file()!=ROOT_NAME:
			return null
		var user:=ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
		var cursor:=path
		if cursor==user or cursor.begins_with(user+"/"):return null
		while cursor.get_base_dir()!=cursor:
			var p:=DirAccess.open(cursor.get_base_dir())
			if p==null or p.is_link(cursor.get_file()):return null
			cursor=cursor.get_base_dir()
		return Co.Store._root(path)

static func _name(seq:int)->String:return Session._name(seq)

## null = trusted supervisor explicitly supplied a new empty separate folder.
## Any resume requires a last confirmed receipt kept OUTSIDE this journal.
static func open(co:Co,review:Variant,path:String,version:Variant,pin:Variant)->Dictionary:
	if not R.Typed._typed_equal(version,VERSION):return R.bad("retension_journal_version")
	if pin!=null and (not R.exact_keys(pin,["seq","tip"]) or not pin.seq is int or pin.seq<0 \
		or pin.seq>LIMIT or not R.hex64(pin.tip)):return R.bad("retension_journal_pin")
	var d:=Session._root(co,path)
	if not Gate._stable_directory(d) or not d.get_directories().is_empty():return R.bad("retension_journal_root")
	var admitted:=Opening.issue(co,review)
	if not admitted.ok:return admitted
	var scope:Dictionary=admitted.source.duplicate(true)
	scope.merge({"format":VERSION,"ephemeral":false,"bounded_frames":LIMIT,"practice_journal":true},true)
	var first:={"version":VERSION,"scope":scope}
	if pin==null:
		if not d.get_files().is_empty() or d.make_dir(LOCK)!=OK:return R.bad("retension_journal_not_empty")
		var writer:=Co.new()
		writer._root=path
		var wrote:=Session._camp_current(co,scope) and d.get_files().is_empty() and writer._write(d,NAME,first)
		var released:=d.remove(LOCK)==OK
		if not released or not wrote:return R.bad("retension_journal_open_unconfirmed")
	var genesis:=Gate._record(d,NAME,65536)
	if not R.Typed._typed_equal(genesis.get("data"),first):return R.bad("retension_journal_scope")
	var known:=PackedStringArray([NAME])
	var cursor:={"seq":0,"tip":genesis.digest}
	var bound:=Study.Bound.new(admitted.initial,scope)
	var final:={}
	var frame:={}
	for seq:int in range(1,1+(0 if pin==null else int(pin.seq))):
		var name:=Session._name(seq)
		var row:=Gate._record(d,name,65536)
		if row.is_empty() or not row.data.get("frame") is Dictionary:return R.bad("retension_journal_gap")
		frame=row.data.frame
		final=bound.step(frame)
		if not final.ok or not R.Typed._typed_equal(row.data,Session._row(scope,cursor,frame,final)):
			return R.bad("retension_journal_replay")
		cursor={"seq":seq,"tip":row.digest}
		known.append(name)
	known.sort()
	var files:=d.get_files()
	files.sort()
	if not R.Typed._typed_equal(files,known) or not d.get_directories().is_empty() or not Gate._stable_directory(d) \
		or (pin!=null and not R.Typed._typed_equal(cursor,pin)) or not Session._camp_current(co,scope):
		return R.bad("retension_journal_head")
	return {"ok":true,"journal":Session.new(path,co,scope,bound,cursor,known),"last_frame":frame,
		"last_events":final.get("events",[]),"last_study":final.get("study",{})}
