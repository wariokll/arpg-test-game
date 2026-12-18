# Private earned Ward: input help and Ward status

The opted-in Ward view adds one text label beside the unchanged standard
movement and aim help. Both occupy the existing 18-pixel dock row; the
ordinary view never mounts the Ward row. Neither label takes focus or
receives pointer events. The active input mode still chooses the old
left/right-stick or WASD/mouse help.

The right label shows the committed charge, arming/readiness and whether it
is too late for the current strike. “Удар остановлен” comes only from the
actual confirmed Ward block event, persists for 30 accepted ticks, and is
never re-inferred from the presence of a ward. Recipes, timings, inputs,
ordinary save handling and the private Ward authority/manifest are unchanged.

On the exact `32083b0` baseline, make one proven private pre-fight checkpoint
through the existing earned Ward admission harness:

```bash
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/study_ward_footer_capture.gd" -- "$seed" prepare 800
```

Using the same capture harness, compare this baseline with the patched
checkout. Clone that checkpoint for each combination of viewport (800×600 or
1024×720) and physical action (early RB, late G, or late RB). Each copy's
**basename** must remain `ward_study_scope_a`. Put the baseline under
`$evidence/finalA/{early,late,latepad}{800,1024}/ward_study_scope_a` and the
candidate under `$evidence/finalB/...`. After each isolated run:

```bash
godot --headless --path game --script "$PWD/tests/study_ward_footer_capture.gd" -- "$copy" "$mode" "$width"
python tests/study_ward_footer_compare.py "$evidence"
```

The 72 paired captured frames have exact snapshots, inputs, events, tickets,
tapes, arena and footer rectangles, full ordered art command hashes in normal
and Reduced, and threat geometry. Pointer projection/inverse round-trips on
both sizes. The tightest actual 800-pixel gamepad row retains 51 pixels of
horizontal spare room; at 1024 it retains 275 pixels. Early t52 shows only a
real block, and starts mouse help after actual mouse input on t54. Late t35
preserves the control help and plainly says the current attack cannot be
stopped; late t52 still damages the player. These are native headless command
and layout checks, not OS/app screenshot or physical-device evidence.
