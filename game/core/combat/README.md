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

## Opt-in encounter: Quarry boss

`initial_state(origin, "quarry_boss", threat)` and
`replay(origin, frames, "quarry_boss", threat)` use the same fixed 60 Hz
InputFrame, movement, guard, riposte, mine and hit order, with a 30-HP opponent.
Only this encounter accepts strict integer threat 1; threat 0 is the default.
The caller must pin the threat alongside the encounter and origin when
recording, restarting, or verifying an attempt. It is not an arbitrary
modifier, and no gear or other meta state enters this encounter.

| Threat | Phase 1 (normal approach) | Phase 2 (from flank) |
|---|---|---|
| 0 | Disk, crosscut | Lunge, disk |
| 1 | Crosscut, disk | Lunge, crosscut |

The boss changes phases at or below 18 HP after finishing recovery of the
current two-pattern phrase. It never replaces a previously published danger
area in warning or active time. `phase_shift` carries a destination; during
`relocate` the boss traverses safely to world (640,−512) at a fixed speed and
emits `reposition` only once on arrival. It subsequently uses that anchor to
approach and retreat. There is no damage area from the relocation itself.

Lunge marks a forward strip from takeoff in the dominant cardinal approach
direction; both heading and rectangle are locked on the warning event.
`hazard` keeps the shared strip fields and adds `behavior="lunge"`,
`heading_x`, `heading_y`. These allow an arrow distinct from the stationary
crosscut: use the existing strip corners, not a generic cosmetic radius.
After 28 warning ticks (catalogue data), the active window starts, and the
actor advances 48 fixed units per active tick, clamped to the arena. Movement
and hostile hit tests never travel beyond that announced corridor. To avoid
it, clear the **short** axis (or use legal dash/guard); its straight direction
does not track a player after commitment. Guard followed by a correctly aimed
attack or a pre-armed mine crossed during its approach/lunge remain valid.
Phase, heading, warning/active interval and closed geometry are available to
an integrating presenter. The current host and UI were not changed by this
increment or visually verified for the boss.

Run `godot --headless --path game --script "$PWD/tests/combat_boss.gd"`. The
test uses deterministic policies on two hand-defined threats; it verifies
ordered detached replay, no geometry drift, shape/edge containment, no hidden
hit while shifting, and exact one-shot transition events. The two expert
policies win without a loadout; the old dodge-in-one-direction + held LIGHT
control loses on this encounter despite dealing some normal damage. This is
not a win-rate sample, human playtest, or general difficulty/balance result.

## Opt-in equipment rules v1

Trusted caller first validates the owned IDs using `Items.select_loadout`.
Pass that accepted selection's `rule_ids` to
`initial_state(origin, encounter, threat, rule_ids)` or
`replay(origin, frames, encounter, threat, rule_ids)`. The Core does not
validate item ownership or consume a UI-supplied inventory. The adapter
`signature_rules.gd::normalize(origin, rule_ids)` accepts only an Array of the
distinct strings `counterpulse` and `trap_fan` (strict duplicate/unknown/type
rejection), returns a sorted detached list and selects only the compatible
rule. Empty and incompatible selections both reproduce the exact former
simulation and snapshot shape. No rating/HP proposal or numerical stat bonuses
are applied here. When integrating a durable launcher/replay, pin
`signature_geometry_v1`, the normalized selection, origin, encounter, and
threat alongside the challenge. Older or already committed logs omit the new
argument and must stay neutral.

- **Echo Seal / `counterpulse` (Warden only).** An actual successful parry
  opens the same existing window. During it, the follow-up reaches 352 instead
  of 224 units, but only within the narrow aimed sector:
  let `a` be the forward dot product and `b` the absolute perpendicular
  cross product of aim versus target displacement; then `a >= 0, 2*b <= a`.
  The previous short side coverage is lost. Damage, HP, ordinary light
  attacks, and the guard gate are unchanged. Trait damage/miss events keep
  `skill_id="riposte"` and mark `counterpulse` in tags; no extra hit candidate.
- **Angle Lens / `trap_fan` (Trapper only).** The trap locks its heading when
  placed, arms after 18 ticks instead of 8 and retains one-entry/one-detonation
  behavior, normal damage and expiry. Instead of the 80-unit centered disk it
  has two forward lobes up to 144 units: `a > 0, 2*b >= a, b <= 2*a` under
  the same dot/cross convention. The gap down the middle is real; an enemy that
  crosses there no longer triggers the trap. Aim changes later cannot steer it.
  The first eligible entry is strictly after the armed tick; being already
  inside when it arms does not count. `mine_geometry(snapshot)` and the
  fan's place/armed/damage event `mine_zone` describe immutable center, aim,
  range, arming and expiry for future presentation. The current fixture
  renderer is **not** a fan preview; a live integration must render the lobes
  and show slower arming before enabling this rule.

The source test `tests/combat_signatures.gd` compares three real relics with
equal rolls, stats, budget/rating and capacity. Keeping InputFrames constant
demonstrates a useful line and a sacrificed line for each signature in both
boss threat schedules. These are controlled paired combat observations, not a
win-rate estimate, acceptance claim, or proof of global balance.
