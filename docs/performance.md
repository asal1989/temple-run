# Performance

## Running the benchmark

```bash
godot --path . -s tools/benchmark.gd
```

It plays a fixed scripted route with a seeded track, pins the window to
720x1280, and reports percentiles. Use it before and after any change that
touches rendering — an average hides the thing players actually feel, which is
the drop at the worst moment.

## Phase 14 results

Measured on the development machine (AMD integrated graphics, 720x1280,
Forward Mobile renderer). Same route, same seed, same window each run.

| | mean | median | 1% low | draw calls | VRAM |
|---|---|---|---|---|---|
| Before | 37.2 | 31.0 | 22.0 | 118 | 139 MB |
| After | 58.2 | 60.0 | 33.0 | 118 | 74 MB |
| After, low tier | 59.4 | 60.0 | **56.0** | 114 | 75 MB |

### What actually mattered

**Texture VRAM compression.** Every texture was importing lossless, so the GPU
held full RGBA8. Switching to VRAM compressed with mipmaps roughly halved video
memory and cut sampling bandwidth, which is what a fill-rate bound scene is
short of. Mipmaps matter as much as the compression: without them minified
foliage samples the full texture per fragment and aliases badly in motion.

**3D render scale at 0.75.** The 3D viewport renders at 75% and upscales; the
HUD stays sharp because it is a separate CanvasLayer. This is the standard
mobile lever and the cheapest large win available.

**Foliage density.** The single biggest influence on the 1% low. At full
density the frame time spikes whenever dense foliage fills the screen and the
low sits at 33; at 40% it sits at 56. The hitching is fill rate, not loading.

### What did not matter

**Pool prewarming.** Building one of every track piece at startup, on the
theory that mid-run instantiation caused the hitching, moved the 1% low by
about a frame — inside the noise. It is kept because it is harmless and makes
the first appearance of each piece deterministic, but it was not the cause.
Worth recording so nobody re-derives it.

**Draw calls and triangle count** were never the problem. 118 draw calls and
45k triangles are trivial numbers; the scene was fill-rate bound throughout.
Measuring that early would have saved several wasted passes.

## Device tiers

`jungle_runner/graphics/foliage_density` scales every FoliageScatter layer.
One dial, no scenes to regenerate; the Phase 10 settings screen should write it.

| Tier | Density | Intent |
|---|---|---|
| High | 1.0 | Desktop and recent flagships |
| Medium | 0.7 | |
| Low | 0.4 | Mid-range Android, the brief's target |

## Still outstanding

- **No measurement on real hardware.** Everything above is a desktop proxy. A
  mid-range phone is fill-rate poor in a different way and the numbers will not
  transfer directly. This needs redoing on a device before the tiers are
  trusted.
- The waterfall is a transparent box. Transparency is expensive and it does not
  look like water either; it wants a scrolling UV shader.
- No LOD on the foliage models themselves — only distance culling per layer.
  Godot can generate LODs on import if the meshes turn out to warrant it.
- Shadows are on for the track and character only. Foliage never casts.
