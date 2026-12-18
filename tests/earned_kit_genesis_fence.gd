extends SceneTree
# Caller supplies one closed disposable profile from the other reader.
const Co:=preload("res://core/expedition/coordinator.gd")
const Cat:=preload("res://core/items/item_resource.gd")
func snapshot(path:String)->Dictionary:
	var out:={}
	for file in DirAccess.get_files_at(path):
		out[file]=FileAccess.get_sha256(path.path_join(file))
	for folder in DirAccess.get_directories_at(path):
		out[folder]=snapshot(path.path_join(folder))
	return out
func _initialize()->void:
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=1 or not argv[0].is_absolute_path() or argv[0].simplify_path()!=argv[0] or not DirAccess.dir_exists_absolute(argv[0]):
		quit(2);return
	var b:=snapshot(argv[0])
	var genesis:Variant=bytes_to_var(FileAccess.get_file_as_bytes(argv[0].path_join("genesis")))
	if b.is_empty() or not genesis is Dictionary or b.get("battle_progress",{}).is_empty():
		quit(2);return
	var c:=Co.new()
	var result:=c.open_session(argv[0],Cat.copy_v1(),genesis.data.profile_id,[],true)
	var after:=snapshot(argv[0])
	if result.get("error")!="genesis_mismatch" or b!=after or c.view().ok:
		printerr("unsafe experimental generation fallthrough ",result)
		quit(1);return
	var flat_count:int=b.size()+b.get("battle_progress",{}).size()+b.get("ledger",{}).size()-2
	print("EARNED KIT incompatible ",genesis.data.format," no-write files=",flat_count)
	quit()
