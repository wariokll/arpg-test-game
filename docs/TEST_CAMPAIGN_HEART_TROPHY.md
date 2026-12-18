# Show the confirmed Heart reward, not the earlier Beacon find

The campaign remembers both the item secured at the Beacon and the reward
from the Heart. They can be different items. After a confirmed boss victory
the existing receipt space names the Heart trophy only when the two actual
receipts and owned item agree on its instance and run. The item must not be
pending. The call only renders a label; it does not calculate awards, make a
new receipt, or change the journal. Ordinary profiles, the Beacon, death,
withdrawal, and the camp view keep their previous displays.

The normal published campaign source harness in CAMPAIGN_LAUNCHER.md makes
a genuine finished Heart save in a disposable copy. In another fresh copy:

    XDG_DATA_HOME="$copy" godot --headless --path game --script "$PWD/tests/campaign_trophy_cue.gd" -- after

The resulting ui.json outside the profile lists actual Control properties
for 800×600/1280×720 and Normal/Reduced. The real campaign victory fixture
with a Wayfarer Token and an earlier Echo Seal changes only the two texts
in the receipt and its heading color. The illustration, position and focus
of the return button, and both save trees remain the same. Pressing the
actual camp action restores the Beacon cue and ordinary focus.
The negative checks operate only on detached view copies, never on a save.

For an exact old-vs-new comparison, use the same test script with the
unpatched 949c89e game and the before argument. To compile its unexecuted
candidate-only branch against the older Folio signature, drop the last
trophy argument from the test script's direct Folio.banner call in a
temporary copy. Do not copy or migrate any primary save for this test.
These are measured headless controls, not a native screenshot or a test of
a physical controller.
