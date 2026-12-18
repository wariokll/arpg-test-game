# Pending trophy cue on the ordinary route screen

This locally tested presentation change reads only the confirmed route snapshot's `pending` finds at a choice. It doesn't dispatch new commands, change what drops, equip a find, or change a save format. A compact, non-focusable row shows which trophy is not secured and the existing risk of losing it on death. Only an offered Lift with the existing no-fight extraction semantics says it will store pending finds. Continuing toward the boss still shows the existing risk and doesn't bank a find.

For one exactly known relic, the canonical item rule can add a conditional explanation for a compatible future build. The Angle Lens example says a Trapper can use Trap Fan in a future expedition after extracting and equipping it. It doesn't claim that the current player already has this behaviour, and doesn't require one specific relic slot. A similar-looking base with no verified rule displays the ordinary loss cue without an effect claim.

The fixture is the known ordinary `economy_open_1` Gate/Beacon prefix from the engineering user-flow check, not an injected item result. The test mirrors it into isolated scratch for both branches and checks the original bytes. Tests include 800×600/960×640 layout, keyboard focus, controller confirmation/cancellation (synthetic viewport events), actual settlement from Lift vs entering Breach, empty state after the Beacon, and read-only negative projections for no safe Lift, multiple finds, protected items and missing rules. Does not claim physical input or a release.

```sh
probe=$(mktemp -d)
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/hub_pending_trophy_cue.gd" -- "$ordinary_gate_and_beacon" "$probe"
```

The optional future-rule label is fail-closed on the exact prepared item and its canonical raw rule list, before consulting localized display text. A known rule plus an unknown extra, a duplicate, a wrong single rule, or forged roll cannot draw the effect hint. Applying just the new test to the prior candidate produces three deliberate failures; revised source and Linux PCK both pass 39 checks.
