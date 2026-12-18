# Retension: private, version-bound local replay

Opt-in engineering proof only. There is no ordinary launcher entry, reward, loadout change, unlocked ordinary command, profile migration, settlement or native worker in this change. The old disposable room is still the default for its existing private callers. The journal mode is confined to a trusted, explicitly enabled private Host or test harness with a dedicated sibling directory named `retension_wal`; it cannot point to the camp directory, game project or default user data.

## Authority and recovery boundary

- The accepted `Camp.inspect` verifier replays the genuine first lift and checks its checkpoint before either room opens. The canonical owner, original Trapper role, verified camp tip/heads/run, rules pin, prior cohort, and exact naked Quarry threat-0 board bind the separate `quarry-private-retension-journal/1` genesis. The persisted state is reconstructed from that board; an ordinary combat tape is not input to the new executor. A code change that changes those semantics needs a new, explicit supported version; there is no automatic conversion.
- For each actual viewport frame, stage a copy of the existing `Study.Bound` (including remaining charge, recorded wire-held bit and original mine timer), then use the existing Coordinator non-replacing record writer (temp, flush, verify, rename) under its cooperative lock. Save only the version, scope digest, chained sequence, exact frame, and digest of the complete result. After reading the record back and releasing the lock, install the staged state and render it. No snapshot, UI charge value or arbitrary seed can advance the room.
- There is just one lab lane per provisioned private camp folder/sibling; it caps at **160 frames**. Resume, including a same-Host Back/remount, needs the exact last acknowledged `{seq, tip}` retained by the supervisor **outside** the journal. A cold read validates all names, the exact typed record chain and every re-executed result, with no writes to the journal. It does not derive a resume pin from whatever files happen to survive. No mutable ordinary entries are reused or extended. Old Coordinator on this directory rejects its genesis; old Core rejects the new action opcode. Unversioned replays are not upgraded.
- If the temp exists, a frame is missing, a newer record exists after an unacknowledged rename, the lock is present, or the independent receipt no longer matches, refuse to reopen or spend again. Do not remove pending data, silently truncate, guess which action happened, or default to a fresh attempt. Leave the folder untouched and quarantine that trial. Roll back the experiment by disabling the explicit opt-in and leaving the separate journal quarantined; there is nothing to undo in ordinary saves. The test only proceeds on a known-complete externally pinned tape.
- The supervisor's receipt is trusted; a malicious owner able to replace both the journal and the independent receipt or deliberately reprovision a separate laboratory root is out of scope. The writer is the existing local Godot writer under private same-owner cooperative custody. Flush/reread/rename plus injected failures are **not** a claim of directory fsync, power-loss guarantees, throughput, multi-process untrusted writer exclusion, unattended crash recovery, Windows acceptance, ordinary portability or completed gameplay release.

## Evidence

A real first Trapper expedition, ordinary victory, genuine chosen item, and actual return by the lift precede journal creation; no arbitrary debug source or required affix. Journal inputs use the real mounted viewport. Starting from a genuine placed mine, keyboard **C** at t10 writes one relocation before the screen changes: remaining 1→0, rearm t18, expiry stays t131. Esc then same-Host remount at t10 replays the accepted pressed edge/charge. **RB** at t22 submits a further real frame but gets `spent_or_held`; it neither moves the mine nor spends again. The same Core mine event hits for 6 at t32. A new Godot process verifies the last externally pinned row at t35 and obtains the same accepted input, state and charge 0.

The fault controls branch from an exact separately copied t9 prefix. Injecting after flush leaves only the pending row; after rename the new row exists, but neither result is shown/acknowledged. Both are refused by cold open with the prior accepted receipt, and neither permits a fresh open. Removing every row starting with the paid t10 from another copy also fails against the previously accepted t35 receipt. The source camp and confirmed main trial journal bytes remain unchanged on all checks.

Headless source and separate Linux PCK both pass **29 write + 4 cold checks**. Independent new camps give different authentic scope/tip values; the full common gameplay digest over typed frames and recomputed outcomes matches: `feec6bf95748570d7fff824fe011d0c4de3bd0df78488b37e28456ffbbab5d13`. The cold control deliberately trims a separate test copy; use a fresh output directory for each write/cold pair.

## Reproduce

From checkout with Godot 4.8 and empty output directories outside the project (choose a writable volume):
```bash
work="$(mktemp -d)"
mkdir "$work/source" "$work/pck" "$work/isolated" "$work/isolated/runner"
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_retension_persisted.gd" -- "$work/source" write
godot --headless --path game --script "$PWD/tests/study_retension_persisted.gd" -- "$work/source" cold
godot --headless --path game --export-pack 'Linux pack smoke' "$work/isolated/quarry.pck"
cp tests/{study_retension_persisted,study_retension_private_room,study_retension_camp_bridge}.gd "$work/isolated/runner/"
(
  cd "$work/isolated"
  godot --headless --main-pack "$PWD/quarry.pck" --script "$PWD/runner/study_retension_persisted.gd" -- "$work/pck" write
  godot --headless --main-pack "$PWD/quarry.pck" --script "$PWD/runner/study_retension_persisted.gd" -- "$work/pck" cold
)
```
