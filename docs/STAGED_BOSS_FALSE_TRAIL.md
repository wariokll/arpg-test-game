# False Trail against the actual Quarry boss

This is a separate stage with its own immutable V2 manifest. It consumes the existing experimental Trapper slot, not a new binding in the real expedition. Neither original Core/V1 nor the codec, launcher, profile, journal, or loot is edited. The real Quarry boss and its catalog are used at both threat tiers.

For 2 charge, place a fixed aimed marker 216 world units forward (153 per axis for diagonal), without interrupting ordinary movement. The point arms after 6 ticks, can attract only **one newly committed** disk or crosscut, and expires after 72 ticks. Creation starts an 80-tick cooldown. The boss must be within 360 world units of the mark at acquisition. Holding RB does not re-place or pay again, and trying an unavailable action retains normal movement. Preview and accepted action share the same next-tick projection and expiry boundary.

The ordinary reducer still performs its own approach and decides when to begin warning. Only as it creates one eligible warning does the isolated wrapper choose the marker as the target, calculating the normal strip axis from that one committed point. It publishes only the resulting exact danger zone, then calls the real hit reducer; previously published geometry never changes. A lunge is not fooled. No teleport, follow-distance modifier, invulnerability, new damage, change to attack timing, or phase change.

## Actual paired results

| Threat | First real attack | Staying outside the marked point: marked/unmarked incoming | Walking into it: marked/unmarked incoming |
|---|---|---:|---:|
| 0 | Phase-I disk, tick 52 | 0 / 6 | 6 / 0 |
| 1 | Phase-I strip, tick 58 | 0 / 6 | 6 / 0 |

Paired traces keep the real enemy position, shape, duration, and phase. Tests cover a marker armed *at* the warning vs exactly one tick later, radius 360 vs 384, and unchanged later warnings after acquisition. An armed point during Phase II produces an actual resisted result; the whole following lunge including motion and collision is byte-identical to no mark. Both controlled full boss encounters finish at ticks 564 and 571, with the input/proof hashes pinned. This confirms one distinct tactical option and its counterexample, not loot balance or live playability.

After source import:

    python3 tests/staged_boss_false_trail_manifest.py
    godot --headless --path game --script ../tests/staged_boss_false_trail.gd

Source pin covers transitive Core/Boss/Elite/signatures, catalog loader/data, V2 codec, staged binding, and this adapter (canonical UNSET digest slot). The package independently checks actual semantic catalog. A disposable modified pack can exercise the refusal using the suite with two dashes followed by --catalog-must-fail.
