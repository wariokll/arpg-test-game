# Last two planned skills: disconnected route exercises

Run after editor import:

    godot --headless --path game --script ../tests/action_registry_route_exercises.gd

This work does not change any codec, V2 slot whitelist, menu, controller binding, V1 source, dispatcher, journal, or campaign. The exercises use a scripted, isolated fork with an independently moving pursuer and genuine existing player movement. They do not simulate the live enemy scheduler, campaign results, or equipment.

## Rig Cut (Обрыв оснастки)

Choose the endpoint of one of two owned devices using a bounded forward cone. Successful cutting costs two charge, starts cooldown, removes that device, and may close its branch before the synthetic pursuer chooses. The marked pursuer respects the closure; the unmarked pursuer doesn't. A closure on the exact commitment tick is processed *before* commitment, a late cut never changes that choice, and neither case switches an already running pursuit. There is no damage bonus or force. A detached descriptor returns actual aimed endpoint geometry without modifying state.

- **Good:** shut the north route just before a marked pursuer chooses. It walks down the south route and reaches the intact device, instead of walking north.
- **Bad:** use exactly the same aim and timing against an unmarked pursuer. It follows the original north trajectory to an endpoint whose device is now lost. Cutting the unused south route also spends charge without helping.

## Cross Bearing (Перекрёстная наводка)

Latch an armed mobile lure with a press, then confirm by releasing; changing aim before release cannot replace the latched point. First confirmation reserves three charge and opens a short second-mark window. Confirm a *different* armed lure before that window closes to change the next pursuit priority only. A committed pursuit keeps its lure; actively following a selected, moving lure is not a teleport or a replacement of an existing enemy attack. Duplicate marks, unarmed points and orphan releases cannot advance the reservation. Holding across expiry does not re-arm or spend again.

- **Good:** mark North then South when South remains armed longer. The pursuer follows the actual moving lure to its contact radius, whereas default North is already cold at arrival.
- **Bad:** the same swap with reversed lifetimes chooses a now-cold lure instead of the original active one; it pays the same charge. Complete the second marker one tick after the earlier commitment and the old target/path remains unchanged.

## Count and handoff

The 20-action catalogue now has **4 independently selectable in the live route**, **10 additional selectable in its isolated V2 lab**, and **6 exercised only in isolated domain code** (Plate, Fuse, Brace, Unburden, Rig Cut and Cross Bearing). There are no paper-only entries left in that catalogue, but the live acceptance gate is still at four. Successful local exercise replay and binary equality do not imply V2 framing, menu selection, player accessibility, a real encounter scheduler or live safety. Integrating V2 into the real expedition still requires authorized version dispatch and restored-prefix tests, actual player bindings, meaningful route balance and visual clarity.
