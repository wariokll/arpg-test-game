# Private Gallery: confirmed cover contact

Only the opt-in ingress trial renders a small limestone masonry mark, at the
projected existing pillar's centre and above its crown. The foot remains the
same world disk. This is feedback that the stone actually stopped a blow, not
a change to collision, a parry, a second hazard, or an invitation to charge
through the pillar. The mark is behind actors and the opaque warning rim.
It uses one static pose for ten accepted ticks, in either effects setting.
There is no timer, animation clock, speculative placement, or normal-route
change.

The actual Counter uses Guard on t52 in both routes. In Gallery the authority
reports `cover_stops_contact`, not a parry. In Floodgate it reports a parry
and no cover. The held t51 warning does not mark the pillar. A detached ghost
receiving the actual Gallery event but no accepted frame remains unmarked.
Routine t8 approach and t34 warning, all Floodgate captures and Gallery t62
are identical to the accepted materials tree `cd78324`. t52/t55/t61 differ
only by five tagged masonry geometry commands. The normal/reduced marks are
identical. The silhouette and HUD draw commands, event, world boundary,
snapshot and tape remain exact for all 56 pairs.

At contact the labelled draw-command reconstructions show 196 changed pixels
at 800×600 and 191 at 1024×720, with no changed pixel on either actor or on
the 895/1158 opaque danger-rim pixels. These PNGs are command reconstructions
from real headless captures, not native screenshots or timing measurements.

## Reproduce locally

Take the same harness `tests/study_ingress_cover_capture.gd` in an untouched
private checkout of `cd78324` and in this candidate. With Godot 4.8, import
both checkouts and, for each width 800 and 1024, run:

```bash
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_ingress_cover_capture.gd" -- "$capture_dir" "$width"
```

Name pristine and candidate capture directories `baseline800`,
`baseline1024`, `new800`, `new1024` under one private evidence directory.
The comparison uses Pillow and shipped pixel assets only:

```bash
python tests/study_ingress_cover_pixels.py "$evidence_dir" "$new_output_dir"
```

Mount a local Linux PCK and repeat the candidate capture for each size. The
pack commands and accepted state/tape must match candidate source exactly.
Existing ingress mechanics edges and ordinary Arena golden checks remain
separate. No changes were published.
