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
