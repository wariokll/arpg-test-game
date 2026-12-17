# Pixel art, animation and interface

## Readability before decoration

The quarry uses a rough, hand-pixelled slate and amber palette. Warm pools of light frame the fight; cold edges and muted floor seams keep the player, enemies, and attack shapes distinct. Use crisp silhouettes and local impact particles, not screen-wide flashes. Timing, range, and hit confirmation are owned by the combat simulation: presentation cannot enlarge a hitbox, shorten a tell, or turn a miss into a hit.

Characters need recognisable idle and locomotion, then a clearly different anticipation, active frame and recovery. Confirmed damage triggers a brief local hit reaction; dodges and deaths have their own treatment. Neither browser mockups nor generated sprite sheets alone count as proof that an animation works in the live scene.

## Interface references (interaction patterns only)

- [Diablo IV: centred action bar](https://news.blizzard.com/en-us/article/23938289/diablo-iv-open-beta-retrospective-transforming-feedback-into-change) and [accessible feedback](https://news.blizzard.com/en-us/article/23954932/combatting-demons-with-accessibility-in-diablo-iv): keep the centre of the arena clear. The compact bottom action strip displays actual health, current bindings, and availability. Keep debug strings out of default play.
- [Path of Exile 2: input switching and consistent skill tooltips](https://pathofexile2.com/community/post/683/comment/1494): the same skill facts are shown in combat and menus; keyboard and controller prompts reflect current bindings, with visible menu focus.
- [Last Epoch: equipped-item comparison](https://forum.lastepoch.com/t/quality-of-life-dungeon-other-improvements-coming-to-last-epoch-april-17th/75217): show current and candidate items side by side or stacked on narrow layouts, identify concrete differences and their signs, and explain what can be lost when extracting or dying. Do not rely on colour alone.

All icons, materials, terminology and panel geometry belong to this game. Camp, expedition, reward, loadout and pause share one hierarchy and visual language. Introduce no resource or slot the game cannot actually use.

## Gates

- Exercise genuine game states at 800×600, 960×640, and a wide viewport; layout must not conceal live telegraphs or leave required controls unreachable.
- Check mouse, keyboard and gamepad navigation, current binding hints, boss phases, confirmed hit/miss, reward/equipment comparison, and pause/resume at unchanged battle tick.
- Compare authoritative replay before/after presentation. Keep the existing source and exported PCK gates passing; native platform verification and player readability tests are separate from geometric headless previews.
