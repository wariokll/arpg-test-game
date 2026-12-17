# Optional skill loadouts: a protocol boundary, not a save migration

**Design proposal, not shipping code.** There are four independently selectable commands on current production routes. Two additional commands are playable in an isolated training scene; the following two mechanics are reflected by executable *design drills* but have no controller binding or production integration. None changes the expedition count.

## Isolated second pair

Run `godot --headless --path game --script ../tests/intent_drills.gd` after the normal editor import. Parameters: `game/training/intent_drills/rules.json`. The two executable operators are intentionally different from a bigger attack, first-pair shove or return.

| Mechanic | Control experiment on reachable fixture states | Counterexample actually exercised |
|---|---|---|
| Stone Debt (Страж) | After an actual parry, bank the unspent riposte window instead of striking. A later spend in *approach* pins both enemy position and first acquisition for 12 ticks, without knockback, damage or extending any existing telegraph. Normal player input and hit resolution still run. | The ordinary immediate riposte removes 6 HP; banking removes 0. Trying to spend during an existing attack cannot bend or cancel it. Stalling ends on exactly the 13th step. |
| False Trail (Ловчий) | Place a decoy in one of eight directions. Only the next newly created fixture disk targets that point: same radius, damage, attack ticks and shape. Player and enemy do not teleport. The issued warning event and queried hazard agree. | In a paired trace, waiting at the initial position avoids 6 damage versus no decoy; walking onto the decoy instead *takes* 6 damage where no decoy is safe. Placement after a warning does not retarget it. |

No boss/elite AI compatibility or skill-kit balance is inferred. The drills never accept expedition tickets and are not another pair of deployed skills. Promotion requires a live input/HUD binding, a new authoritative ruleset and equip flow, neutral legacy goldens and paired balance and readability checks.

## Class actions versus item modifiers

Confirmed with the Core owner: `counterpulse` and `trap_fan` change shapes of an existing LIGHT/PLACE. They do **not** require new frame fields, new buttons, or additional skill count. Decide their rules from the loaded, authorized equipment and any bound ruleset; never from client-reported item IDs or guessed UI effects.

## Proposed authorization and wire model

- Keep the existing route stamp, seven-field InputFrame v1, loadout semantics, replay dispatch, serialization, and checksums untouched for all issued legacy tickets. Without a trusted new marker, run v1 exactly. A malformed new marker is refused, never downgraded.
- For a new ruleset, the Coordinator derives the allowed actions from the committed, owned, class/equipment-compatible loadout and entitlement mechanism chosen by Meta. Freeze immutable ordered slots and ruleset identity **before** issuing the combat challenge. Reject duplicate/ineligible skills, foreign class IDs, unknown rule versions, out-of-range ordinal, impossible simultaneous actions and mismatched digest. Never trust a list of IDs supplied by the HUD or an unverified prospective equipment view.
- Store/pin a canonical ruleset identifier, versioned data digest and ordered loadout digest in the authorized new launch/challenge. Use fixed serialization of compact fields/order and domain-separated hashes. Pass a ticket-bound ordinal in a strictly versioned frame codec; skill names, mutable parameters and extra keys in the frame are rejected. The decoder maps a valid ordinal into the immutable loadout, then lets the normal simulation resolve whether the action actually succeeds (cooldown, missing charge, miss). A whiff is a valid replayed input, not a divergent error.
- Keep fixed-clock movement/aim axes and explicit release/edge semantics (holding a button must not re-arm an anchor). When a future loadout includes held/channelled actions, specify press/release changes in v2 itself before freezing the schema. Do not mix v1 and v2 frames within a ticket. The combat journal prefix additionally binds ruleset digest/loadout digest; it cannot switch kits or replay into a different run. Restart and migration design belong to Meta.
- Replay uses the original versioned implementation and frozen parameters, never recalculates past loadouts from a now-changed inventory, database, or UI state. Old SHA/byte goldens stay unchanged. Unsupported future versions fail with recoverable diagnostics instead of inventing a fallback result.

## Input proposal

- In camp: choose class, then select an actual optional slot and a skill from the eligible list (controller focus/navigation + explicit confirm/back, keyboard, mouse). Show full current → candidate behavior, not just numbers. Do not autoswap another slot or silently discard the prior skill. Up to four equipped optional actions from a wider learned pool avoids requiring twenty buttons. This is a proposed carrying capacity, not a content count.
- Battle retains common attack and dash (A / B, F or primary mouse / Space). Optional X/Y/LB/RB are four *fixed logical slots*. Default legacy-like kits can keep guard on X and mine on Y; keyboard optional bindings can be labelled Q/E/C/V. Freeze mappings of logical slots to skills for that battle; players may remap physical controls locally without changing replay. B can mean back in a menu but must remain dash in combat; Start/Back semantics must respect existing pause/focus boundaries. No new gameplay input from a binding assignment or menu closing event.
- Show a compact pixel icon, current physical binding, ready state and cooldown per equipped slot. Display entity charge/anchor/expiry only for skills that actually use those states. KB/pad switching must not fabricate a new input or cancel an existing action. Do not overwrite any existing persistent keybinding.
- Collect an independent acceptance gate before enabling v2: old-byte fixture/boss goldens and old journal resume in both shipped platforms; deterministic press/release replay at different render cadences through real input adapters; honest damage/control/counterexample for each action; exact geometry and controller path from camp through first boss; failure for swapped map, injected string ID, mismatched digest, empty or forged slot, mixed frames and prefix from another ticket; wear/change after launch cannot change old replay; no duplication of result/loot after interruption.

No part of this proposal registers a new production frame codec, binds a campaign button, mints a skill entitlement, or changes the live economy.
