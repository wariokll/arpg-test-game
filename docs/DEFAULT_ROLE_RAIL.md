# Selected hero remains visible until the first ordinary arena
The default folio had no hero marker after leaving the camp and kept
only the name on the first battle screen. Its small left rail now
shows the current run's actual hero as an existing 48px pixel
portrait and name on the initial route and first approach. It is
not one of the buttons, cannot take focus, and ends where the active
arena already shows the hero. An unknown hero or a visible Beacon
receipt is not replaced. No new art or animation frames are installed.

Test the actual default entry at 800×600 and 1280×720 using both
ordinary origins, deterministic test launch entropy and actual
synthetic menu inputs. The test visits the walk a/b/c poses and
acknowledges a basic attack through the ordinary Duel. Before and
after snapshots retain the same control geometry, focus, battle
event stream and full save bytes. The data-pack tests run on Linux.
```sh
godot --headless --path game --script "$PWD/tests/default_role_rail.gd" -- --proof-dir=NEW_EMPTY_DIRECTORY --hero-rail
```
Append `--wide` for 1280×720 and `--trapper` for the other origin.
