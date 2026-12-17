# Staged V2 expedition boundary: inputs and next gate

**Not an expedition implementation.** This module freezes admission data and
checks a ticket without creating profiles, starting combat, writing progress,
settling rewards or changing the current launcher. The existing proof
`86bfa7a` was a disposable in-memory training ticket + independent ACK tape
recovery. This boundary does not repeat that battle, and its ticket cannot
settle a live expedition. V1 combat keeps its existing
`user://expedition_v2` path and `expedition_journal_v2` marker (despite their
names). The staged path is a separate
`user://expedition_combat_v2_stage/<validated-profile-id>`.

| Step (future real host) | Source of trust and exact boundary |
|---|---|
| Explicit new profile | The host requests `new_profile(id, "explicit_new_profile")`. This only describes a marker and safe relative path. The future writer must require an absent private directory, distinct namespace and non-link ancestry; mark it with the new format before publishing it. Never turn a missing/partial marker into a fresh profile, offer an automatic V1 conversion, or copy/overwrite an existing save. |
| Authorized launch | The controller proposes only `{run_id,slots}`. The stage authority supplies `{profile_id,origin,eligible_ids,manifest_sha,graph_sha}` after checking its stored unlocks and selected content. `freeze_launch(marker, entitlement, proposal)` rejects unentitled/cross-origin/duplicate or malformed IDs and keeps all four ordinals, including empty slots. Hold the canonical launch bytes and SHA in the new authority before issuing combat; neither a menu later changing the proposal nor a caller self-hashing new slots changes the freeze. |
| Route assigns the attempt | The new route authority supplies its **accepted** `{run_id,node,attempt,route_head_sha,encounter,threat}`; the bearer never supplies these as authority. The prototype permits only a future `quarry_boss` binding, not the training fixture. `issue` constructs a profile/origin/run/graph/manifest-bound stamp with the ordered slots and a challenge bound to node/attempt/route head/encounter/threat. Only the held launch SHA and exact loaded manifest can re-issue it. |
| Ticket validation | `bind` reconstructs the expected ticket from the held state, type-compares the offered value and gives the existing V2 codec its authorized lock. Input stays binary seven-byte frame/ordinal/edge; the client never chooses the resolved skill ID. The codec and `training-action-registry-v2` manifest are exercised as a staged compatibility contract, not a live combat rule authorization. An unavailable manifest refuses reopening; do not silently rebind to the latest manifest, regenerate authorization or downgrade to V1. |
| Durable V2 expedition (not built) | Add an actual independently reviewed V2 reducer for a real encounter and a new writer/private namespace, not the training reducer. Persist the launch scope and authoritative per-attempt acknowledgement under the new format before publishing a ticket. Resume replays only exact accepted frames against the pinned manifest and validates the frontier, then derives live state from replay. A verified terminal replay plus a single durable outcome/reward operation is required before success. The compatibility code must keep the old journal entirely intact and fail closed on wrong protocol. |

The remaining promotion gate is actual V2 encounter gameplay and durable
authority: recover a pinned PRESS/HOLD/RELEASE over real interruptions without
a double spend, prove illegal input and stale tickets cannot settle, and
certify repeatable receipt/loot persistence/multiwriter behavior independently.
The lab rehearsal is evidence for its named training protocol only.

Run the isolated source gate:

```sh
bash tests/expedition_v2_stage_boundary.sh
# Or test the new boundary from a mounted pack; legacy probe still runs old source.
bash tests/expedition_v2_stage_boundary.sh /absolute/game.pck
```

The test-only writer creates a disposable V2 marker and frozen launch, plus
a genuine nonempty V1 expedition with the same profile ID in its different
namespace. The first suite checks positive and negative slot authorization,
frozen manifests, foreign profiles, substituted scopes and no downgrade.
The separate process archives the exact pre-boundary source tree and runs its
unchanged V1 loader on the staged directory by deliberate misuse. It refuses
the new marker while its own V1 route still opens. The harness compares all
persistent directory entries and file SHA-256s before and after. The old
low-level loader briefly takes its normal lock before rejecting genesis;
there is no persistent lock, no route/ledger mutation, no fallback profile,
and normal V1 startup does not inspect this stage namespace at all.
