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
