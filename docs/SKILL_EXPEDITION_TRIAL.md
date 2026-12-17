# A one-ticket V2 training expedition

This is a small, isolated end-to-end harness using the existing experimental input codec and training combat registry. It runs the original quarries' duel fixture and does not instantiate the campaign, production Authority, existing menus, any WAL or a computer profile. It is not a recovery path, release build, or proof of historical V1 replay support. No action allowlists change. No domain-only action becomes playable.

From the repo root, after Godot editor import:

    godot --headless --path game --script ../tests/expedition_trial_v2.gd

## The exercise

1. Pick four distinct skills for the Counter in a definite order. The selected kit puts **Shove** in the fourth optional slot (RB). The synthetic desk uses an externally supplied lab profile/scope, duplicates the selected values, and uses the existing ruleset map to freeze slots, version and rules digest before granting one ticket. A detached payload and lock allow the client's own battle logic to prepare frames, not to assert an outcome.
2. Open that exact ticket once. The existing V2 binary encoder drives the real fixture through the current registry. At tick 31, RB executes Shove through ordinal 6; the player then parries and counters rather than guessing an outcome. The committed fixture is won on tick 147, with 12 player HP.
3. Submit the full input list to the isolated desk. It checks the stored context and expected stamp again, replays via the existing registry, and only accepts a terminal state. The detached receipt is derived from the verified replay and one in-memory transition. The loss counterpart is accepted as a real terminal event but receives zero training credit. A credit is a test label, never inventory, money, or a campaign reward.

Expected rejections include wrong-origin kit, duplicate slot, post-issue slot edits, forged maps even with new SHA/challenge, wrong desk scope with an otherwise identical loadout, repeated tick, nonterminal list, reopening or submitting twice, and extra fields. A checksum measures resource linkage and determinism, not security authentication. The synthetic authority's original context is held separately from the request. This is intentionally per-object and in-memory: the exact same valid inputs independently submitted under a different, genuinely opened ticket are legal actions; it does not promise global once-only behavior or process-restart recovery.

The harness exercises the intended narrow bridge, **external frozen loadout → actual gameplay frames → verified terminal receipt**, before any consideration of live feature enablement. Existing live/extra/domain-only counts remain 4 / 10 / 6.
