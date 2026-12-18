# Training only: Linked Fuse Coil («Связующий фитиль»)

The GDD item rule changes behaviour instead of providing a number; BUILD_DIVERSITY’s Traps row explicitly asks for predicting a route and laying chains, with a weakness where no path can be exploited. The existing catalogue ships a direction-changing fan and a counter pulse; the line here is neither the fan, Retension's one-mine relocation, False Trail's decoy, nor Return Thread's player recall.

The training selection compares two relic offers of the same budget, base stats and capacity. The Coil replaces the one-mine disk: a normal Mine press creates a first point; another normal press after the original cooldown creates a second point. The replay uses the original Core's movement, placement and press/cooldown check. A lone point has no hit; a pair has no endpoint disks. There is one crossing hit of up to the stock six units of damage, consuming both points. The open segment arms after the second point's ordinary eight-tick arming time; contacts are eligible on the following tick, matching stock's strictly-after-arm check. The first point's age sets the unextended lifetime for the pair. Spans outside 96–384 world units do not replace a point or add a new cooldown. The ordinary reducer still owns terminal outcomes that already occurred on the tick; the Coil does not pre-empt a simultaneous terminal strike.

## Matched engineering witness

All outcomes start the actual T0/T1 Quarry boss with accepted, ordinary frames. Two alternative routes share the same setup up to tick 25, then the player lures the boss over one of two side tracks. The ordinary midpoint control is not a fabricated prohibition: walk five steps left, plant at tick 6 at (8,0), return by tick 11, and use the exact same input tail from tick 26. The boss and player have the same positions and hazards at the start of the fork and through the measured horizon. The stock disk is armed at tick 14.

| Preparation | Lower track | Upper track |
|---|---:|---:|
| Stock at lower endpoint | 6 at t39 | 0 |
| Stock at midpoint | 0 | 0 |
| Stock at upper endpoint | 0 | 6 at t39 |
| Stock forward before divergence, (368,0) | 6 at t22 | 6 at t22 |
| Coil, both endpoints (0,−128),(0,128) | 6 at t43 | 6 at t43 |

This tests a stationary preparation style, not uniquely obtainable damage. A stronger ordinary alternative delivers six even sooner: approach ten steps, place at t11 in (368,0), then withdraw ten steps before the fork. The measured setup path is 480 units with the forward stock option versus zero with the Coil; both see the same exact positions, motion, and warnings from t25 onward. For these exact two trajectories the shared lower bound is not arbitrary: the half-plane opposite the stock disk centre requires an entry where |enemy Y|≤80. The latest such position is x=292, so the disk centre needs x≥212 and the player needs x≥84 at placement (stock offset ≤128). Returning to the common fork origin adds at least the same horizontal distance. The test claims neither added exposure in this open arena nor that 480 is optimal; different pre-fork motion may change the trajectories. A different early straight advance is an explicit losing use: under the same inputs normal mine hits for six at t32; the Coil is not yet armed (t33) and registers zero. Midpoint, upper, lower and advance/withdraw stock alternatives are all allowed and measured. The sample does not rule out other suitable or adaptive stock plants, does not claim win rates, and does not complete the duel.

```sh
godot --headless --path game --script tests/linked_fuse.gd
```

Source-only lab. No default mapping, new active input, paid resource, inventory award, new profile, loadout support, source/catalog pin migration, native output, PCK, or hosted release. Trace snapshots are diagnostics only; replay starts from genuine Core state and does not accept a snapshot as input. The public V1 normalizer rejects the new identifier.


## Standalone playable comparison

Open `res://training/linked_fuse/room.tscn` as its own scene. It is not a camp button, guardian mode, inventory item or campaign launch. There is one unchanged actual T0 Quarry boss. Pick ordinary or linked, then Upper or Lower: the choice highlights a lane and changes the instruction, not the enemy path and never the player's inputs. The board distinguishes the stock disk, isolated endpoint, dashed charging pair, and solid armed pair. The HUD uses the real arm tick, warns of the tick-after-arm rule, and counts only accepted trap damage. Tempo is deliberately reduced to 20 accepted ticks per real second for the drill; it ends after at most 96 accepted ticks or a real terminal outcome. The preview does not promise that the link is stronger; a stock approach can resolve the threat sooner.

Keyboard: **1/2** item, **3/4** path, **Enter** start, **WASD** move, arrow keys aim, **E** plant, **R** return to choices. Pad device 0: **X** item, **Y** path, **A** start; left stick or D-pad moves, right stick aims, **Y** plants in the active lesson, **Start** returns. Menu and Start decisions take the matching physical release. In the linked task aim up and plant, release, then place downward from tick 25, lure diagonally left/upper or left/lower for seven ticks from t26, then continue left. The helper is an optional rehearsal, not scripted movement. To compare earlier stock interception, walk right, plant forward and withdraw before the turn.

The separate Linux headless viewport smoke mounts the real scene, exercises the keyboard and one virtual pad seat through the real input path, checks both route selections, runs ordinary and linked under identical accepted frames per route, and independently replays all accepted events and the final state. A normal-clock case also advances without the manual clock used for deterministic inputs. The test isolates all app data and verifies it stays empty; the engine's test log is explicitly routed outside that directory. This is not a screenshot, a physical-pad claim, or campaign acceptance.


The placement line describes the **next** frame, separately from any placed device's arming. A paused or ended lesson cannot advertise placement; an ongoing dash, then the actual cooldown, then the need for an accepted release tick take priority. For a live lone anchor the line checks the current input's prospective second point against both span limits; a shown point is conditional on unchanged aim/movement, not an accepted placement. Projection uses a private copy of input buffering and never consumes a real press or alters the replay. The viewport smoke checks a true cooldown denial at t44 and a fresh placement at t49 after the spent pair, held input and accepted neutral, impossible span, real dash exit, and independent radial recovery under both APP/WM blur orders and a foreign seat.
