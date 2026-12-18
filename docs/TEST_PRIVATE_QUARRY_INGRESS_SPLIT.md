# Two physical approaches to the private Quarry trip

This fixed-seed, in-memory engineering run uses the actual Host buttons and Arena input. It deliberately does not install a standard launcher, load a user directory, make a profile migration, select different loot for each route, or claim a full campaign.

The Gallery pillar sits at world (72,0), radius 24, and actually blocks swept movement and line of sight from either side. An obstructed enemy hit is only recorded at the actual telegraph contact, spends that contact, and does not create a fictitious riposte. The Floodgate keeps its centre lane open but physically stops lateral movement beyond ±48. The built-in danger, health, timing and definition of victory are the same in both rooms; the private renderer and simulation use the same visible boundaries. The normal combat, motion and hit callbacks are unchanged when no private predicate is supplied. Host and Duel adapters default to the prior factory and Core.step.

The same seed 5, counter origin and empty loadout are used for all four independent starts. At the first active contact on t52 the outcomes differ; the retreat / cover and hold / guard policies are fixed before the comparison:

| Approach | Policy | Actual result |
|---|---|---|
| Gallery | Use cover, move out, then attack | Victory t217, 12 HP; pillar absorbs the first hit |
| Gallery | Hold for a parry | Still fighting at t240, no enemy damage; contact hits the pillar instead of giving a parry |
| Floodgate | Use the same cover policy | Victory t217, 6 HP; no pillar and a rail stops side movement |
| Floodgate | Hold for a parry | Victory t134, 12 HP; real parry at t52 and a real follow-up |

Every victorious route traverses the actual Beacon buttons and has the same two earned-choice IDs. The private RAM authority independently replays the raw input before accepting a win. Confirming the same Beacon reward again after leaving the trial returns a refusal rather than another award. No modified replay is sent through the ordinary durable journal. The hold control at t240 is still running, not a draw or a claim that the encounter is impossible.

```sh
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_ingress_mechanics_probe.gd"
godot --headless --path game --script "$PWD/tests/combat_boss.gd"
godot --headless --path game --script "$PWD/tests/duel_arena_baseline_golden.gd"
```

## Edge revision

The Gallery clock cannot be stalled indefinitely just by walking behind the pillar: its local pursuit picks a bounded, swept legal corner step before proximity is resolved. On the fixed retreat tape x = −240, the enemy reaches (−83, 0), issues the actual warning at t46 with [64,67) and hits at t64. No artificial warning or post-contact damage is injected. The Floodgate's rendered rails extend to the same ±2048 as its collision, including the x1200 regression. A diagonal dash slides by the legal x component; a fully blocked dash consumes its normal cooldown but cannot provide stationary immunity. At the real t52 strike these are two separate controls with real HP outcomes. Normal callbacks do not receive the private route resolver. The practice trail explicitly ends after its Beacon choice; it no longer offers a misleading Lift, doesn't apply an ordinary settlement, and rejects duplicate requests.

```sh
edge=$(mktemp -d)
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_ingress_mechanics_edges.gd" -- "$edge"
godot --headless --path game --script "$PWD/tests/study_ingress_mechanics_probe.gd"
```

This is one private biome entrance pair and Counter kit, not a balance sample, complete navigation, public release, Windows run, or proof against all moving-target paths. Its fixture labels are rendered using the same geometry that the private reducer resolves.

## Real boundary marker draw order

At the actual Floodgate t52 diagonal slide, the two amber strokes overlap the opaque attack rim. The private overlay is inserted just before the known enemy-rim suffix, without changing its shape, color, or inputs. If that suffix doesn't match the actual render commands, the cue is withheld rather than drawn over the danger. The instruction about blocked rushes is appended after the existing HUD sync and does not replace movement/aim controls.

`tests/study_ingress_rim_capture.gd` captures both effect settings of this same real t52 frame. Compare the original ordering in a separate `07480f4` copy with the exact same test (`ARPG_RIM_BASELINE=1`) and the corrected source. Use `ARPG_RIM_CAPTURE` as an existing isolated absolute folder, and the script argument as another new empty folder. `tests/study_ingress_rim_pixels.py OLD_CAPTURE NEW_CAPTURE OUT` compares all non-marker operations and the same simulator state, then reconstructs pixels. Both amber strokes cover seven opaque rim pixels in each mode. The former ordering fails the no-obstruction comparison; revised foreground rim pixels are identical to the no-cue control, with no changed pixels outside the rim. Screens are reconstructions of the actual engine commands, not physical screenshot proof.

## Distinct materials for the two private routes

The Gallery's warmer faceted stone rises above its exact logical footprint; the Floodgate uses cool tracks, corridor tint and visible rivets outside the physical edges. The art is authored draw commands, not a reskinned enemy or changed collision. Each room uses its proper title. Existing controller/keyboard cues and scene metrics stay the same. Both motion-effect settings use the same static material.

`tests/study_ingress_materials_capture.gd -- CAPTURE_DIR 800` (or `1024`) captures five accepted ticks, 8/33/34/51/52, in each room and both FX modes. Capture a pristine `2b382413` copy with the same test for `original800`/`original1024`, and the revised code for `new800`/`new1024`. `tests/study_ingress_materials_pixels.py PARENT OUT` verifies that the accepted frame tape digest, numeric state, events, actor draw calls, exact physical boundary projections, and active warning rim commands did not change. Forty pairs were collected. Twelve reconstructed normal comparisons then check the intro and accepted first warning/contact, including identical opaque threat pixels in 800×600/1024×720. Source and Linux PCK capture files are identical; the packed edge test still passes 53 checks. This is renderer-specific evidence, not human legibility, physical input or a generated executable for release.
