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
