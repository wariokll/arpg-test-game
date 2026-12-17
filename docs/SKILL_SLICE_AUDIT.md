# Player-action inventory and first skill lab

Baseline: product commit `c74a069`; only the normal-campaign controls map counts toward the ~20 distinct active skills in the vertical slice. A button can share a slot depending on class; the count is unique intentional actions, not buttons per class, names in JSON, or different output effects.

| Source at baseline | IDs | Count toward selectable player actions |
|---|---|---|
| InputAdapter emits and C.step accepts at a player's command | light, dash, guard (counter), mine (trapper; command PLACE) | **4 uniquely, 3 on either class** |
| Outcome of an existing input | riposte: light inside a successful parry window | 0 extra independently selectable; distinct conditional follow-up |
| Catalogue only at baseline | shove; definition and effect exist but no accepted input | 0 |
| Enemy telegraphs | sentinel_slam, thread_lane, quarry_crosscut, quarry_impale | 0 regardless of enemy scheduler coverage |
| Isolated item rules | counterpulse, trap_fan | 0; modifications of riposte/mine are not player-selected active skills |

That accounts for all ten records of `data/skills/slice.json`: four actual player commands, one follow-up, one previously catalogue-only entry, four enemy entries. The production input guard is `game/core/combat/fixture_combat.gd::_validate_frame`; per-class binding selection is `game/ui/duel/duel_input.gd::frame`. No seventh/eighth ability is counted by adding the two classes' three actions together.

## Play the isolated pair (not in the expedition)

From the repository root, `godot --path game res://training/skill_pair/lab.tscn`. The usual movement, aim, attack, dash and class skill still work. Press **C / gamepad RB** for the selected class's extra action; switch class with **1/2 / Back**, retry with **R / Start**. No inventory or ledger is read or written. No `project.godot`, campaign scene, canonical frame validator, item, or expedition authority was changed. The simulated training protocols cannot issue a route ticket. JSON parameters are in `game/training/skill_pair/pair.json`; a training-only preview reflects the same geometry/state as the effect.

- **Страж — Сдвиг щитом (shove)**: pushes a nearby, uncommitted opponent out of striking distance with no damage. Landing point is clamped to arena bounds; a boss or a committed warning cannot be moved. A charge of 3 funds one attempt; a mistimed/backward swing still spends it. A genuine parry refills it, not just pressing guard. The control trades free damage and immediate reach for time to reposition. Readable cue: a line ending at the predicted position rather than a damage area.
- **Ловчий — Возвратная нить (return_thread)**: place an anchor at the actual location, then recast before expiry to return. No damage, immunity or cancelled enemy warning. The same return command can dodge a committed hit outside the anchor or take the hit by jumping back into it. Unused anchors expire and enter cooldown: they cannot be refreshed forever. Readable cue: a point joined to the current player position.

The lab pair deliberately remains **two training mechanics, zero new accepted route commands**. It does not claim human feel, profile contribution, or a full vertical slice.

## Paired test plan

Run `godot --headless --path game --editor --import --quit`, then `godot --headless --path game --script ../tests/skill_pair_lab.gd`. The test uses authoritative baseline fixture movement/hazards and advances at fixed 60 Hz. No test depends on wall clock or changes an existing save.

1. For 30 unmodified steps, canonical duel snapshots are byte-identical to Core. Invalid input cannot spend a charge.
2. Same reachable approach state: normal attack deals damage; shove deals none but delays the enemy's warning and sacrifices next-tick reach. Aim away and lose the charge. Pushing during an already committed warning cannot move its zone. Confirm real parry refunds.
3. Two matched hazard traces: place an anchor, lead the warning elsewhere, recall on the active tick and compare to no recall; then leave the warning at the anchor, move out and make the same comparison. Sign of the outcome reverses without iframes. Check cooldown, expiry/exclusive boundary, input state unchanged and same replay.
4. Instantiate the actual scene: keyboard places anchor, held input never auto-recasts, gamepad recalls it, guide and overlay follow state, ticket is rejected.

## Next candidate pair (now in isolated design drills; not in the live route)

| Candidate | New tactical decision (not a numerical variant) | Required counterexample before activation |
|---|---|---|
| Страж: «Долг камня» | Voluntarily bank a confirmed block and spend it later to interrupt one *uncommitted* approach, at the explicit opportunity cost of the immediate riposte. Different from shove: position stays unchanged, bank must be earned. | A short enemy recovery where the immediate six-damage riposte finishes the fight, while banking prolongs it; committed boss windows remain unmodified. If proxy policy reduces to “always bank”, reject. |
| Ловчий: «Ложный след» | Lay a single-use decoy that can alter the *next target choice* for one enemy warning. It cannot change a lock already telegraphed; no trap damage and no reposition for the player. | A poorly placed decoy draws the strike across the player's intended path; an already locked warning remains identical. No new target if no valid new enemy intent. |

Before either pair counts for the vertical slice, integrate explicit versioned authority replay/loadout, discoverable player bindings and safe old-run replay; test ordinary and boss routes with both input modes and run the independent counter-policy balance/readability gates. Training-only tests do not replace these steps.

The subsequent [ruleset proposal](SKILL_RULESET_PROPOSAL.md) documents the two executable drills and preserves the distinction between training, design proofs and actual campaign availability.
