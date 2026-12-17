# Incremental V2 route acknowledgements (in memory)
This is a stage step after the true room/boss route rehearsal. A fixture
opens the same real route with a frozen scoped kit, then accepts seven-byte
frames one at a time. Admission, engine outcome, attempt, and predecessor
digest are checked before advancing. The acknowledgement is explicitly
`memory_ack` and `durable:false`. It can be reissued for the most recent
identical frame, but an older frontier cannot admit different input.

A separately created route with the identical frozen admission can
reconstruct a prefix and compare it to an already trusted acknowledgement.
The attempt stays unchanged if the reconstructed tape differs, even when
the altered bytes could be valid input. The digest is not authentication:
untrusted callers cannot supply both their own preferred digest and tape as
a durable record. There is no storage, journaling, network, OS interruption
or gameplay UI in this step.

A complete stream closes only after the whole accepted input replay matches
its incremental projected boss snapshot and held key. Final outcome is
calculated, never a caller's claim. Identical close is idempotent while still
in the same scope. Existing V1, live routing, save state and rewards are not
used. Tests drive two actual room-to-boss routes after an artificial fresh
reconstruction at a held skill: Stone Debt tick 55 and Return Thread tick
170. They reach the same receipts as uninterrupted victories.

```sh
python3 tests/staged_v2_stream_manifest.py
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/staged_v2_route_stream.gd"
```
