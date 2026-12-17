# Test-only SQLite checkpoints through process exits

The subprocess uses the same in-memory stream for a real normal room, via
the beacon to the Quarry Boss. It emits three consecutive exact prefix
witnesses around an accepted held-skill tick. The supervisor kills this
specific producer and uses the witnesses to drive a fresh **test-only**
SQLite store transaction, never a game profile. That separate store process
is killed before commit or after commit but before delivering a reply. The
database retains only the previous or the committed prefix as appropriate,
not the produced-but-never-submitted next tick.

A new Godot process derives the identical route and ticket on its own and
reconstructs from the retained bytes and held acknowledgement. Both rooms
and the actual boss still use V2 input. Both origins finish with their same
pure receipts regardless of the interruption point. A legal single-byte
alteration of the stored prefix with an unchanged trusted acknowledgement
is refused; late retries with a stale expected row do not overwrite it.

```sh
godot --headless --path game --editor --import --quit
python3 tests/staged_v2_route_checkpoint.py
```

This Linux evidence is not a permanent profile, Windows or power-loss
qualification, a real-time throughput test, or a storage API for the game.
The test checkpoints entire tapes around one fixed encounter and uses a
supervisor-controlled private SQLite database. It assumes that trusted
checkpoint custody, not cryptographic protection against a party that can
replace both the database and its acknowledgement. No live launcher,
V1 data, loot or user work is involved.
