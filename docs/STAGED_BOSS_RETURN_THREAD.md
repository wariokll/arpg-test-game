# One genuinely new action against the actual Quarry boss: Return Thread

This is an explicit *staged test*, not an expedition feature. The pure adapter uses the original two-phase Quarry boss in the original Core reducer and catalog, under both threats. Its distinct manifest binds rules, ordered V2 slots, and the original catalog checksum. It accepts only Trapper and optional Mine/Return Thread, plus unchanged common inputs. It neither imports a launcher nor writes to inventory, files, progression, profile, or a battle journal. Older staged manifests and V1 frames are not reinterpreted.

**Return Thread**: pay two charge to place a point at the actual player position. 8 ticks later it can be recalled until its exclusive 78th-tick expiry. Recall places the player at exactly the pinned point before the existing reducer evaluates movement/hazard. Only a successful recall replaces ordinary move input; planting or an unavailable press preserves it. A detached next-tick projection applies expiration before evaluating either preview or commit, including the cooldown at exact expiry; it never starts a dash, creates immunity, deals damage, or alters a boss phase or a committed hazard. Expiry and recall set a 75-tick recharge. Holding RB does not pay, place, or recall again.

## Controlled genuine encounters

| Threat and attack | Correct mark, incoming recall / same tick without recall | Incorrect mark, incoming recall / same tick without recall |
|---|---:|---:|
| 0, Phase I disk | 0 / 6 | 6 / 0 |
| 1, Phase I strip | 0 / 6 | 6 / 0 |
| 0 and 1, Phase II lunge on tick 235 | 0 / 6, exact same committed strip and boss motion | Opposite risk demonstrated independently in Phase I, not claimed for the lunge |

For the fixed Phase-II vector the existing mine plan reaches relocation, plants during its first tick, then takes six right steps and waits for the real lunge warning. At the first active input, recast RB. The no-recall pairing receives six damage while the boss moves identically; the recalled branches use the ordinary mine plan to finish the same actual boss at ticks 599 and 613. SHA-256 of the two manifest-bound battle proofs is pinned in the source tests. The no-skill comparator uses the original reducer and sees byte-identical initial input prefixes. Later tests cover too-early recast, exclusive expiry, continued cooldown, wrong manifest, changed order, wrong threat ticket, foreign lab ability, and post-terminal frames. These are fixed witness duels, not independent samples of player feel, item balance, or preserved live campaign progress.

The source pin covers the complete transitively loaded scripts: this adapter's actual input/advance/replay, existing Core/Boss/Elite/signatures, catalog adapter/data, V2 codec and staged boundary. Its own manifest field is hashed using a canonical UNSET placeholder so the expected digest does not recurse. The mounted runtime independently rejects catalog semantic drift. Source-integrity is a build/test check, not a claim that shipped Godot can inspect raw GDScript inside every pack. A disposable altered-sentinel catalog pack was rejected before binding.

The pre-review and revised raw V2 frame SHA values match across both fixed battles (threat 0: 45662af3…; threat 1: 55c7a63c…). Only the final proof digests changed because the frozen manifest and therefore challenge changed. Tick boundaries 78/79 and 153/154 and no-charge movement are directly checked against the actual boss at both threats.

After source import:

    python3 tests/staged_boss_thread_manifest.py

    godot --headless --path game --script ../tests/staged_boss_return_thread.gd

This is one new action in the staged boss adapter, zero new live actions. No gamepad hardware, FPS, durable progress, rewards, or endpoint dispatch are implied.
