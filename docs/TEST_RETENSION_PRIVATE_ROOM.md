# Private playable Retension room

An isolated practice entry after the independently verified first-lift camp. Not part of ordinary gear, learned skills, a battle ticket or a journal writer. No loot, settlement, native spend, automatic loadout or retry in an existing arena. Each explicit entry creates a new scratch fight; closing disposes its only volatile Retension use and restores the same camp.

The existing private camp Host requires a second explicit opt-in before mounting. It rechecks the old visible review against the same trusted current Coordinator, exact seven-event return and actual Trapper origin, and requires Trapper selected in the camp. The arena uses exactly the frozen naked T0 Quarry t0 initial snapshot already verified on the actual `knowledge_lab_trapper / study_trapper_206102 / breach` journal in the [expiry proof](TEST_RETENSION_ORIGINAL_EXPIRY.md). It recreates the canonical bytes and compares the exact initial hash and corrected rule hash, rather than accepting a user-selected board, seed, rank, snapshot, alternate source directory or arbitrary live ticket. Practice has provenance for **both** the current real camp and the previously verified comparator opening; it is not the player's next expedition. No external files are written or needed by the room.

Frozen controls: C/RB edge requests only optional Retension; N/LB advances one fixed tick when paused; T/Start toggles clock; Esc/controller Back exits, while B remains ordinary Dash. Standard E/Y Mine, F/A Light, Space/B Dash, sticks/keyboard movement feed only the private practice reducer. The room starts paused so the lab clock can be read; in normal operation players can run or pause it, and can step old/new geometry without assuming a human can press on one exact 60 Hz tick. The arena is read-only art; the validated Bound owns contacts, original expiry, normal clocks and sole use. Overlay is actual destination plus short accepted move trace (not a second mine), HUD shows current tick, arm and original expiry, a no-contact trap before spending, and actual HP/damage events.

The test follows real keyboard/controller inputs through the same mounted scene: bounded acquired camp with no random item requirement, early/no lift/wrong role/stale/foreign device negatives, +6 matched same-prefix transfer vs no transfer, a late transfer forfeits 6, t122 no-contact before fixed t131 expiration, no journal changes or existing combat entering when closing. Exact scope and private constraints, Linux local only.

## Result

A fresh no-debug ordinary Trapper played their first fight, retained whatever item was first offered, confirmed the lift and entered ordinary camp. The optional card mounted the separate arena only from the rechecked receipt. Early beacon knowledge alone (cancelled lift), a genuinely returned Counter even after changing the menu choice, incorrect displayed tip/origin, an active cooperative source lock, a stale button after lock removal, and an unprepared standalone scene all failed closed. While mounted, the hidden ordinary desk rejects direct dispatch and no real main Duel is started. In six disposable runs Esc/Back freed the old arena, restored the camp action as focus, and preserved the original journal/file hashes and exact seven-event camp tip. An untouched read-only desk still passes its prior 51 checks with no practice button.

At 800×600/960×640 in the headless viewport, synthesised actual right-stick/movement and RB produced the same armed-mine transfer in the corrected actual T0 board: y91 off-axis (x91,y91) → (x141,y45) after the matching t1–9 inputs, a single local mine, arm t18, expiry t131, genuine **+6** at t32. The unchanged ownership, hidden desk and ordinary hazard did not act as combat controls. With early RB omitted, same input frames elsewhere and 0 mine damage. In a separate pair C on t31 moved a correctly aligned mine out of its contact timing (new arm t39), causing genuine **−6** relative to no retension at t31. t122 showed no-contact before pressing and refused without spending; t131 expired in the original Core; t132 could not revive the absent device. An actual held/repeated C across the first arm did not schedule a later transfer. A real release and later fresh edge did. Foreign pad input and a keyboard echo did not enqueue anything.

Both source and Linux PCK passed **286 checks** with equal gameplay/renderer/control records after removing only the deliberately random camp receipt metadata; reconciled gameplay SHA-256 `bcb80ad88c19c3f6a5e38b7bc7825877c9f5ba0291dcad43d11506c7618db266`. Complete receipts: source `c0b777d7e225f2a276846cb489298f1d8f46483278f64d7751b90cf09c874a52`, packed `73d53f916123f572bcc17cdc4e9ca5903b0c0014640f53fd9704fa2a4111fd1e`. The unmodified expiry mechanism passes 4,618 controls on the composed checkout; Gate90 and legacy24 also pass. This is not a Windows or physical-controller test, a screenshot/legibility review or a claim that people ought to play at these engineered ticks.

## Reproduce

From the checkout (Godot 4.8, fresh writable folders outside the project):
```bash
work="$(mktemp -d)"
mkdir "$work/source" "$work/pack" "$work/draft"
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_retension_camp_bridge.gd" -- "$work/draft"
godot --headless --path game --script "$PWD/tests/study_retension_private_room.gd" -- "$work/source"
godot --headless --path game --export-pack 'Linux pack smoke' "$work/quarry.pck"
godot --headless --main-pack "$work/quarry.pck" --script "$PWD/tests/study_retension_private_room.gd" -- "$work/pack"
```

A trusted harness mounts the same private Host after `configure_private_review(private_empty_directory, private_profile_id)` and `enable_private_retension_room()`. The directory accepted at configuration time is pinned; there is no directory selector, document access, native bridge or production menu. The Room scene alone cannot play, so opening the .tscn without a host is not a shortcut around admission. Actual fresh trials have no save/resume state; a later product incarnation must pin its learned slot and persist spending/expiry under its own authority before asking for release acceptance.
