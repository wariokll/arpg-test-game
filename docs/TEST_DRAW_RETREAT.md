# Opt-in retreat after a confirmed ordinary draw

This is a candidate, not an ordinary menu feature. The standard launcher,
Host, Hub, Authority, encounter mapping, Meta, serialization, and existing
save bytes are unchanged. The only shared proposal is a two-call reducer seam
in Coordinator: both incoming commands under the normal route lock and cold
replay call the same pure `_reduce_route`; its default implementation calls
the exact same ordinary Authority. Only a fresh append supplies its verified
sequence index to that seam; old journal replay and exact command retries
do not consult the new admission rule. The private Host is never the default. It
requires an explicitly scoped disposable copy; no settings, auto-created
profiles, or user save paths are read. Configuration captures the exact
fixture path. At mount, any changed inherited override is rejected before
even a filesystem scope probe, and the original whitelist, path ancestors,
and present non-link genesis are revalidated immediately before opening.
The test records both the scope and the open calls: a valid changed decoy
gets neither, while a later symbolic link at the configured directory or
its genesis is also refused. This guards the app lifecycle, not a hostile
OS process performing atomic path substitutions during synchronous open.

A genuine 3,600-tick ordinary draw already generates exactly one next
challenge. "Repeat" starts that same pending challenge using ordinary
`battle_open`; subsequent activation and cold reopen continue it, rather than
issuing yet another. Until it has opened, the private Hub additionally offers
"Отступить"; no availability during a running fight. The explicit typed
intent binds run, room, the actual drawn challenge and its exact pending
retry. The original verified `open_battle` has to be the challenge from
attempt-1 in the *same* run, room and loadout; an old unrelated open, a
legacy draw without an authenticated opening, arbitrary `draw` status and
an already opened retry don't authorize withdrawal. In normal V1 the
settled battle command carries the full replay; the proof additionally
compares its bytes to the actual retained sidecar. Production recovery
policy for already closed historical sidecars is deliberately unchanged.

Before asking to confirm, show the selected Beacon item (if any), the
actual named pending items that would be lost and the selected property
and before/after wear (or the absence of each). Escape/B or the focused
"Назад" does nothing. Retreat is **not the lift**: the verified action
uses existing `die` loss settlement only, with distinct route outcome
`withdrew_after_draw` and `last_battle=draw`. This preserves already
owned Beacon item/knowledge and all previous contract credit, drops
unsecured trophies and applies the same wear/insurance result as the
existing loss operation, with no new kill/room credit, loot, knowledge or
contract win. There is no separate retry/currency/write authority. The
older ordinary interpreter fails closed on a copied journal *after* its
first opt-in command; do not merge private journals into ordinary saves.

## Reproduce

Pass the existing two engineering fixtures (completed ordinary paths
only, no held-out samples). Fixture A is the ordinary Trapper T1
Wayfarer run with a genuine boss draw after Beacon; fixture B is the
ordinary Trapper T0 Angle Lens draw before Beacon. The test does not write
either input. Use a new directory `arpg-draw-exit.XXXXXXXX` containing an
absent `test_profiles` directory. Run from a scratch copy of the exact
project:

```sh
out="$(mktemp -d /tmp/arpg-draw-exit.XXXXXXXX)"
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_draw_exit.gd" -- \
    "$ordinary_t1_boss_draw" "$ordinary_t0_entry_draw" "$out/test_profiles"
godot --headless --path game --script "$PWD/tests/study_draw_exit_cold.gd" -- "$out/test_profiles"
```

The test independently replays the original route events through ordinary
Authority and exact physical WAL with both t3600 results. A second Coordinator winning the retry-open race rejects the first
Host’s stale retreat with no side effect. The actual Hub
through the standard Host's ordinary arena methods uses explicit keyboard
Escape and synthetic Godot controller events. After opening a retry it
proves an old exit intent is refused before t1 and a later cold restart
restores the same accepted t1. For the pending-loss case it copies the
already verified pre-boss point of fixture A (no subsequent Meta operation,
new output only), wins the ordinary elite encounter through viewport input,
then exactly replays the ordinary boss draw through the same actual input
path. An injected error after route event/tip, before Meta projection,
simulates a lost acknowledgement; a cold Host derives exactly one normal
loss checkpoint. Input files and all historical output bytes are compared.
The second command starts an independent cold Godot process.
Not a physical gamepad, native window, power cut, publishable feature, or
release test.

## Route limit in the opt-in profile

The Coordinator keeps its existing bound of 4,096 numbered events (genesis
tip 0 is not counted). The private adapter admits a **new battle opening**
only if the opening, one accepted outcome, and a possible withdrawal all
fit: the last eligible opening is event 4,094. The existing lock and
authoritative replay decide this before creating any new WAL sidecar or
committing the opening. The rule applies equally to first openings and
retries. An exact already-open ticket still resumes without consuming a
record. A replay without an opening cannot take the last safe exit from a
verified draw in the private adapter. Ordinary admission and save bytes
are unchanged.

At a verified draw with at least one free slot but not enough for a new
fight, only retreat stays available. A previously recorded draw in a
completely full history remains readable, but does not offer a write for
either retry or retreat. No historical repair, truncation or compaction is
introduced. This does not preflight other route transitions or promise space
for another encounter after victory. Existing platform/durability limits
of the Coordinator are unchanged.

The boundary test uses a genuine ordinary T1 boss draw and the exact t0
retry (the race output from the rerun above). It checks the literal 4,094 /
4,095 / 4,096 / 4,097 arithmetic independently. A smaller limit provided by
a test-only subclass then runs the actual Host/Coordinator and complete
3,600-tick input path twice, starting with the first and with the repeated
fight. Both prove the last legal opening, no-cost resume, penultimate draw,
and a single last-slot withdrawal; other cases prove no opening sidecar,
false loss or rewrite at insufficient/full capacity. This is not a physical
4,096-event journal test:

```sh
reserve="$(mktemp -d /tmp/arpg-draw-exit.XXXXXXXX)"
godot --headless --path game --script "$PWD/tests/study_draw_exit_reserve.gd" -- \
    "$out/test_profiles/race" "$reserve/test_profiles"
```
