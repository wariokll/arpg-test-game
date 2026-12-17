# Six optional effects on the isolated V2 range

Launch the actual Godot range from the checkout root:

    godot --path game res://training/action_registry/lab.tscn

Choose Страж or Ловчий using 1/2 or controller Back; R/Start repeats. Standard movement, aim, attack, and dash continue. Optional slots map to Q/E/C/V or X/Y/LB/RB. The final slot exercises the new approach intercept or directed tripline. Scene, registry and WAL are not connected to the primary game; restarting the range writes nothing.

The experimental `training-action-registry-v2` ruleset has its own allowlist and a canonical digest of the numeric manifest. It does not change the earlier `training-input-pair-v2` map or any V1 file. Budget uses 6 charge maximum, no waiting refill; actual parry and mine contacts replenish 2 each. Manifest has cooldown and energy price per registered effect. Anchoring or banking pays once, and recall/collection is the reserved second leg, not a second fee; expired anchors start cooldown. V2 holds don't repeat edge effects or double charge. Unavailable presses are ordinary input, recorded with reasons as the clock advances; they do not consume charge. Accepted actions, even unsuccessful predictions/intercepts, are paid.

| Slot action | Observable change | Tradeoff / rejection |
|---|---|---|
| Страж: Сдвиг | Pushes an uncommitted in-range enemy; no damage | Spends energy and can lose the close hit; committed attack doesn't move |
| Ловчий: Нить | Mark location, then recast back | No iframes; cooldown/expiry and bad-mark placement matter |
| Страж: Долг | Bank a genuine riposte window and later pause pursuit | Loses the immediate riposte; cannot spend to cancel a committed attack |
| Ловчий: След | Exactly one new fixture warning redirects to marker | Does not move the already fixed warning or extend time/radius |
| Страж: Перехват | Eight-tick windup, fixed facing, six future motion ticks only if opponent is moving toward the reach | Cast early and the approach continues after a costly miss; no damage or cancellation of a locked warning |
| Ловчий: Растяжка | Perpendicular line trips bounded crossing only along the chosen outward direction, delaying pursuit | Reverse crossing or outside width is safe; no damage, recasts or retroactive warning change |

The reused Core fixture owns input application, warnings/hits and terminal ordering. The isolated registry adds the action effects in a fixed order around it. Deterministic replay goes through the authorized lock and the exact binary parser once per tick, never through UI state. New motion tests include explicit charged miss and against-/with-line runs through genuine moving-fixture states.

Test after source import: `godot --headless --path game --script ../tests/action_registry_v2.gd`. Headless test calls real keyboard and controller event adapters in the training scene, not physical hardware. Files do not modify skills on a live expedition or claim the twenty-action gate is met.

## Choose four slots, then try the next pair

Open the training equipment screen with **Tab / Start** or click «Снаряжение». Navigate with arrows or the D-pad and cycle a slot with A or Left/Right. Choose exactly four distinct skills from the compatible list with the current origin; a pre-existing duplicate or unfinished kit cannot issue a lock. Confirm with **Enter / Start** or the visible button; it starts a new round with a new ticket scope and an immutable copy. **Esc / B** cancels the draft without changing the prior snapshot, bindings, or cooldowns. While this menu is open, the existing training attempt does not advance. Retrying/switching origin via the original controls uses that origin's last confirmed kit. None of these kits is written to a real profile.

- **Плечевой прыжок (Страж):** spend 2 charge on an aimed hop just beyond a close recovering opponent. The target must be ahead and within 215 world units, and the rear landing must be in bounds. During the same close opponent's committed windup, the attempt spends charge but cannot cross. No hit, dash state or invulnerability is granted.
- **Перетяжка мины (Ловчий):** spend 3 charge to pull an existing mine halfway toward the caster, only within the marked distance band, and restart its eight-tick arm clock. It neither places a second mine nor detonates in transit. A redirected approach can enter the new disk; moving it one tick before an otherwise successful contact still pays and misses. Both contrasts use real fixture movement and original mine contact logic.

The main game still has four active player actions. The isolated registry has ten additional effects that lead to real behavior across the two configurable kits (besides the four recurring V1 actions); this is not the vertical-slice count. Recheck the new ruleset digest for this manifest; no campaign or V1 replay codec changed.


## Guarded side and a self-triggered lateral step

- **Заслон (Страж):** spend 2 charge on a finite panel. It only protects when the player is behind that panel and the enemy on the facing side; the segment from player to opponent has to cross the actual guarded panel. A previously locked warning is never claimed. A real strike the normal guard/dash didn't already cover can be absorbed once, and the original disk coordinates, radius, and timing do not change. Turning the panel backwards, putting it in after the warning, or not being in the cover region does not block the strike.
- **Скользящий узел (Ловчий):** spend 2 charge on a short one-way line. A normal movement across its outward side triggers one perpendicular displacement (144 world units for cardinal aim); it does not affect an opponent, a player's dash, or an already chosen attack target. The line and displacement direction are visible. It may carry the player out of a locked disk or make a bad approach worse by moving them back inside. No immunity or auto-defense.

Both can be selected into a draft slot with controller A and still require the menu's explicit new-round confirmation. Cues are drawn from the registry’s point, width and direction. The deterministic probe exercises actual damage, ward priority behind a successful guard, a late/reverse panel failure, a slip that avoids 6 damage and another that causes 6 damage, unchanged warning geometry and byte-equivalent replay. There are ten additional V2 training effects and four live selectable actions; the next six table candidates remain design only.

## Two more domain exercises, not selectable in the current codec

- **Стяжка брони (Страж):** spend 2 charge while the enemy recovers and an aimed close flank is exposed. With the earlier attack bearing pinned, a subsequent *approach* turn outside the original 90° arc can delay ten motion ticks. It does not force the enemy to turn, change its position, cancel a current telegraph or make damage. A frontal cast during windup pays and does nothing; even a successful attachment gives no benefit when the enemy stays on its original bearing. A ring and bearing line are prepared to indicate the restriction if the slot becomes selectable.
- **Открытый запал (Ловчий):** spend 3 charge on a directed visible point. It needs eight continuous visible approach ticks within range before contact; sight is a deterministic segment test against a small cover circle in the isolated arena. Once a moving foe reaches a warmed point, it physically detours to the previewed reserve point, with no teleport, damage or existing warning retarget. A point placed too late is broken on contact and produces the original pursuit trace. There is also a marked cover circle and a warmup indicator.

The current experimental codec allowlist does not include either ID. They are **isolated tested rules, not playable slots**. Keep the denominator at ten selectable extra V2 training effects and four live actions. Neither ability is in V1 or the expedition. Four other planned actions are still paper only: Frontal Brace, Unburden, Rig Cut, Cross Bearing.

After editor import, run isolated domain tests with:

    godot --headless --path game --script ../tests/action_registry_plate_fuse.gd

This mode starts the real fixture, tests the paid domain effect directly in the training registry, then observes the actual movement/timing/damage. It does not mint a slot or claim gamepad/replay acceptance. A separate mode (add two dashes then --bound) is prepared for the owner of the V2 boundary: it must fail with no new allowlist, and after independent authorization it must exercise actual menu acceptance, RB and the V2 recorded replay. The current patch intentionally does not change the codec.
