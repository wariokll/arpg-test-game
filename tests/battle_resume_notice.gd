extends SceneTree
# UI copy/visibility + read-only repeat; pass one disposable empty temp directory.
const Main := preload("res://main.tscn")
const Notice := preload("res://ui/quarry/battle_resume_notice.gd")
var checks := 0
var failed := 0
var host: Node

func _initialize() -> void:
	call_deferred("_test")

func check(v: bool, label: String) -> void:
	checks+=1
	if not v:
		failed+=1
		printerr("FAIL Battle Resume Notice ",label)

func spawn(dir: String) -> void:
	host=Main.instantiate()
	host.data_dir_override=dir
	root.add_child(host)

func dispose() -> void:
	root.remove_child(host)
	host.free()

func press(id: String) -> void:
	var b: Button=host.desk._buttons.get(id)
	check(is_instance_valid(b) and not b.disabled,"interactive "+id)
	if is_instance_valid(b) and not b.disabled:
		b.pressed.emit()

func visible_text(n: Node) -> String:
	var words: String=""
	if n is Label and n.is_visible_in_tree():
		words=n.text+"\n"
	for child in n.get_children():
		words+=visible_text(child)
	return words

func manifest(path: String) -> Dictionary:
	var d:=DirAccess.open(path)
	d.include_hidden=true
	var entries: Dictionary={}
	for file in d.get_files():
		entries[file]=FileAccess.get_sha256(path.path_join(file))
	for sub in d.get_directories():
		entries[sub]=manifest(path.path_join(sub))
	return entries

func prepare_profile(dir: String) -> Dictionary:
	spawn(dir)
	if not is_instance_valid(host.desk):
		check(false,"fresh profile")
		return {}
	press("origin_counter")
	press("launch")
	var ref: Dictionary=host.session.view()
	press("room_"+ref.choices[0].id)
	press("fight")
	var duel: Control=host.active_duel
	if duel==null:
		check(false,"seeded arena")
		return {}
	duel.set_physics_process(false)
	check(duel.advance_seconds(duel.DT)==1,"one confirmed tick")
	return host.session.view()

func data_path(dir: String) -> String:
	var p:=dir.path_join("battle_progress")
	var names:=DirAccess.get_files_at(p)
	if names.size()!=1:
		check(false,"one seeded progress file")
		return ""
	return p.path_join(names[0])

func instructions(text: String, key: String, details: String) -> void:
	check(text.contains("Код: "+key),details+": error code visible")
	check(text.contains("резервную копию") and text.contains("BATTLE_RESUME.md"),details+": backup and manual guide visible")
	check(not text.contains("продолжи с последнего"),details+": no misleading instruction")
	check(not is_instance_valid(host.active_duel),details+": no new arena")

func _test() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty() or not DirAccess.get_directories_at(args[0]).is_empty():
		quit(2)
		return
	root.size=Vector2i(800,600)
	var base: String=args[0]
	for fault in ["startup_lock","active_lock","corrupt","missing"]:
		var dir:=base.path_join(fault)
		var expected:=prepare_profile(dir)
		if expected.is_empty(): quit(3); return
		match fault:
			"startup_lock":
				dispose()
				check(DirAccess.make_dir_absolute(dir.path_join("route.lock"))==OK,"private synthetic existing lock")
				var m:=manifest(dir)
				spawn(dir)
				await process_frame
				var words:=visible_text(host)
				instructions(words,"route_locked",fault)
				check(words.contains("другой экземпляр") and words.contains("не снимай блокировку наугад") and words.contains(dir),"startup lock actionable and exact profile path")
				check(not is_instance_valid(host.desk) and manifest(dir)==m,"startup lock unchanged, no replacement profile")
				dispose()
			"active_lock":
				var duel: Control=host.active_duel
				var state: Dictionary=duel.snapshot.duplicate(true)
				check(DirAccess.make_dir_absolute(dir.path_join("route.lock"))==OK,"private synthetic concurrent lock")
				var m:=manifest(dir)
				check(duel.advance_seconds(duel.DT)==0 and duel.snapshot==state,"locked write cannot publish tick or damage")
				var words:=visible_text(host)
				instructions(words,"route_locked",fault)
				check(words.contains("Итог боя не подтверждён") and words.contains("сначала закрой его"),"active lock actionable, no asserted defeat")
				check(host.session.view()==expected and manifest(dir)==m,"active lock leaves route and disk unchanged")
				dispose()
			"corrupt":
				dispose()
				var path:=data_path(dir)
				if path.is_empty(): quit(4); return
				var f:=FileAccess.open(path,FileAccess.READ_WRITE)
				f.seek(1)
				f.store_8(255)
				f.close()
				var m:=manifest(dir)
				spawn(dir)
				press("fight")
				var words:=visible_text(host)
				instructions(words,"battle_progress_checksum",fault)
				check(words.contains("не прошла проверку целостности"),"corrupt transcript explained")
				check(host.session.view()==expected and manifest(dir)==m,"corrupt file is not 'repaired' or replaced; no route progress")
				dispose()
			"missing":
				dispose()
				var path:=data_path(dir)
				if path.is_empty(): quit(4); return
				check(DirAccess.rename_absolute(path,base.path_join("quarantined-private.frames"))==OK,"quarantine private fixture only")
				var m:=manifest(dir)
				spawn(dir)
				await process_frame
				var words:=visible_text(host)
				instructions(words,"battle_progress_missing",fault)
				check(words.contains("Не найден файл с ходами"),"missing transcript explained distinctly")
				check(not is_instance_valid(host.desk) and manifest(dir)==m,"missing transcript is not recreated, disk unchanged")
				dispose()
	var other:=Notice.describe("battle_progress_interrupted",false)
	check(other.contains("открой тот же профиль") and other.contains("Код: battle_progress_interrupted"),"transient error directs same-profile re-open, not a new game")
	print("BATTLE RESUME NOTICE checks=%d failed=%d" % [checks,failed])
	quit(0 if failed==0 else 1)
