# Jungle Runner — Art & Content Reference

Transcribed from the concept sheet supplied by the project owner. This is the
authoritative content list: later phases build against these names so scripts,
scenes, and data files do not drift from the artwork.

All content is original to this project. Nothing here is copied from any
existing commercial runner.

## Worlds / environments (Phase 4 track themes)
| Id | Name | Notes |
|---|---|---|
| `jungle_temple`  | Jungle Temple  | Default world. Mossy stone, waterfalls, dense canopy. |
| `desert_ruins`   | Desert Ruins   | Sandstone, carved statues, warm haze. |
| `ice_cave`       | Ice Cave       | Blue crystal, dark cavern, cold rim light. |
| `volcano_temple` | Volcano Temple | Lava channels, ember particles, hot key light. |
| `sky_temple`     | Sky Temple     | Floating ruins, cloud deck, open sky. |

## Characters (Phase 11)
| Id | Name | Notes |
|---|---|---|
| `explorer`      | Explorer      | Default, unlocked from the start. |
| `desert_ranger` | Desert Ranger | Head wrap, goggles. |
| `arctic_runner` | Arctic Runner | Fur-lined jacket. |
| `jungle_hunter` | Jungle Hunter | Light gear, sleeveless. |

## Enemy / chaser (Phase 8)
Stone guardian golem — carved temple idol, moss-covered, glowing eyes.

## Animation set (drives PlayerState)
`run`, `jump`, `slide`, `turn_left`, `turn_right`, `fall`, `death`

## Collectibles (Phase 6)
`coin`, `gem`, `blue_crystal`, `emerald`, `treasure_chest`, `gold_relic`,
`ancient_artifact` — ascending value order.

## Power-ups (Phase 7)
`coin_magnet`, `shield`, `speed_boost`, `double_score`, `invincibility`,
`super_jump`, `flying_boost`, `treasure_multiplier`

## Obstacles (Phase 5)
| Id | Cleared by | Notes |
|---|---|---|
| `fallen_tree`     | jump | |
| `stone_block`     | jump or lane change | |
| `spike_trap`      | jump | |
| `rolling_boulder` | lane change | |
| `pillar`          | lane change | |
| `pit`             | jump | Built as a track segment with a gap, not a prop - see below. |
| `swing_log`       | slide | |
| `fire_trap`       | slide | |

`pit` and `broken_bridge` need a hole in the ground, so they are track segment
variants rather than obstacle props. Falling into one is already handled by the
runner's fall-out check.

## UI screens (Phase 10+)
Main menu, character select, upgrades, in-run HUD, game over, daily reward,
missions. HUD shows coins, gems, run coin count, multiplier, pause, and two
power-up duration bars. Game over shows score / distance / coins with
REVIVE (costs 1 gem), RESTART, HOME.

## Upgrade tracks (Phase 14 numbers, names fixed here)
`speed`, `coin_magnet`, `shield_duration`, `jump_power`, `score_multiplier`
