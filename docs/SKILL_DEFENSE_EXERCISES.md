# Frontal brace and unburden: isolated defense exercises

These two mechanics are runnable domain exercises, not registered skill slots. No V2 allowlist, menu, controller binding, render UI, production V1/Authority/WAL, existing save, or expedition action is changed. The exercise feeds a scripted training impact at tick 12 and genuine Core movement/input around it. The scripted root and projectile are local to the example, not existing campaign effects.

    godot --headless --path game --script ../tests/action_registry_defense_exercises.gd

## State chart

**Frontal Brace (Фронтальный упор)**

1. An explicit directional press reserves two charge, clears the previous guard state, stores a fixed 45° half-angle, and reserves one cooldown. During setup and ready stance, voluntary movement and other combat inputs are withheld. Holding does not rotate, refresh or charge again.
2. Setup lasts four ticks, so the first valid block is on press + 4. An active stance accepts one geometrically frontal line packet, never an area disk. Success does not create a riposte. Wrong facing, flank shot, disk, early packet or releasing beforehand defeats it.
3. Release, absorption or expiry stops the active blocking stance. The prior physical press remains held until an actual release; expiry or absorption cannot cause another press. Clocked cooldown continues independently. Facing, start and end boundary are available as detached preview values.

**Unburden (Сброс груза)**

1. The exercise root occupies ticks [4,18): voluntary walk and dash do not move the actor. A clear requires a root and a *ready, uncommitted guard* in addition to three charge. The root is real movement control, not a cosmetic icon.
2. Confirming clear removes the motion lock, costs a tap (no teleport, dash, or new defense), consumes the ready guard for 18 ticks and starts its own cooldown. Ordinary movement works on the next tick.
3. It improves a necessary escape: identical movement intent gets 168 units away and avoids 6 damage, against the control's zero travel and 6 damage. The same choice is worse in place: the otherwise-safe guard is not available, changing zero damage into six. Without a real root or available guard, no charge is spent.

The probes also check inclusive ray bounds, the cone edge, exact effect timing, no invented physical hold, unchanged pre-event V1 snapshots with neutral input, wrong source/shape, unchanged incoming state, and byte-repeatable **exercise** traces. This does not claim expedition replay compatibility or V2 recorded frames for these two actions.

## Transferable action primitives for eventual V2 authority

| Primitive | Contract to extract, not a production patch | Acceptance before integration |
|---|---|---|
| Versioned action descriptor | Authoritative ruleset resolves locked ordinal into typed action and geometry; player input contains ordinal, quantified aim and explicit edges only. Each permission/funding predicate has a reason separate from replay admission. | Verified authority output, wrong/unknown/duplicate slot rejection, untouched historical V1 serial bytes and route checksums. |
| Atomic resource reservation | Press reserves once at a defined tick after an eligible evaluation. Detached status descriptor includes energy, independent cooldown and optional shareable recovery. Refund, consume, cancel and miss are explicit new-rule outcomes, never free casts from held input. | Replay through save/reopen with same funding result on the last cooldown tick, wrong input with zero side effects, equal policy competition. |
| Half-open temporal window | Versioned definitions of setup, ready, recovery, status expiry and support for attempted edge release. Persist clock and hold identity through the same authoritative prefix; no wall-clock simulation. | Verify ticks before, exactly at, and after each boundary; reorder duplicate presses and refuse unavailable replay scope. |
| Data-only geometry and previews | Integer squared distances, cone using dot/cross, directed line using projection and signed crossing; return detached region, fixed facing and blocked reason, with explicit world→camera transform if drawn. The headless proof uses *same* geometry function, not a mocked tooltip. | Direction/cardinal/diagonal/negative/boundary tests and visual/nonvisual cues; do not activate untested boss/projectile geometry. |
| Named phase hooks | Define ordered phases: resolve edge/reserve, motion gating, enemy motion/lock, geometric candidate, immunity/block, apply damage/eviction, terminal. Snapshot/trace capture cannot rerun a side effect. Avoid duplicating Core business logic; pass typed event stream until an authorized V2 implementation exists. | Test simultaneous impact/refund/terminal ordering, production-semantics frame goldens, no phantom hit or disallowed hazard rewrite. |
| Resumable typed exercise/encounter | Immutable battle configuration, current actor status, last accepted press, effects, and byte replay all belong to the same committed scope. Keep exercise fixture override outside campaign WAL and don't invent automatic resume semantics. | Coordinate actual resumed prefixes and ruleset lifecycle with Meta/Core before adding live endpoints; projector, source, Windows/Linux, and holdout benefit/cost evidence separately. |

Existing counts after this work: **4 live** independent selectable actions; **10 additional** selectable in prior V2 training menu; **4 domain-only** (Plate, Fuse, Brace, Unburden), and **2 paper-only** (Rig Cut, Cross Bearing). None of these exercise checks can promote a domain-only action or a skill-count release gate.
