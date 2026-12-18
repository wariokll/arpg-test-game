# Private False Trail: two readable ground footprints under an approaching boss

In the existing accepted Trail, a boss stride at t22 obscures most of the
farther footprint; a single partial shape can resemble a dropped effect.
For the accepted, armed approach marker only, inspect six alpha samples
from the actual unflipped enemy sprite. If at least five are covered,
render two smaller separate soles sharing the original ground-projected
marker anchor and still behind both actors. There is no cue from a
provisional frame, no range/physics change, and no new blinking. When
actual hazard draw commands exist this alternative is not used.

To check the actual commands, run the same source capture harness with
GDScript in an unmodified 52ca773 checkout and the patch, each with a fresh
private output directory. It takes the ordinary earned Lens route and
uses accepted viewport input throughout.

    godot --headless --path game --script "$PWD/tests/earned_trail_soles_capture.gd" -- "$dir"

Compare every result other than render_sha/shapes/count byte-for-byte.
Both Normal and Reduced have 17 samples, including t7, t22, t25, t34,
and the late hazard at t52. Exactly the ten sampled occluded frames
(t20–27 and t30–31) change Trail material commands. Both genuine late
rim draws and t34 actual marker consumption remain command-exact.
A real rejected t34 append leaves t33 visual commands identical
before a cold read and successful replacement. Alpha-mask estimates
are deterministic command reconstructions, not native screenshots,
physical-input testing, an accessibility certification, or proof of
player perception. No PCK was exported for this patch.
