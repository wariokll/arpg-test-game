# Disposable Linux rehearsal: settle a staged Quarry boss once

This is not a save system and has no game entry point. The tests provision a
fresh private temporary root for one fixed encounter. A Godot child derives
the ticket from its own frozen fixture and runs the real staged Quarry boss
replay. Python stores only this fixture's evidence: no inventory, progression,
reward, application profile, native Windows write path, or V1 journal.

There is one mandatory state file. OPEN contains the frozen scope. SETTLED
contains the exact same scope, immutable raw input and independently replayed
result. Both use the version prefix, canonical ASCII encoding and trailing
SHA-256. The hash detects a broken encoding; it is not authority to award loot.
Even a re-hashed result must match a fresh Godot replay. No missing, legacy,
corrupt, stale or foreign file becomes a new OPEN record.

The fixture already has a private stable lock inode. Each submit checks its
scope, locks that inode, reopens state, writes a same-directory temp, fsyncs
it, checks loaded bytes, replaces state and fsyncs the directory before
returning its receipt. An identical retry gives the same digest without
replacing an inode; a different legal tape with the same outcome conflicts.
A rejected request does not consume any pending file.

```sh
godot --headless --path game --editor --import --quit
python3 tests/staged_boss_durable_check.py
```

The test sends SIGKILL only to its own disposable process at five barriers
(before/partway through write, after temp sync, after rename, after directory
sync), verifies the state seen by a different process, and races two submitting
processes with equal and different inputs. It also checks exact no-write
refusals. These are process-stop and restart tests in Linux, not power-loss or
Windows replacement proof. The test assumes a private directory and cooperating
writers sharing the fixture lock. No claim is made for rollback of the entire
directory, OS bypass, arbitrary attacker-written disk bytes, or real saves.
