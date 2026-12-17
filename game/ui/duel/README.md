# Quarry training duel

Run directly from the repository root:

```sh
godot --path game res://ui/duel/duel.tscn
godot --headless --path game --script "$PWD/tests/duel_playable_smoke.gd"
godot --headless --path game --script "$PWD/tests/duel_quarry.gd"
```

| Action | Keyboard/mouse | Gamepad |
|---|---|---|
| Move | WASD or arrows | Left stick or D-pad |
| Aim | Pointer; move direction or +X fallback | Right stick; move direction or +X fallback |
| Light attack | Left click or F | A |
| Dash | Space | B |
| Guard / riposte | Q at impact, then attack | X at impact, then A |
| Trap | E to place in the aimed direction | Y |
| Change origin | 1 for Warden, 2 for Trapper; or header buttons | Back / Select |
| Retry current origin | R or the header button | Start |

Training only; not the final interface or a complete expedition. The same
fixture sentinel approaches either origin. The steady dash-rim warning and hatched impact disk use the same exact projected
simulation region. The shape-changing mine marker uses its own cold palette.
During recovery the enemy withdraws, leaving space to set another mine. The
scene has no save, loot, progression, or external assets. Floor tiles and vector
actors come from the local Quarry pack; their art does not alter hit geometry. Using
movement away from the danger zone plus light attacks can also win this fixture
without origin specials; these checks do not validate build diversity.

- The scene accepts Godot input events via `_input`, with pressed mouse
  commands confined to the arena. An embedding host can call
  `route_event(event)` or use the normal Input pipeline. `start(origin)`
  clears previous controls and restarts the fixture.
- `advance_seconds(delta)` (called by `_physics_process`) supplies one
  `InputFrame` per 1/60 s. Disable auto stepping when driving it externally.
  A callback works at most eight steps, retaining excess accumulated time.
  Action priority: origin action, dash, light. A quick press/release within
  one tick is latched for consumption at the next sample, not buffered
  indefinitely. Held buttons cannot create repeat edges.
- `snapshot`, `last_frame`, `last_events` are read-only views of the most
  recent tick. For lossless event replay use the combat reducer's replay API.
  Substitute sprites and visual overlays in the arena without changing
  its source of hit geometry or timing.

Headless checks use a real SceneTree and Godot input delivery; they cover
800×600 and 960×640, exact hazard projection and 18 pre-warning ticks,
keyboard/mouse parry and joypad traps. A physical gamepad, visual polish,
human readability and game feel remain unverified.

To produce a geometry reconstruction of the **actual** duel at key warning and
impact states, pass `-- --proof-dir=/existing/path` to `duel_quarry.gd`.
This exports the canvas commands and an approximate HUD drawn at the measured
scene layout. It is not a screenshot of Godot's raster output.

## World-issued challenges

Host creates one Duel per normalized ticket:
`begin_challenge({run_id, node, challenge, origin, encounter})` returns a
boolean and may be called before the scene is added. Strings are validated;
`challenge` is a 64-character lowercase SHA-256 identifier supplied by the
host, not a client-generated proof. `encounter` is `fixture` or
`quarry_elite`, `origin` is `counter` or `trapper`. Do not pass saved combat
snapshots or results; only the reducer creates the initial state. The
standalone mode remains available via `start(origin, encounter = "fixture")`.

External mode hides local retry and character switching. At terminal,
`challenge_finished` fires once with `{kind:"battle", run_id, node,
challenge, frames}`, including only detached accepted InputFrames in tick
order. No client result, HP, reward, or outcome is transmitted. A cancelled
scene delivers no replay. The host must validate the original ticket and
replay these inputs in the relevant run context before committing anything;
it creates a fresh Duel for the next challenge or for an authorized retry.

The arena's Quarry Art uses the reducer's locked center and radius or exact
strip corners. Both the warning and active art are drawn through the existing
arena projection and pointer inverse; the disk ellipse is tessellated only
for rendering. Collision, time and telemetry are still decided by the
fixed-tick reducer. `tests/duel_playable_challenge.gd` covers both instruments
of control, both hazards and terminal submission; it does not claim a rating
for game feel, a physical gamepad test, or that the full expedition is wired.

### Profile-specific presentation (isolated; no expedition activation)

With an actually active signature in a reducer snapshot, the Arena renders
`trap_fan` from `Core.mine_geometry` and the Core's exact fan-containment
predicate. Project the two convex hulls of accepted integer world points.
They have no disk, no central fill and no over-approximate angular sector.
Geometry is cached in the two canonical orientations; the other directions are
quarter turns. Outline and cold charge ticks describe the unarmed device;
the charge reaches completion at `armed_tick`, and the two lobes fill only
once a new entry can actually detonate it (strictly after `armed_tick`).
Changing aim after placement does not steer it. When consumed/expired, the
renderer no longer displays the zone.

Counterpulse uses **only** a short direction arrow, not a sector, cone or
distance ruler. It uses the actual accepted frame's aim and a matching
profile damage/miss event for the same tick, and lasts eight ticks. Guard and
ordinary light events cannot generate that arrow. Neither feature changes
the camera, hit test, simulation, tickets, persistence, or source of rules.
Existing expeditions still start with no combat signatures enabled.

Run `godot --headless --path game --script "$PWD/tests/duel_playable_signatures.gd"`
for both board sizes, real keyboard/pad commands, exact integer lattice
occupancy in two canonical + two rotated orientations, timing, and cue expiry.
The script opts into signatures using a reducer fixture directly, not the
live expedition ticket or save path.
