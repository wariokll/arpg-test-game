extends RefCounted
## Presentation-only, session-local choice. Owns no settings file, profile or
## input; changing modes takes neither a game tick nor a durable action.
signal changed(reduced: bool)
const TIP := "До выхода из игры. Предупреждения об атаках не меняются."
var reduced := false

func toggle() -> void:
	reduced = not reduced
	changed.emit(reduced)

func caption() -> String:
	return "Вспышки и частицы: " + ("меньше" if reduced else "обычно")
