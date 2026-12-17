extends RefCounted
## Presentation-only choice. Persistence is outside the game profile;
## test/preview hosts and failed preferences fall back to the current session.
signal changed(reduced: bool)
const Preferences := preload("res://ui/quarry/visual_preferences.gd")
var reduced := false
var _user_file := false
var _saved := false
var _attempted := false

func load_user_preferences() -> void:
	_user_file = true
	var setting := Preferences.load_user_setting()
	reduced = setting.reduced
	_saved = setting.ok

func toggle() -> void:
	reduced = not reduced
	_attempted = true
	_saved = _user_file and Preferences.save_user_setting(reduced)
	changed.emit(reduced)

func caption() -> String:
	var scope := " · на этот сеанс" if _attempted and not _saved else ""
	return "Вспышки и частицы: " + ("меньше" if reduced else "обычно") + scope

func hint() -> String:
	var scope := "Сохраняется между запусками." if _user_file and _saved else "Действует до выхода из игры."
	return scope+" Предупреждения об атаках не меняются."
