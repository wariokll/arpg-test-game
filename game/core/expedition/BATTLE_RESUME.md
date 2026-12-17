# Возобновление незаконченного боя v1

У начатого живого боя **нет бесплатного повтора с первого тика**. Coordinator под `route.lock` отмечает открытие конкретного challenge неизменяемым `battle_open` в существующей цепочке event/tip. Отдельный файл `battle_progress/<challenge>.frames` создаётся *до* публикации пометки. Он относится к одной попытке, фиксирует весь ввод в постоянных 46-байтовых строках (7 целых полей InputFrame и 32 байта контрольной цепочки SHA-256, привязанной к challenge). В route chain не создаётся событие для каждого тика.

- Дуэль сначала рассчитывает следующий тик, но применяет его на экране только после авторитетного `record_battle_frame`: повторная проверка в Core, контроль актуального tip и хвоста под тем же lock, дописывание, `flush` и контрольное чтение. Чужой challenge или более старый хвост не переписывает результат. Ошибка подтверждения закрывает арену, не оформляет гибель и не выдаёт награду.
- При запуске того же боя входные кадры заново проигрываются от исторического InitialState для этого ticket. Восстанавливаются HP, позиция, оружейные окна, эффекты и произвольное другое состояние Core, не доверяем сохранённому клиентом HP. Ввод продолжается с последующего номера. Повторно старые эффекты/звуки не запускаются. Если последний кадр уже был терминальным, Host сразу запрашивает обычное урегулирование, не предлагает переиграть исход. Терминальный запрос с открытым живым журналом обязан **точно** совпадать со всем подтверждённым завершённым префиксом.
- Короткая завершающая строка не могла дать подтверждения. Допустимо отбросить **только** эту неполную строку при записи следующего тика. Полная строка с несовпадающей контрольной суммой, распознанная пропажа файла или невозможный Core replay останавливают бой с ошибкой. Они не откатываются на начало. Восстановление завершённого старого похода не требует sidecar: подтверждённый route event уже хранит весь replay. Старые завершённые event/tip и обе Meta-головы не переписываются. Для старого незавершённого боя без `battle_open` прежняя версия не сохранила промежуточный ввод; новое приложение не может его восстановить, первый открытый в новой версии сеанс журналируется с тика 1.
- Это частное локальное хранилище, не серверный античит. Целенаправленное удаление уже принятых последних **целых** записей вместе с заменой файлов/кода, физический сбой диска и полное выключение питания не входят в доказанную гарантию. Не называть `flush`/контрольное чтение системным fsync. Формат 1 привязан к действующим полям InputFrame, Core и challenge; новая несовместимая боевая схема требует отдельной версии replay. Журналы пока не компактифицируются; максимальный файл одного боя — 165 600 байт при 3 600 тиках.

## Обрыв процесса внутри записи

Между тиками, когда блокировки нет, следующий запуск автоматически продолжает тот же бой. SIGKILL внутри критической секции может оставить `route.lock`; приложение **не забирает** ни чужую, ни осиротевшую блокировку автоматически. Закрыть все экземпляры, убедиться, что ни один процесс не работает с этим каталогом, создать его полную резервную копию. Только если оставшийся `route.lock` — пустой каталог от завершившегося процесса, переместить его из каталога профиля в отдельный карантин и открыть игру заново. Не удалять файлы прогресса, route event/tip или Meta. При повреждении целой записи разбирать или восстанавливать проверенную резервную копию; игры с новой пустой папкой не продолжают прежний поход.

## Проверка и задержка

`bash tests/battle_resume_check.sh` (Linux/Godot 4.8) останавливает четыре отдельных процесса через SIGKILL: между тиками, на половине строки, после flush целой строки до ACK и после уже принятого терминального тика до settlement. Проверяются точные HP/номер тика и полный восстановленный snapshot/префикс, потеря sidecar и порча целой строки, запрет переписи другой сессией, отказ от неподтверждённого визуального обновления, единственный терминальный расчёт. Legacy-проверки отдельно сравнивают точные SHA старых event/tip/challenge/Meta heads.

Задержка измерена вокруг подтверждения каждого из 240 тиков, с паузой до следующего интервала около 1/60 секунды. В одном облачном прогоне p50/p95/p99: 0,329/0,530/1,153 мс; максимум 1,616 мс, ни одного превышения 16,7 мс. В другом: 0,418/1,019/13,931 мс; максимум **18,281** мс, одно превышение бюджета. Это задержка для подтверждения записи, не FPS, и она может делить бюджет с Core и рендером. Нативный Windows/реальный диск, режим питания, FPS и влияние долгого профиля пока не проверены и остаются воротами, а не поводом пропускать подтверждение.

Повтор в объединённом дереве с новым HUD и тренировочной сценой: p50/p95/p99 0,474/1,408/3,097 мс, максимум **27,003** мс, одно превышение 16,7 мс. Это дополнительное наблюдение, не целевой Windows и не допуск производительности. Одиночные выбросы нельзя скрывать усреднением; если они воспроизводятся на целевом устройстве, стратегия подтверждения или фиксированный бюджет презентации требуют отдельной проверки без ослабления сохранности.

### Optional signature companion

A fresh Coordinator launch with an authorized, selected compatible relic is
stamped internally as `signature_stamp:{policy:"signature_geometry_v1"}`.
Before adding it, dispatch checks the original historical and prior
boss/threat-normalized command, then the exact already-stamped retry. Unknown
client stamps are rejected. Historical launches, off-origin or unequipped
items and neutral loadouts remain unstamped. Journal format, file replacement
policy, legacy event bytes, and per-tick tape layout are unchanged. Older
binaries do not understand new stamps: after a stamped launch, downgrade
fails closed rather than silently restoring the battle without its signature.

Authority revalidates the committed selected owned instances once per replayed
launch, checks their catalogue-derived rules, and exposes at most one matching
rule as `ticket.combat_rules={version:"signature_geometry_v1",ids:[rule]}`.
Only that active case adds the version and normalized IDs to the challenge
hash. The tape uses the existing challenge-seeded hash chain; all seven keys
of each InputFrame and all settlement fields are unchanged. The resumed Duel
and BattleProgress start from the same authoritative profile as the verifier.
A synthetic client ticket, rule ID, snapshot, or outcome cannot grant gear or
change the result. Numerical stats and HP upgrades are intentionally not part
of this mechanism.

`bash tests/expedition_signature_check.sh [mounted-pck] [previous-source]`
verifies an actual SIGKILL and exact resumed prefix, next visible/accepted
tick, immutable historical transcript, directional fan hit and authoritative
terminal settlement. The optional previous checkout is the source tree
before the signature launch stamp. A source/headless result is not native
gameplay feedback or a balance certification.
