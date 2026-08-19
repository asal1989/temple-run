# Characters

## What is in the game now

`adventurer/Ranger.gltf` — a rigged, skinned, textured character from the
Quaternius **RPG Character Pack**, released under **CC0** (public domain, free
for commercial use, no attribution required). `adventurer/Rogue.gltf` is a
second character from the same pack, kept for the Phase 11 character select.

Both are self-contained: meshes, skeleton, textures and animations are embedded
in the one file, so there are no missing-texture surprises.

It is wired up on the **Visual** node of `scenes/player/Player.tscn`:

| Field | Value |
|---|---|
| Model Scene | `assets/characters/adventurer/Ranger.gltf` |
| Model Rotation Degrees | `(0, 180, 0)` — the model faces +Z, the track runs toward -Z |
| Model Scale | `0.58` — the raw model is 2.98 m tall; this brings it to the 1.7 m collision capsule |
| Animation Map | RUN→`Run`, JUMP→`Run`, FALL→`Run`, SLIDE→`Roll`, DEAD→`Death` |

## Known gap: no jump or fall animation

The RPG Character Pack ships `Run`, `Walk`, `Roll`, `Death`, `Idle` and a set of
combat clips, but **no jump and no fall**. So:

- **Jump and fall** currently reuse `Run`. The arc sells the movement, but the
  legs are running rather than tucked.
- **Slide** uses `Roll`, a forward somersault. `CharacterVisual` stretches the
  clip to match `slide_duration` so the body stays low for the whole time the
  slide hitbox is low — without that the character stands back up while still
  under a swing log.

Until then, `hold_pose` on the Visual node pins jump and fall to a single frame
of the run cycle rather than letting it cycle. A held split-leg frame reads as a
leap; legs pumping in mid-air do not. Delete the entry for a state once it has a
real clip of its own.

Two ways to close the gap:

1. **Quaternius Universal Animation Library** (also CC0) has jump, fall and
   many more. The RPG pack includes a `Humanoid Rig Versions` folder precisely
   so those animations can be retargeted onto these characters. This is the
   free route, and needs a retargeting pass in Godot or Blender.
2. **Mixamo** — upload one of these models to the Mixamo auto-rigger, then
   download `Running Jump`, `Falling Idle` and `Running Slide` for it.

## Replacing with your own model

Nothing in code is tied to this character. To swap it:

1. Put the model in `assets/characters/<name>/`.
2. Select the **Visual** node in `scenes/player/Player.tscn`.
3. Set **Model Scene** to it.
4. Update **Animation Map** so each `PlayerState` name points at a real clip in
   the model's AnimationPlayer.
5. Adjust **Model Scale** / **Model Rotation Degrees** if it arrives at the
   wrong size or facing. The collision capsule is 1.7 m; match the model to it
   rather than resizing the capsule.

If a clip name is wrong the game still runs and prints a warning naming the
state and the clip it looked for.

Leaving **Model Scene** empty falls back to the procedural primitive rig in
`scenes/player/CharacterRig.tscn`, which is still maintained as a no-asset
fallback.
