# The quarry field kit

The single player expedition's desk, route, beacon, duel and pause share one slate-and-amber visual kit. The four indexed miniature landscapes and combat marks are original. No screenshots, fonts, icons, menus or interface textures from other games were imported.

## Design references
* [Diablo IV: developers' interface feedback](https://news.blizzard.com/en-us/article/23938289/diablo-iv-open-beta-retrospective-transforming-feedback-into-change): keep the action bar grouped. Our live duel groups health and the three available commands at the bottom, away from the simulated danger area.
* [Path of Exile 2: interface changes](https://pathofexile2.com/community/post/683/comment/1494): common action descriptions and separate device controls. The pause sheet and the dock read identical descriptions, with physical inputs taken from the actual adapter.
* [Last Epoch: equipment comparison](https://forum.lastepoch.com/t/quality-of-life-dungeon-other-improvements-coming-to-last-epoch-april-17th/75217): compare both eligible rings/slots rather than silently choosing one. At our beacon, each compatible occupied slot explicitly names its signed change in the item's rolled attributes; gear wear uses the actual effective roll, not a fictional combat DPS. A missing item is identified as an empty slot. The action still previews and confirms a real irreversible choice, not a newly invented equipment command.

The keyboard/mouse and gamepad have the same attack, dash and class skill, not two different kits. Cooldown, edge-trigger release, a mine already on the ground, terminal outcome and riposte remain real combat concepts; there is no invented mana. Outcome and pause do not re-seed the encounter. Hub selection, route and scroll remain actionable by keyboard and controller and use shape/text as well as color.

## Evidence
The tests pixel_hud (three viewport sizes), pixel_folio (actual item axes, slots and torn rolls) and pixel_scroll (800×600: all 19 focus targets in an overflowing list, equip the last one) are called by the Linux and Windows CI entry points. They do not measure graphics FPS or physical-controller usability.

After fresh editor import and with the pixel-quarry arena integrated, generate a repeatable evidence workflow in a temporary private directory:
```sh
out="$(mktemp -d)"; ledger="$(mktemp -d)"
godot --headless --path game --editor --import --quit
godot --headless --path game --script "$PWD/tests/quarry_ui_capture.gd" -- "$out" "$ledger"
python3 tools/render-quarry-ui.py "$out"/*.json
```
The file names identify the recorded *game* viewport; a separate 20px provenance caption sits beneath it. The capture opens the real host, goes from a new camp to a genuine fight, pauses, resumes, earns the beacon and captures its choices. It collects Godot scene control bounds, visibility, colors, focus, values and original marks plus the authority-driven Arena drawing stream. Pillow rasterizes this reconstruction using its own font and line drawing: it is not a GPU/native screenshot. The temporary ledger is new on every run; beacon offers may differ because the normal launch intentionally uses system entropy.

## Certified item geometry
An owned item's potential signature and class are always described as potential in
the desk; an active arena indicator appears only if the reducer emits
`active_signature` for the certified launch. The signed differences report
geometry gained/lost as well as roll differences. No effect is inferred from
item rarity or inventory presence. Counterpulse extends range in a narrower
forward wedge only during the parry follow-up. For readiness, the displayed
state considers the next available tick and the exclusive expiry. Trap Fan
leaves the middle line safe and arms more slowly; the displayed countdown
comes from the same authoritative mine geometry used by Arena.

`pixel_signature_ui.gd` covers the role mismatch, actual rolls and rules,
an actual successful parry through Godot input, the exclusive counter
boundary, and the reducer's armed tick. `pixel_signature_live_hud.gd` selects
a real minted and owned item through the desk, launches, opens the exact
authority-issued ticket, and verifies the instrument panel and first mine.
Both run on source and mounted PCK in their CI gates; these are not physical
device, framerate or native rendering checks.

## Reduced flashes and particles
In the camp or while paused, **Вспышки и частицы** switches between the normal
art and a quieter mode. It is reachable with keyboard, mouse and controller.
The option is stored in a separate app settings file, `user://visual_preferences.cfg`,
outside every gameplay save directory. A missing, unreadable or damaged option
falls back to normal. If a change cannot be saved, it still takes effect until
the app closes, and the control shows that it applies only to this session.
Hosts with a supplied test ledger never access this preference file.

Quiet mode removes only the decorative dash trace and the multiframe damage
sparks. A confirmed enemy hit shows two small brackets; confirmed player
damage shows an X. Both have a steady muted, contrast-backed outline until
the same normal expiration tick. No color distinction is required to tell
those markers apart. The actor poses, all enemy warning rims, hatching,
timing, arrow directions, mine and pulse cues, input and game data are not
changed. This is a reduced-effects option, not a medical safety guarantee.

`tests/visual_effects.gd` runs the real controller focus routes and checks the
unchanged authoritative snapshot/ticket/on-disk prefix after a toggle. It
also drives the reducer through both confirmed damage directions, real
misses, dash, and warning and active disk/strip attacks. Raw Arena art
command capture compared against the pre-option base matched identically in
all 468 sample frames at the standard setting (fixed boss and elite routes).


### Preference storage and recovery
The preference reader is bounded (64 KiB), accepts complete UTF-8 assignments,
and uses the most recent `reduced_effects=true|false` line. The writer only
appends a complete assignment; unrelated keys, comments and formatting are not
rewritten. A private settings lock serializes writers without truncating or
replacing the file. A torn/malformed file, a stale lock, or a full/read-only path
does not block startup or cause automatic repair; the journal is never in
scope. This is a lightweight user preference, not part of gameplay receipts
and not a power-loss durability guarantee.

`tests/visual_preferences.gd` runs in independently isolated app data. Separately
started write and read processes play and persist a real battle and compare
all gameplay files while changing the setting; a third process checks a
malformed preference, denied write, and exact preservation of unrelated keys.
