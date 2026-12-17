# Isolated replay router (prototype)

`replay_dispatcher.gd::replay(protocol, context, frames)` takes an exact string
version from an **already selected immutable context**, independently of any
input-frame bytes. The two supported modes are:

| Protocol | Context keys (exact) | Accepted existing wire |
|---|---|---|
| `combat_v1` | `{origin,encounter,threat,rule_ids}` | Array of existing seven-key InputFrame dictionaries |
| `training-action-registry-v2` | `{trusted_context,stamp,expected_sha}` | Array of canonical packed seven-byte frames; each contains its own exact version byte |

Typical V1 context: `{origin:"counter",encounter:"fixture",threat:0,rule_ids:[]}`.
V1 delegates to the original combat replay, with no serialization or translation.
The V2 context is for the isolated training registry only; the stamp is bound
against the **held** origin, ticket scope, manifest and expected digest. The
caller must source those expected values from its trusted immutable context,
not accept the recording's self-computed digest. The bridge does not mint
locks, choose loadouts, issue tickets or grant authority.

For either branch the native reducer's `{ok,state,trace,error}` is returned
unchanged. An unknown selector, outer type mismatch or invalid V2 lock returns
the same shape with no accepted state or trace. A malformed record after a
valid prefix leaves that reducer's normal prefix and error; the bridge does
not reinterpret any subsequent frame or try the other protocol. Treat any
`ok=false` as a rejected replay, even when the accepted prefix is supplied
for debugging.

Smoke:
`godot --headless --path game --script "$PWD/tests/replay_dispatcher_proto.gd"`.
No live Authority, WAL, journal, ticket, Duel or training input handler
calls this prototype. The fixture training registry and live V1 rules are
unchanged. Promotion requires a separately reviewed and explicitly versioned
authority path; this code does not propose a V2 migration for existing saves.

## External compatibility matrix

`bash tests/replay_dispatcher_matrix.sh [optional-mounted-pack]` archives the
pinned pre-router **tree** `d5b48e7d3efc11256cde26a1c4a710e14bfd0573` (default
locally named by commit `f89116c`). If history was rebased, pass
`REPLAY_LEGACY_REF` pointing to the same tree. A prior Godot process writes
32 fixture recordings and hashes of its complete native outcomes, including
accepted prefixes on malformed streams. The current reader first verifies
the whole independent artifact SHA-256, reconstructs the recording from
declared chunks in order, and checks the exact response bytes against those
hashes. It also checks the separately recorded accepted prefix length, error
and terminal status, and rejects an appended byte under the old artifact hash.

The table covers both archetypes, fixture/elite/boss V1, both boss threat
tiers and legacy frame shape even with an active signature, as well as binary
training presses/holds/releases crossing transport chunk boundaries. Fault
vectors include lost/swapped chunks, V1/V2 splice records, detached suffixes,
an attempt to continue a terminal battle, unsupported version, inner
version/ordinal/edge mismatches and a self-hashed forged lock. The 18 accepted
and 14 rejected cases are deterministic protocol evidence, not gameplay or
balance statistics. Chunk metadata here is private evidence transport; it
does not add a streaming or journal API and must not be used to resume a
partially accepted gameplay recording.

После расширения учебного manifest контроль использует два отдельных процесса writer. Для старого дерева весь V1 сравнивается по полным байтам, а каждый старый V2 с другим закреплённым manifest явно получает `protocol_lock` без чтения кадров. Текущий V2 сравнивается с отдельным прямым writer на том же текущем manifest; в обеих группах проверяются границы частей и замена байта. Это совместимость принятой версии, не обещание воспроизводить любой когда-либо существовавший учебный черновик. Для `tests/replay_dispatcher_matrix.sh` нужен архивируемый публичный `e9d2fed` в истории локального Git или `REPLAY_LEGACY_REF` с точно тем же деревом. Текущий checkout должен быть зафиксирован; изменение game/data без commit отклоняется.
