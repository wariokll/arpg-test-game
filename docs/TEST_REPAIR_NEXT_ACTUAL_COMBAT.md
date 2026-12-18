# Earned wear → real repair → next ordinary fight

Engineering gate only. Reuse the ordinary gear Repair, the current authoritative ordinary Host, and the private `steady` Guard timing proof. Do not feed the experimental combat state to the ordinary reducer or journal; they do not enable this numeric item effect. Ward-compatible Counter Echo Seal and unchanged Counterpulse signature, not claiming Ward input is active.

Frozen material search: actual fresh ordinary routes `207001…207064`, first real offered Echo Seal with canonical `steady=1`; finish the first genuine victory and beacon offer, keep exactly this item and evacuate. On the first seed in `207101…207132` with an authentic committed Meta risk preview for the exact item and `steady: 1→0`, launch without insurance, accept an ordinary losing replay and verify the actual wear receipt. Record searched offers and failed risk previews; no forced roll or missing-input replacement. No reserved held-outs.

Freeze the common real death checkpoint as an append-only shared prefix; copy into four separate private counterfactual branches. Two pay one stock repair charge for that exact relic via the unmodified ordinary gear UI, two do not. Cancel is non-writing; confirm adds one actual Repair and Meta receipt and cannot give a second charge. Next `207201` is the same real Counter seed/run identity/sole relic I in all branches; **the immediately next ordinary fight**, not cherry-picked to a later boss. Re-check the exact committed route, same item, well-typed commands, authentic prior victories/death WALs, wear history, Meta, selected loadout and the fresh battle opening before issuing a test-only Bound.

- Fixed first-contact window from earlier Steady proof: premature Guard at t37, then real input t52 Guard and t53 Light. Ordinary Host and ordinary journal should accept both identical base replays, with no numerical item effect. The opt-in Bound may reduce future Guard recovery only from the actual effective roll, making t52 ready again and t53 a real Riposte; only the experimental step consumes that numerical effect.
- Timely free control: omit t37 Guard, use the same t52/t53 input; both wear states should equally parry and riposte. No unconditional loot value or general balance acceptance.
- Run the identical accepted Host/control tapes through the independently verified shadow binding for the relevant first 53 ticks and report ordinary vs opt-in separately. Press-and-release through the actual viewport, commit normal battle results and verify actual accepted WALs. Unaltered ordinary history and first-return/source byte pins. The opt-in can change a decision, not a normative game result, native Ward/Trail spend or a public skill count.

## Result

Material seed 207001 offered an Echo Seal without the needed roll. On the second genuine attempt, 207002 offered canonical Echo Seal `885e868a4d3310cc1dd1d578ed1cea228b27df2c42f882d4af910d1e7f925e48` with `steady=1`; it was actually retained, taken through the lift, selected, and used without insurance. The first valid planned risk at 207101 was recorded by the ordinary launch and the accepted death caused exactly `steady 1→0`. The two independent hypothetical repaired copies each verified the real ordinary confirmation text, preserved every byte on Cancel, paid one charge on Accept, restored that exact relic without editing its original bytes, and rejected the same payment on resubmit. Neither the unchosen offers nor the initial shared death journal were edited to force this result.

All four actual immediate next bouts were the **Gantry (Мостки)** fixture at the same seed 207201, role Counter, same live Counterpulse, same item equipped. Two repeated pairs had identical raw inputs and combat output within each pair. The separately verified **loadout-bound challenge and rolling WAL hashes differ** as they should: the effective roll is already part of the authority's deployed-loadout identity, even where current ordinary combat ignores it. The recorded raw 14-byte frame payloads after removing only the per-row chain digest were identical within each pair (early `270c84f1…`, timely `dc7dedb8…`). Each real Host committed the victory and accepted the matching WAL for its own challenge. No shadow frame or settlement was submitted to either host.

| Input policy | Scope | Worn HP t52 / damage t53 | Repaired HP t52 / damage t53 | Ordinary settled terminal |
|---|---|---:|---:|---|
| Premature t37 Guard, then Guard t52 and Light t53 | Actual ordinary Host | 6 / Light 1 | 6 / Light 1 | Both win t215 |
| Same exact accepted inputs, through t53 | Opt-in Steady from committed kit | 6 / Light 1 | **12 / Riposte 6** | Not submitted |
| Free wait, Guard t52 and Light t53 | Actual ordinary Host | 12 / Riposte 6 | 12 / Riposte 6 | Both win t134 |
| Same exact timely accepted inputs, through t53 | Opt-in Steady from committed kit | 12 / Riposte 6 | 12 / Riposte 6 | Not submitted |

In the early opt-in case the real first warning and attack geometry are unchanged. The guard next-ready tick from t37 is 53 while worn, 52 after repair. On the same input, that one tick enables a real parry and conditional Riposte. The free timely choice is equally strong at this contact, so this is not unconditional value or evidence that a particular player should spend the charge. The zero-effect worn case matches every ordinary contact frame. A wrong pinned tip, reopening the already used fresh scope, adding a client numeric field, and a one-byte change in the real historical death WAL are rejected without changes by the test issuer.

## Reproduce

From the checkout (Godot 4.8, fresh writable folders outside the project):
```bash
work="$(mktemp -d)"
mkdir "$work/source" "$work/pack"
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_repair_next_actual_combat.gd" -- "$work/source"
godot --headless --path game --export-pack 'Linux pack smoke' "$work/quarry.pck"
godot --headless --main-pack "$work/quarry.pck" --script "$PWD/tests/study_repair_next_actual_combat.gd" -- "$work/pack"
```

Source and Linux PCK each pass 64 checks, byte-identical complete proof `c883d5d0e128eb0cb36c60808d49590dc4e49d48ee2fc613f3d32a6fadbfb50c` and stdout `f32feb0d36f0a7e9619694faba00563338b117e6492b77d0204b6d861ad270f5`. Independent ordinary repair regressions 40/40 and prior private steady 438/438 pass. No authored combat parameters, production code, controller actions, items, or existing proof scopes were modified.

**Remaining release blocker:** the current ordinary Duel, WAL resume and authority settlement all re-run old Core, which does not read numeric `effective_rolls`; the normal repaired item therefore still has no ordinary HP/damage difference in the measured encounter. Do not copy the shadow output into the existing ordinary ledger or widen the distinct Ward admission. To change the real game, a separately authorized versioned action executor must carry the bound committed effective value and identical effect order through live input, WAL decoding/cold replay and terminal settlement, with old replay and opted-in rollback tests. This pair does not prove that integration, native Ward/Trail spend, paid skill availability, the loot economy or balance.
