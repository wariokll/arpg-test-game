# Trapper in the private two-room Quarry trial

This extends the existing private RAM exercise, not the normal expedition,
an existing save, or the end of the run. Both origins use the actual private
Host buttons, Duel input adapter and Session. Same seed 5, same two route
choices and same Beacon offers. Counter keeps the exact private v2 challenge
domain and rules. Trapper is a separate `private_ingress_trapper_v1` challenge:
only the Host's current typed ticket can open, record and finish it. No client
room/rules payload or extra input bits are accepted. Start, live advancement
and completion replay use the same origin and the same room reducer.

Placement starts from the position **after** world collision/slide, and
requires a clear sweep and a distinct legal target. Gallery's inclusive pillar
blocks placement from either side. Floodgate requires both endpoints inside
the lane. A blocked attempted edge emits a boundary cue, with no device, arm,
damage or cooldown; the next physical release and tap can try again. A held
edge is not queued. The same geometry limits the real radius/line of sight
when an enemy enters a charged mine: a clear, newly eligible position can
trigger it, including entering LOS from behind cover inside the nominal
radius. A standing enemy cannot retrigger without entering. The arm tick
itself remains excluded. No adjusted HP, damage, loot, dash, or new skill.
An outline in the private arena is sampled only along usable portions of the
ordinary radius; the device and arming markers still use accepted state.
Equipped signatures (including Trap Fan) are explicitly out of scope and
rejected by this reducer.

| Room | Scripted physical policy via viewport | Real result |
|---|---|---|
| Gallery | Move around the north of the pillar, mount north, retreat to lure | Mines t9/t48, damage t35/t119, victory t119 HP6 |
| Gallery | Stay on the central axis; mount east | Pillar blocks; at t240 both have 12 HP, still running |
| Floodgate | Stay on the central axis; mount east and dash from the telegraph | Mines t1/t33, damage t32/t113, victory t113 HP12 |
| Floodgate | Use the same north-side placement policy | Rail blocks; at t240 both have 12 HP, still running |

The losing controls are specific crossed policies, not claims about ability
or universal balance. No route accepts a nonterminal or sibling submission.
On wins the existing Beacon grants only one legitimately selected item in RAM.
The traces are synthetic gamepad input to a real Godot viewport, not a human
playthrough or physical platform test. The tests also check blocked placement
after collision, rail slide, tangent, no through-pillar damage, exactly when
arming can hit, held/released inputs, and sampled visual radius points.

```sh
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_ingress_trapper.gd"
godot --headless --path game --script "$PWD/tests/study_ingress_mechanics_probe.gd"
```

## Next gate for a normal, durable run (design, not enabled here)

Do not inject new geometry only into the Duel renderer or turn on the above
rules universally for `fixture`. A separately opted-in fresh profile can get
an explicitly admitted, canonical launch command with a server-stamped
`ingress_rules` version; do not take a version from UI, nor add a hidden
preference to existing profiles. Pin the version and resolved origin on
launch, include it and the exact node in a new first-room challenge domain
only, keep all unstamped challenge bytes and rules unchanged. Sidecar frame
format stays the same; first-room sidecar names/seed already derive from the
challenge, so old history does not alias new geometry. Use one pinned
`initial/advance` selector everywhere: Authority.`_combat` terminal
replay, `BattleProgress.read` and `append`, and Duel.`begin_challenge`
prefix + live tick. Host still issues (not invents) the typed context. Keep
the ordinary graph and Meta transitions; no parallel reward path. If opted-in
equipped signatures are unsupported, block opting in before any mutation,
never substitute a neutral ruleset at load. Only explicitly versioned new
profiles and tickets use the new path.

Before enabling it, use a real golden old profile with an interrupted first
room and an untouched control journal (byte-identical contents) and cold
continue a newly stamped Trapper first room from charged-mine prefix and
terminal boundaries. Reject forged version/alias or mismatched room/tape
before any write; cross version bytes must not be reinterpreted. Then finish
the ordinary Beacon with the same authoritative receipts. No changes to
the current standard launcher, Authority, coordinator, writer, or save
format are part of this private proof.

## The private mine hint and accepted placement cue

Run `tests/study_ingress_trapper_layout.gd` from source or from a mounted
pack with Godot's `--main-pack`. At logical 800×600 and 1024×720, the
playable Trapper and Counter have the exact same arena rect (800×431 or
1024×551 at y=76). Fixed short placement advice and movement/device
instructions occupy separate labels in the existing one-line height. The
test switches between controller and keyboard, checks the HUD/arena
boundaries and the round-trip of a projected world point.

For both rooms a blocked Y on t1 keeps the two amber strokes through
the release on t2. A real accepted place on t3 clears only that refusal
before the HUD says `Установлена`; replaying old display events cannot
bring it back. The next Dash still paints its separate boundary cue.
The unchanged test script against c2b4899 reproduces widths 1051 and
1025 and both stale strokes at t3 (14 failing assertions from four
scenes). The prior Counter accepted dash/active rim command captures are
byte-identical in both effects modes. No physical input or Windows runtime
claim.
