# Jungle Runner — Art & Content Reference

Transcribed from the concept sheet supplied by the project owner. This is the
authoritative content list: later phases build against these names so scripts,
scenes, and data files do not drift from the artwork.

All content is original to this project. Nothing here is copied from any
existing commercial runner.

## Levels

Seven levels are planned. Level 1 is specified in detail; the rest are named
here so the track catalogue can grow into them without renaming anything.

| # | Id | Name | Status |
|---|---|---|---|
| 1 | `lost_jungle`    | Lost Jungle    | **In build.** Full piece list below. |
| 2 | `desert_ruins`   | Desert Ruins   | Planned |
| 3 | `ice_cave`       | Ice Cave       | Planned |
| 4 | `volcano_temple` | Volcano Temple | Planned |
| 5 | `sky_temple`     | Sky Temple     | Planned |
| 6 | -                | (unnamed)      | Planned |
| 7 | -                | (unnamed)      | Planned |

### Level 1 - Lost Jungle

> Deep in the forgotten jungle, ancient temples stand in ruins. Run, dodge and
> escape with the guardian behind you.

Track pieces, from the level sheet:

| Id | Name | Notes |
|---|---|---|
| `ancient_path`    | Ancient Path    | Mossy stone slabs, jungle either side. The default piece. |
| `broken_bridge`   | Broken Bridge   | Rope bridge with a missing span - must be jumped. |
| `waterfall_pass`  | Waterfall Pass  | Cliff ledge beside falling water. |
| `temple_corridor` | Temple Corridor | Enclosed stone hall, torches, pillars. |
| `jungle_bridge`   | Jungle Bridge   | Intact rope bridge over the canopy. |
| `stone_stairs`    | Stone Stairs    | Stepped rise and fall. Net elevation change is zero so the track never drifts. |
| `cliff_path`      | Cliff Path      | Ledge with a sheer drop on one side and no railing. |

Plus `turn_left` and `turn_right` corner pads, which are theme-neutral.

Environment props: idol gateway, standing statues, carved columns, palms,
hanging vines, boulders, torches.

Atmosphere: golden shafts of light, heavy green canopy, waterfalls, warm torch
light against cool shadow, humid haze.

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
