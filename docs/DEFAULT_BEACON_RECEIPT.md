# The Beacon's secured item in the ordinary expedition
The default folio rail previously showed no confirmation of the
already-owned Beacon item once the offer closed. It also suggested that
evacuation brought additional loot when the evacuation receipt says
none. The rail now names the confirmed item from the current run's
Beacon receipt, or its terminal receipt for results, camp/Arsenal.
Only the exact item already present in owned inventory can be shown.
The cue is static: no action, history, transfer or award is added.

When the player confirms a direct Lift route with this receipt and
no pending loot, the prompt and outcome no longer claim a pickup.
Shorter labels can move the following buttons up on compact layouts;
their focus, action order, size and lateral placement are unchanged.
The cue deliberately does not follow older receipts across other
routes or claim another item that happens to be in the stash.

Verification uses the real default entry, a private journal and fixed
launch entropy. Source and Linux/Windows PCKs checked at 800×600 and
1280×720 on a Linux host. The test visits the same fight and offer,
cancels the offer confirmation, secures exactly one item, visits the
Lift, then checks the exact relic choice in Arsenal. Full battle and
save bytes are compared to an unchanged baseline; only the relevant
controls' vertical positions can differ for shorter copy. Separate
reopen coverage observes the same item from copies of pre-Lift and
terminal journals without changing their bytes.
```sh
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/default_beacon_receipt.gd" -- --proof-dir=NEW_EMPTY_DIRECTORY --beacon-plate
godot --headless --path game --script "$PWD/tests/default_beacon_receipt_reopen.gd" -- DISPOSABLE_COPY_OF_OLD_JOURNAL choose
```
For the 1280×720 route append `--wide`; for an old terminal copy use
`finished` instead of `choose`. Physical inputs or native Windows were
not tested.
