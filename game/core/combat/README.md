# Fixture duel v1: simulation adapter contract

An isolated test opponent, not a boss or a playable run. No scene nodes,
signals, files, RNG, floating point, engine clock, external content, or profile
data. Constants describe a **fake fixture**, not shipping balance. Event names
match the catalog workstream; loading and validating content belongs in an adapter.

```gdscript
const Combat = preload("res://core/combat/fixture_combat.gd")
var s := Combat.initial_state("trapper") # "counter" or "trapper"; {} for unknown
var f := {"tick": 1, "actor_id": Combat.PLAYER, "move_x": 0, "move_y": 0,
    "aim_x": 1, "aim_y": 0, "action_bits": Combat.PLACE}
var r := Combat.step(s, f)
if r.ok:
    s = r.state       # authoritative replacement, never advance on rejection
    # r.events: zero or more ordered effect/presentation records for this tick
```

- Drive once per integer tick (60 Hz); tick 0 is an unopened encounter. One
  (tick,actor) frame per step; neutral input is a real frame. Axes are integers
  -1, 0, 1; arity, keys, types, actor, tick, action and aimed actions are
  validated without coercion. Single actor here; stable ids: 1 player,
  2 sentinel, 3 owned mine. Coordinates are simulation units (256 per tile).
  Eight-direction movement uses 24 straight / 17 diagonal units per axis;
  the playable square clamps each coordinate to ±2048. Facing comes from aim,
  not movement or screen position.
- Actions: neutral 0, light 1, dash 2, guard 4 (counter only), place 8
  (trapper only). Simultaneous actions are invalid in v1: the controller
  resolves its action priority before submission. A legal action on cooldown
  consumes the frame **without** firing or buffering. Guard, dash and place
  require a fresh edge; light repeats when held. Dash locks aimed velocity for
  three ticks; guard covers three ticks. A parry opens a distinct follow-up:
  face the enemy and attack in range on one of the next eight ticks.
- An approaching sentinel marks a **stationary** disk around the player's
  position at commitment. `Combat.hazard(s)` returns a copy of the exact radius,
  center, first active tick and exclusive ending tick (empty between attacks).
  The warning event contains the same zone. A strike is attempted at most once
  while in the zone; walking clear, dashing, and precisely guarding differ.
  Returning to its spawn after recovery creates another approach.
- At most one mine. Placement uses aim offset (128 axial, 91 diagonal), not
  the opponent's current location. It arms after eight ticks. Only a crossing
  from outside to inside **after** it is armed triggers it; arming underneath
  an enemy does not. Mine expires 130 ticks after placement.
- Tick order: accepted input/move → sentinel warning/movement → primary hit,
  mine entry, sentinel strike → outcome → publish events. Three fixed candidate
  sites and no recursive trigger dispatch, at most 12 published events per tick.
  Zero HP stops further hostile reactions. Outcomes: victory, death, draw
  (3,600-tick fixture cap); not a measurement of gameplay duration. Frames after
  a terminal outcome are rejected. No mutation of input state; the rejected
  response references the same state and contains no events. Treat input and
  output snapshots as read-only. This shape check is not a trusted save importer.
- Effect records carry `tick,seq,source,target,kind,skill_id,effect_id,amount,tags`;
  seq starts at 0 each tick. A damage event's **amount is actual HP removed**.
  Measure skill contribution using damage events (not action counts):
  `riposte` from player, `mine` from owned mine with `prearmed`, `light` from
  player, `sentinel_slam` from enemy. Rendering may interpolate positions,
  indicate charge by shape/motion, or add feedback without mutating these records.
- `Combat.replay(archetype, frames)` returns `{ok,error,state,trace}` with one
  accepted snapshot + event list for each frame. Rejects oversized input or
  stops at the last accepted frame; never silently repairs a corrupted replay.
  Writers store/restore frames or their own version-validated envelope.

Independent smoke: from repository root run
`godot --headless --path game --script "$PWD/tests/combat_duel.gd"`.
Two scripted origins fight the same fixture. This does not establish a boss
win-rate, visual readability, human game feel, performance budget, or feature
acceptance.

## Opt-in encounter: quarry elite

`initial_state(origin, "quarry_elite")` and
`replay(origin, frames, "quarry_elite")` opt into one 18-HP opponent alternating
a disk slam and a crosscut. Calling these APIs without the option preserves the
original fixture, including snapshot shape, exact timing and events. No changes
to the training scene or other systems. The string is an encounter key, not a
data-defined script. The narrow catalogue adapter accepts only the declared
single, bounded damage operation and otherwise refuses this encounter.

The adapter reads warning, active and recovery ticks, shape, matched skill and
damage from the validated catalogue. The crosscut's longer axis is chosen
perpendicular to the dominant approach axis at commitment (ties use world Y).
As with the disk, the center never follows the player afterward. A warning
already carries the same exact zone available from `hazard` during active ticks.
Both versions share the same simulation order, physics, player input, and
one-hit-per-pattern rule. Prototype world extents, sequence, and HP are constants
in `quarry_elite.gd`; there is no custom code in the catalogue.

Presentation and bot adapter: read `hazard(snapshot).shape`, not a generic
"danger radius". A disk exposes `{x,y,radius}`; the new axis-aligned strip
exposes `{x,y,half_x,half_y}`. Each includes half-open `[from_tick,until_tick)`.
Strip corners are `(x ± half_x, y ± half_y)`; boundary points count as inside.
Use both shape and phase to draw the warning before damage. Code that assumes
a circle (including the fixture-only training scene) must not be used for this
encounter without an adapter. `contains(zone,x,y)` is the authoritative
point-versus-zone test; pass a zone created by the reducer.

`godot --headless --path game --script "$PWD/tests/combat_elite.gd"` checks
live phase traces, replay identity, exact geometry and the original critic's
fixed positive-Y dodge plus held attack. This ablation beat the training
fixture but loses to this elite; ordinary attacks still remove HP. It is one
specific comparison, not proof of build balance, human readability, campaign
duration, or that all possible basic-attack strategies lose.
