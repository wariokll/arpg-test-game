# Ward Post: directional protection against the original Quarry boss

This separate staged V2 adapter does not start a playable scene, persist a profile, touch loot, register a new launcher, or change shared input/Core/V1. Its distinct pinned manifest accepts an already known Counter slot ID and common Guard/Light/Dash; other staged actions remain excluded. The actual Quarry boss is tested at threats 0 and 1.

Spend 2 charge to put a finite shield panel 72 units ahead (51 per diagonal axis), facing the original aim. It arms in 4 ticks, lasts 75 ticks, and starts an 80-tick cooldown. To absorb exactly one static disk or crosscut impact, it must be armed by the warning's original commit, and the line from the player to the boss must cross the finite 72-unit half-width panel from behind and exit on the facing side. The panel supplies no damage, immunity, and no riposte. Real guard/dash take priority rather than wasting the shield. A warning already published and the genuine lunge are never changed. Placement and denied actions preserve usual movement.

The actual enemy motion and hazard commit run unchanged. During the staged collision step, one otherwise eligible static hit is attributed to the ward instead of the player. The original hit routine resolves all other attacks, including the priority of a lethal player hit. The effect consumes the panel once; the output never pretends a guard parry fired.

| Same player position and same incoming Quarry geometry | With ward | Counterfactual |
|---|---:|---:|
| Prepared right-facing panel, threats 0/1 | 0 incoming damage | 6 without placing |
| Reversed or unarmed at commitment, threats 0/1 | 6 incoming, 2 charge spent | 6 without paying |
| Late placement in already committed tell instead of Guard, threats 0/1 | 6 incoming | 0 with the original Guard |
| Right panel and real Guard together | 0; panel does not consume or duplicate riposte | 0; original Guard semantics |
| Actual Phase II lunge with armed panel | 6; trajectory and damage identical, no panel consumed | 6 |

Attack geometry and original deadlines remained identical: disk tick 52, strip tick 58. Each genuine encounter then completes both phases and wins at tick 569 or 576. Input and proof hashes are checked, including negative bound slot substitutions. Boundary checks include finite width and strict side, inclusive arm tick, exclusive expiration, final blocked and first ready cooldown tick, read-only preview/commit, and unchanged no-skill V1 snapshots.

After normal import:

    python3 tests/staged_boss_ward_manifest.py
    godot --headless --path game --script ../tests/staged_boss_ward.gd

Source pin covers transitive Core/Boss/Elite/signatures, catalog loader/data, V2 codec, staged binding, and this adapter (canonical UNSET digest slot). Mounted runtime independently rejects semantic catalog drift. A disposable modified pack can exercise the rejection with two dashes followed by --catalog-must-fail. This proves one more distinct tactical option against the actual boss in isolation, not a new campaign action, full vertical acceptance, real input hardware, or balance.
