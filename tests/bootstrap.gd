extends SceneTree

func _initialize() -> void:
	call_deferred("_probe")

func _probe() -> void:
	var scene := load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	if scene == null:
		push_error("bootstrap: application scene unavailable")
		quit(1)
		return
	var instance := scene.instantiate()
	root.add_child(instance)
	if instance.name != &"Bootstrap" or not instance.is_inside_tree():
		push_error("bootstrap: application scene did not enter the tree")
		quit(1)
		return
	print("BOOTSTRAP PASS")
	quit(0)
