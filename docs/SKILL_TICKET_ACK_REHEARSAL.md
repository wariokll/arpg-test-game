# One interrupted V2 training ticket, jointly checked by tape and replay

This test-only bridge composes the unmodified **training desk** and **V2 ACK tape rehearsal**. It does not import or edit V1, a production scene/Authority, a journal writer, a user save, or the experimental codec. The fixture is one ordinary training duel, not the campaign. It tests the experimental handshake before any live rollout.

    python3 tests/training_ticket_resume.py

The supervisor uses a disposable directory and two separate Godot processes. It starts a local producer that selects four skills, issues a fixture ticket, and runs 31 verified binary inputs. The 31st frame presses RB (slot 6, Shove). The producer stores and closes the tape, signals the exact challenge/loadout digest and acknowledged SHA chain *out of band* on its stdout, and waits. No receipt exists in that process. The supervisor interrupts only this fixture process and confirms actual SIGKILL on Linux.

The fresh process derives the same fixture ticket independently, checks the producer ACK, and calls the existing tape reader. It reconstructs valid snapshots by replay from tick 1. At tick 31, the slot is still Shove, RB is held, and energy is 3. HOLD then RELEASE must not charge or execute Shove again. The continuation wins at tick 147, matches an uninterrupted replay byte-for-byte, then earns one receipt from the desk's independent replay. Repeated receipt acceptance is refused.

The test compares corrupt/adversarial exercise data without modifying the original file: a different legal input at the acknowledged tick with its row hash recomputed, a new hashed but illegal duplicate press after the acknowledged prefix, a truncated acknowledged row, and a same-profile stamp with substituted slots. It also sends an illegal frame directly to the desk to prove the final receipt cannot depend on caller claims. Nonterminal tape recovery never settles a result.

This is an in-memory desk with a deterministic fixture ticket and a test supervisor holding the trusted ACK. It proves that the two existing experimental interfaces can be composed, **not** that a live desk persists/recovers that trust source, or that terminal state is settled exactly once across multiple real app restarts. Power-loss/disk durability, multiwriter serialization and production crash ordering are separate acceptance gates.

For a mounted PCK, pass `--pack /absolute/test.pck`. The Linux cloud verifies the Linux and Windows pack formats with the Linux Godot editor; it does not run a native released Windows binary. The proof stands apart from skill-count/vertical-slice acceptance.
