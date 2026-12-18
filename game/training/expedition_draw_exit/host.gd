extends "res://ui/expedition_host/host.gd"
## Instantiated only by the proof runner, from its disposable fixture roots.
const DrawSession := preload("session.gd")
const DrawDesk := preload("desk.gd")
var _fixture_path := ""

func configure_fixture(dir: String) -> bool:
	if is_inside_tree() or not _fixture_path.is_empty() or not _fixture_scope(dir): return false
	_fixture_path=dir
	data_dir_override=dir
	return true

func _fixture_scope(dir: String) -> bool:
	if dir != dir.simplify_path() or not dir.is_absolute_path(): return false
	var fixtures := dir.get_base_dir()
	var run_root := fixtures.get_base_dir()
	if fixtures.get_file()!="test_profiles" or not run_root.get_file().begins_with("arpg-draw-exit."): return false
	var user := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var project := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
	if user.is_empty() or dir==user or dir.begins_with(user+"/"): return false
	# A packed project supplies no ordinary filesystem root for res://.
	if not project.is_empty() and (dir==project or dir.begins_with(project+"/")): return false
	var path := dir
	while path.get_base_dir()!=path:
		var parent := DirAccess.open(path.get_base_dir())
		if parent==null or parent.is_link(path.get_file()): return false
		path=path.get_base_dir()
	var d := Coordinator.Store._root(dir)
	return d!=null and not d.is_link("genesis") and d.file_exists("genesis")

func _open_fixture(dir: String) -> Dictionary:
	session=DrawSession.new()
	return session.open_session(dir,Items.copy_v1(),"local_player",[])

func _ready() -> void:
	# Compare the captured path before ANY access: the inherited override is
	# mutable and must never direct even a scope probe at another directory.
	if _fixture_path.is_empty() or data_dir_override!=_fixture_path or not _fixture_scope(_fixture_path):
		_show_problem("Нужна та же одноразовая проверочная копия похода.")
		return
	# No asynchronous gap, default save path, or preferences here.
	var loaded:=_open_fixture(_fixture_path)
	if not loaded.ok:
		_show_problem("Проверочная копия не открыта: "+str(loaded.error))
		return
	desk=Desk.instantiate()
	desk.set_script(DrawDesk)
	desk.visual_effects=visual_effects
	add_child(desk)
	desk.bind_session(session)
	desk.combat_requested.connect(_open_duel)
	visual_effects.changed.connect(_on_visual_effects_changed)
