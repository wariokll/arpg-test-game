# Retension Room focus hygiene

The private room distinguishes a queued next-frame Retension from the physical C or RB gesture. Losing application focus still stops the clock, clears motion/pending wire and drops the queue. It must not pretend a physical release occurred. Both physically down identities survive until their own actual release; keyboard identity includes its device, while controller events remain restricted to the already pinned controller. A foreign/other/echo release does not authorize a new press. No change to keys, game clock, room admission, normal controls, combat, expiry or balance. If the OS never delivers an up while unfocused, the next matching up still arms future input; a repeated down before it does not.

| Real viewport case per C/RB | Before the repeated down | Result with fix | Positive paired branch |
|---|---|---|---|
| queued | t9 has a pending optional input, blur drops it before Core | t9 and t10 ordinary neutral; no phantom or charge loss | matching up + fresh at t11 |
| before_t10 | t9 actually issued, unavailable on that mine's arm frame; its wire-held latch is still on | t10 no command, mine fixed at (91,91), remaining 1 | matching up + fresh at t11 |
| after_t10 | t9 actually issued; normal t10 has **already cleared Core's wire latch**, but the hardware button never released | t11 no command, mine fixed at (91,91), remaining 1 | matching up + fresh at t12 |

Each branch has the same legal T0 exact first-camp source, an actual placed mine and independently delivered app focus notifications. The attempted foreign same-button release uses device 1, plus the other binding on device 0, plus an echoed keyboard release for C. The next duplicate is unmarked, not just a Godot echo. Matching up/new physical C/RB moves the mine to (129,45), preserves its original expiry t131, and causes the actual mine hit for 6 on t32. Same-prefix controls that do not issue the fresh edge leave the 30 HP enemy unchanged; accepted branches leave 24 HP. The subsequent ordinary walking input works even with another duplicate down. The real first-return journal and normal desk focus are restored unchanged after the test in every scene.

**Verified regression, not speculation about t10:** On an independent copy of old `d3c59f6`, the targeted `after_t10` test exits 1 with **t11 action_bits 4096, mine (129,45), charge 0**. Applying only the lifetime of the physical latch but omitting keyboard device identity independently reproduces the same t11 result with the foreign keyup. In contrast, the immediate t10 case follows a wire-held t9; an incorrectly queued t10 before the fix could still be refused by the existing Bound. It is not claimed to have spent there.

Source and Linux PCK both pass 765 checks, 12 disposable rooms, identical event/raw outputs except for the intentionally independent no-debug camp instance and tip. Canonical identical gameplay SHA-256 `6d2fe11e6e83f10b115816fa9109c5ff35eaa4b0c5e20619c1a6ec67cd146b72`; raw source and packed stdout both `4243f47ac124b3a30fca12808cb0ad3cf63cbcc7f6a12a9690727ff2408448f2`. Original room regression passed 286 checks. Synthetic viewport/application focus only; no physical controller or Windows claims.

## Reproduce

From the checkout (Godot 4.8, fresh writable folders outside the project):
```bash
work="$(mktemp -d)"
mkdir "$work/source" "$work/pack"
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_retension_focus_hygiene.gd" -- "$work/source"
godot --headless --path game --export-pack 'Linux pack smoke' "$work/quarry.pck"
godot --headless --main-pack "$work/quarry.pck" --script "$PWD/tests/study_retension_focus_hygiene.gd" -- "$work/pack"
```
For the targeted reproduction on a private pre-fix copy, copy only the new test file into that checkout and pass an empty output directory followed by `after_t10`; preserve the failing output, don't modify the baseline.

## Background input, separate process test

`tests/study_retension_background_pause.gd` holds synthetic `FOCUS_OUT` without a matching `IN` while sending actual viewport events. Both keyboard and controller generations start from a real returned-camp proof. Start, step, movement, aim, and button signals cannot advance the paused private room. An observed new background C/RB down is quarantined, not queued; only its own release may remove it. On focus return, there is no auto-play or auto-release. If release was missed, a brief instruction explains how to unlock it without spending the attempt.

The old baseline lets LB and N advance t10→t12 during OUT (negative record). The updated source and mounted Linux PCK instead hold t10 in all four cases, then accept the next actual released-and-pressed event at t12, and the same mine produces the actual +6 at t32. No default project setting or controls were changed. Events dropped completely by the OS, physical devices, Windows, and actual Alt-Tab routing remain untested.
