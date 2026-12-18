extends "res://ui/expedition_host/host.gd"
## Starting the explicit scene never reads or writes the normal user profile.
const WardStudy:=preload("res://training/ward_v1_trial/ward_kernel.gd")

func _ready()->void:
	if data_dir_override.is_empty():
		var id:=""
		for arg:String in OS.get_cmdline_user_args():
			if arg.begins_with("--profile=") and id.is_empty():
				id=arg.trim_prefix("--profile=")
			else:
				_show_problem("Укажите отдельное имя нового профиля: --profile=ward_study_example.")
				return
		if not WardStudy.profile_id_valid(id):
			_show_problem("Укажите отдельное имя нового профиля: --profile=ward_study_example.")
			return
		data_dir_override=ProjectSettings.globalize_path("user://quarry_earned_kit").path_join(id)
	var identity:=data_dir_override.simplify_path().get_file()
	if not WardStudy.profile_id_valid(identity):
		_show_problem("Укажите каталог нового ward_study_* или trail_study_* профиля.")
		return
	server_profile_id=identity
	server_ward_study=true
	super._ready()
