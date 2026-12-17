# Route rehearsal for a clean V2 profile
This is an isolated, memory-only rehearsal of route authority, not a launch
path or release. It constructs the actual existing Sluice graph. A new V2-marked
fixture must explicitly choose no gear. Its profile, origin, ordered kit,
route graph, source-manifest digest, and both experimental boss manifests are
fixed before any room. No profile is opened or created on disk.

Normal rooms use the seven-byte V2 protocol and the same existing combat rules.
A boss-specific slot is empty temporarily but never changes ordinal; an early
request to use it is rejected. At the boss, the route derives the independently
pinned skill adapter and binds its internal ticket to the real outer attempt.
The caller cannot provide a V1 transcript, declare victory, choose an unlocked
manifest, skip a room, or treat a prefix as terminal. Both ordinary phases and
the boss take V2 tapes. In this draft threat is fixed to 0. No scaling or loot
balance claim is tied to these routes.

Two fixtures run from landing, through a real entry battle to the beacon and
actual boss, with the seed-1 spillway covered. Each includes the accepted raw
boss tape with an independent SHA check. Arrival at the beacon is deliberately
a no-reward transition; no items are offered or kept and a successful boss
does not modify player data. A real tick-3600 draw starts a new attempt with a
new challenge, and a death closes without loot. Retries during the same
in-memory attempt yield the exact same receipt; this is not durable recovery.

```sh
python3 tests/staged_v2_route_manifest.py
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/staged_v2_route.gd"
```

Later gates: private native store and OS-specific crash tests; trusted
profile entitlements and the intended reward/evacuation rules; integrate
the real UI without reaching the V1 store. The existing live launcher is
not modified, and V1 is not migrated. No integrated real-time UI or native
gaming performance is implied by these route tests.
