# An isolated V2 route uses the real item and economy rules

This separate laboratory authority starts a fresh, empty in-memory fixture.
No items are equipped in this first proof. It pins the route, stream and
transitive rules and checks the actual item catalog semantically at runtime.
The test grants nothing to a user profile and does not touch the live
launcher, disk stores, or V1 migration.

The normal room creates no award. At the beacon the authority uses the actual
ordered Sluice drop slots and existing item roller to compute exactly two
legitimate items. The caller proposes only one offered ID. One is secured
and both offer IDs are consumed. It cannot be bypassed to the boss and the
caller cannot supply item properties, a drop seed or a new ID.

Only a scoped independently replayed terminal input stream is admitted. On a
boss victory, the pure found and evacuate proposals are both validated
before the route is allowed to close. No observer sees a partially awarded
boss result in this one-thread experiment; exact settlement retry does not
grant a second item. An elite item is pending, and a real death later loses
it while the secured beacon item remains. Lift evacuation awards no new
boss item. Draw preserves profile and run revisions. Empty equipment means
this proof cannot claim worn items, insurance or equipable skills as tested
or enabled.

    python3 tests/staged_v2_economy_manifest.py
    godot --headless --path game --editor --import --quit
    godot --headless --path game --script "$PWD/tests/staged_v2_economy.gd"

Unlike the other Linux transaction rehearsal, execution here is entirely in
memory. The two pieces still need a native game writer that saves route and
economy in one transaction, scope verification after process restart,
an actual equipped test and live UI integration. The experimental authority
is not linked from the main game.
