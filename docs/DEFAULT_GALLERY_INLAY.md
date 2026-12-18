# The ordinary Gallery's floor inlay

The ordinary Gallery and Gantry shared every environment texture and
placement after the camera offset was accounted for. The Gallery now
uses an original three-piece slate floor inlay instead of the repeated
furnace. It occupies the original 70×56 source sprite and retains
the existing world point, 35×45 pivot, doubled nearest pixel size,
clipping and draw order. This is intentionally a low, static and muted
floor design. It does not represent cover or an interactive object.
Only the normal Host's verified `gallery`/`fixture` ticket enables it;
Gantry, Floodgate, boss/training and other default scene constructors
keep their previous presentation.

`tools/art/draw-gallery-inlay.py` reproduces the source asset.
`tests/default_quarry_gallery_inlay.gd` runs the real ordinary Host
route in the Gallery, Gantry and Floodgate with matched trusted
test seeds, two viewport sizes and both effects choices.
`tests/default_quarry_gallery_overlap.gd` walks a real player via
the viewport to the inlay's world location and captures both a
legitimate warning and its active outline crossing the rectangle.
`tools/compare-gallery-inlay.py` verifies exact output outside the
prop, unchanged authoritative input and journals, unchanged warning
commands, and unchanged two control rooms.

A/B checked 1,608 matched accepted frames, 12 changed rectangles,
24 unchanged control scenes, and eight actual warning/active
overlap captures. Both target asset packs mounted under Linux
produced 56 identical source-matching captures. A preview is a
command reconstruction, not a native Windows screenshot or a
complete biome overhaul.

The separate overlap regression supplies the original binary-alpha
inlay path as a common reference to both sides, including the old side
which cannot load this asset from its project. It follows each actual
warning contour at ≤1 screen-pixel spacing and accepts only when the
painted opaque area is touched, not merely the transparent bounding
rectangle. Under each effects setting that happens on warning t87 and
active t105 at both viewport sizes. All cue commands and every pixel
outside the prop remain identical. An additional 24 mounted-pack
captures agree with the source for this stronger proof.
