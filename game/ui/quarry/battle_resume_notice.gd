extends RefCounted
## UI guidance only: never inspects, unlocks, repairs or creates a profile.
const GUIDE := "Инструкция: game/core/expedition/BATTLE_RESUME.md."

static func describe(error: String, startup: bool) -> String:
	var intro := "Не удалось открыть профиль." if startup else "Итог боя не подтверждён."
	var backup := "Не заменяй профиль и не удаляй файлы. Сначала сделай полную резервную копию папки профиля."
	var text: String
	match error:
		"route_locked", "ledger_locked":
			text = intro + " Профиль заблокирован. Существующие сохранения не заменены.\n"
			text += "Если открыт другой экземпляр игры, сначала закрой его, затем открой тот же профиль снова.\n"
			text += "Если игра аварийно завершилась и все экземпляры уже закрыты, не снимай блокировку наугад. " + backup + " " + GUIDE
		"campaign_journal_incomplete", "campaign_projection_unconfirmed", "campaign_battle_incomplete":
			text = intro + " Не хватает подтверждённой записи экспедиции. Сохранение не изменено.\n" + backup
		"battle_progress_missing":
			text = intro + " Не найден файл с ходами начатого боя.\n"
			text += "Не начинай поход заново вместо восстановления. " + backup + " " + GUIDE
		"battle_progress_checksum", "battle_progress_length", "battle_progress_replay", "battle_progress_after_terminal", "battle_progress_mismatch":
			text = intro + " Запись хода не прошла проверку целостности.\n"
			text += "Не начинай поход заново вместо восстановления. " + backup + " " + GUIDE
		_:
			text = intro + " Закрой игру и открой тот же профиль снова.\n"
			text += "Если ошибка повторится, сделай полную резервную копию папки профиля. Не заменяй профиль и не удаляй файлы. " + GUIDE
	return text + "\nКод: " + error
