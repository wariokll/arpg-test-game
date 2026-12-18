# Mine Retension: preserve the original expiry

Independent review of `2dc32dd` found a real mechanic flaw: reusing `mine_placed` for both arming and lifetime unintentionally extended the object (by up to 129 ticks under the former conditions), even with only one use. Fix only Retension within the existing zero-kit study; Shield Shift and the ordinary reducer are not being revised. No default or persistent ability is being integrated.

## Frozen repair and checks

Keep the original authentic placement tick and its expiry separately from the relocated position and rearm clock. A mine cannot be re-tensioned before having armed or at/after original expiry. Because the unchanged Core requires `t > armed_tick` and expires before contact at `t >= expiry`, a useful new window requires **armed_tick + 1 < original_expiry**. Otherwise the command is refused with no charge spent, even when the new arm event would narrowly precede expiry but no contact tick exists. Original lifetime is immutable. At the deadline the underlying existing Core must emit its ordinary expiry before prospective contact; the request cannot renew it or put a replacement down before that expiry resolves. Normal placement the following tick can create a genuinely new object.

Use the same committed naked Quarry T0 source as `2dc32dd` and keep its former same-prefix tactical proof. From an original southeast mine at t1 with deadline t131, run stationary honest engine controls (no invented state) from t1:
- actual early request t9 rejected (old arm event still occurs); first allowed t10, new arm at t18 and original expiry t131.
- actual last useful request t121 → new arm t129; only t130 permits a first contact; original expiry t131. Compare t122 (arm t130, no contact before expiry), t123 (arm on expiry), t124 (arm beyond expiry), t130 (last old live tick), t131 (expiry before contact), and t132 (no original mine), all refused without cost.
- separately prove attempted ordinary replacement at t131 remains blocked by the live old object at input and succeeds as a genuinely fresh device at t132. Ensure a second early press long after the rearm window is eligible in principle but the spent action stays spent.
- Retain original early causal comparison (actual +6 and same prior input) and late forfeiture (actual -6 at fixed horizon). No adjustment to the frozen route or motion, no additional acceptance seed.
- Persist exact typed input/output tapes as **test artifacts only**. In a separate process, replay from the same real source journal cloned into isolated scratch (no reading from saved study state), derive the pure binding again, and compare every result, including spent use/rearm/original expiry. Verify original and post-reopen clone files remain byte-identical; this is cold immutable *reconstruction*, not persistent native admission or a CSV/calendar side effect. Compare Counter tapes against the previous study; nothing under ordinary game or Shield Shift changes.

No tuning of damage, route, item loot, clocks or earlier tactics, no party/hardware, no default/native/gamepad promotion.

## Result

| Request on real mine laid t1 | Ordinary events / study decision | Remaining use |
|---|---|---:|
| t9 | Old mine actually arms; this input cannot retension it yet | 1 |
| t10 | First allowed transfer; arms t18, expires originally at t131 | 0 |
| t121 | Last allowed transfer; arms t129, first legal contact is t130, expires t131 | 0 |
| t122 / t123 / t124 / t130 | Refused: prospective first contact is on/after t131 | 1 |
| t131 | Refused: old mine expires, with the **actual Core** expire event and no mine damage | 1 |
| t132 | Refused: original mine absent | 1 |

A separate ordinary Place on t131 genuinely cannot replace the old device before its expiry step. A separate fresh Place on t132 is accepted (new arm t140/deadline t262; no refund of the spent Retension). These stationary boundary tapes verify legal timing and actual expiry, not a claimed hit at t130. The pre-existing causal tapes are unchanged in result: the moved disk catches the real boss at t32 for 6 where the old off-axis disk does not, and retensioning the correctly aimed mine at t31 instead of leaving it forfeits the real t32 hit. The `reseat_repeated` trace requests again at t20 with the relocated mine already armed and within range; availability is blocked solely by the already spent one-use state. No Shield Shift or boss-immunity frame/result changes: canonically reserialized old/new Counter section identical (SHA-256 `38032cdcfcf53da0377d089950ed4377189f4cdea632f2e428445abfc2817785`), likewise boss-immunity section `d7f1ae62ce1308c8a03910b715945aded070e8e2f4d4ee8462da9d956216c889`.

Source and Linux PCK both pass 4,618 checks and produce identical `proof.json` (`adec68db37f1034ca19c831faa730e3b5458eb53fcc766ea9773e7a04ea38733`) and `tapes.json` (`d0b733806490ef3fd9bc586051d708f459f1ccec6457bfc2263937478d978f21`). A second process read the pinned `cold-tape.bin` (`150c56aa6935a6234cd791abdc06dffc78072ff77b32f68687c7dd8d1ee52019`), reopened a copy of the real journal from genesis, then recomputed and matched all 1,666 frames in 14 tapes (1,695 checks; remaining uses, rejected follow-ups and expiry included). Original and reopened-copy file bytes were unchanged. Source and PCK produced the same `cold-proof.json` (`43a82a94691e7b24a0bb7fc94929e092bddb54496d25a6afa8c924e24082549f`); a wrong pinned hash was refused without creating any files. Registry1094, boss33 and ordered Arena golden12 pass.

## Reproduce the cold check

After a normal source or PCK proof from the previous test instructions, use separate empty writable output directories outside the project. Pin the source proof's input SHA from the producer (the exact checked instance is above):
```bash
work="$(mktemp -d)"
mkdir "$work/produce" "$work/reopen"
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_knowledge_content_actions.gd" -- "$work/produce"
pin=$(sha256sum "$work/produce/cold-tape.bin" | cut -d' ' -f1)
godot --headless --path game --script "$PWD/tests/study_knowledge_content_actions.gd" -- cold "$work/produce" "$work/reopen" "$pin"
```
For Linux PCK, replace `--path game` on the two proof invocations with `--main-pack <exported pack>`, leaving the second process and pinned input intact.

**Boundary for product promotion.** The current disposable `Study.open` takes a trusted private Coordinator and checks the consistent committed beacon knowledge, kit and opening, not an independently proven finished expedition or prior return to camp. The supplied acquisition tapes actually won the ordinary fight, kept the beacon and returned by the lift before the next expedition; the study does not enforce that transition. Any future normal interface/authority integration must explicitly establish settled completion and return to camp (not just the knowledge flag), bind the chosen role/slot and original/relocated clocks, and persist the spent optional action and its replay boundary. This repair neither implements that nor provides native/terminal/gamepad or default acceptance.
