# Explorer character — Mixamo setup

The game runs today on a procedural primitive rig (`scenes/player/CharacterRig.tscn`).
Dropping a real model in here replaces it automatically — no code changes, and the
primitive rig deletes itself from the tree at runtime.

Mixamo is free with an Adobe account. Everything below is done in a browser at
<https://www.mixamo.com>.

---

## Step 1 — download the character (mesh + skeleton, no animation)

1. **Characters** tab, pick an explorer-type figure.
   Good matches for the reference art: **Adventurer**, **Vanguard By T. Choonyung**,
   or **Ely By K.Atienza**. Any humanoid works — the rig is standard across Mixamo.
2. Click **Download** with no animation selected (T-pose).
3. Settings:
   - Format: **FBX Binary (.fbx)**
   - Pose: **T-pose**
4. Save it as: `assets/characters/explorer/explorer.fbx`

## Step 2 — download the animations (no mesh)

For each animation below: search it, select it, click **Download**, and set

- Format: **FBX Binary (.fbx)**
- Skin: **Without Skin**  ← important, this keeps the files small
- Frames per Second: **30**
- Keyframe Reduction: **none**

Save them into `assets/characters/explorer/animations/`.

| Search Mixamo for | Used for state | Notes |
|---|---|---|
| `Running`             | `RUN`   | Enable **In Place** so the character does not drift. |
| `Running Jump`        | `JUMP`  | In Place. |
| `Falling Idle`        | `FALL`  | |
| `Running Slide`       | `SLIDE` | In Place. If unavailable, `Sliding` works. |
| `Stumble Backwards`   | `DEAD`  | Or `Dying` / `Falling Back Death`. |

Optional, for later phases: `Left Turn`, `Right Turn`, `Idle`.

**In Place matters.** Without it Mixamo bakes forward motion into the clip, which
fights the movement `PlayerController` already applies and makes the character
slide away from its own collider.

## Step 3 — import settings in Godot

1. Open the project in Godot. It will import the `.fbx` files automatically
   (Godot 4.3+ reads FBX natively — no extra converter needed).
2. Select each file in `animations/` in the **FileSystem** dock, open the
   **Import** tab, set **Import As: Animation Library**, click **Reimport**.
3. Select `explorer.fbx`, **Import** tab, set **Import As: Scene**, **Reimport**.
4. Double-click `explorer.fbx` → **New Inherited Scene**. In that scene, select
   the `AnimationPlayer` and add each animation library from step 2
   (Animation panel → library dropdown → **Load Library**).
5. Save the inherited scene as `scenes/player/Explorer.tscn`.

## Step 4 — hook it up

1. Open `scenes/player/Player.tscn`, select the **Visual** node.
2. Set **Model Scene** to `scenes/player/Explorer.tscn`.
3. Check **Animation Map** — the keys are the `PlayerState` names and must not
   change; the *values* must match the clip names in your AnimationPlayer
   exactly. Mixamo usually names them `mixamo.com`, so after loading several
   libraries expect names like `Running/mixamo.com`. Set whatever you actually
   see in the Animation panel.
4. Press Play. If a clip name is wrong the game still runs and prints a warning
   naming the state and the clip it looked for.

## Scale and facing

`Visual` exposes `model_scale`, `model_rotation_degrees` and `model_offset`.
Defaults assume a Mixamo model imported at metres and facing +Z, so it is rotated
180° to face down the track (-Z).

If the character arrives 100× too large, Mixamo exported in centimetres — set
`model_scale` to `0.01` rather than rescaling the collider. The collision capsule
is 1.7 m and the character should match it.

## Licensing

Mixamo assets are royalty-free for use in games, including commercial ones, under
Adobe's terms. Keep the downloaded files in this folder so their origin stays
obvious. Do not commit any Adobe account details.
