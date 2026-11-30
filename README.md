# HebiBuild

A level design tool (Godot 4.7) for the pizzadoggy PSX model packs, or any folder of `.glb` / `.gltf` models:
place and paint models, sculpt terrain and water, add lights, sounds and Script Items, build in first person, and
export to Godot, Unity, Unreal, Blender, Roblox or plain GLB / FBX / OBJ. Models are loaded at runtime straight from
disk, so the 1,400+ models never need importing into a Godot project.

HebiBuild is a stand-alone app: one folder, one repo, no launcher and no other program needed. It updates itself.

Not included (licensing): the model packs. They are licensed to the author for personal use and are **not** in this
repo, and release packages never contain them. Get them from their creator and add the folder with
**File > Add Asset Folder...**, or point HebiBuild at any folder of your own `.glb` / `.gltf` models.

> **License: TODO.** No license has been chosen yet, so by default all rights are reserved. Add a `LICENSE` file once decided.

## Run from source

Needs Godot **4.7.2** (the Steam build works). Open `project.godot` in the editor and press F5, or:

```powershell
& "C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --path .
```

Settings, scenes and thumbnails live in `%APPDATA%\Godot\app_userdata\HebiBuild\`. Note that opening the project in
Godot creates a `.godot\` cache and `.uid` files in the folder (`.godot\` is git-ignored).

## Check before every push

```powershell
powershell -ExecutionPolicy Bypass -File tools\check.ps1
```

Run this before every push. It copies the project to a scratch folder (Godot never runs in your real folder), points
`APPDATA` at a temp folder (your real settings and scenes are never touched) and runs Godot headless: import, load every
script / scene / shader (any parse error or missing resource fails), the updater unit check, and the smoke test.
Exit code 0 = pass. Godot is found through `HEBIBUILD_GODOT` (full path to the exe) or the Steam install.
`-- --selftest` is **not** part of it: it hangs headless without the model packs, so don't run it unattended.

## Build and release

```powershell
powershell -ExecutionPolicy Bypass -File tools\make_release.ps1
```

Bump `VERSION` first (e.g. `1.1.0`). The script exports `HebiBuild.exe` (Windows, embedded pack; needs the Godot 4.7.2
export templates) from a scratch copy and writes `dist\HebiBuild-vX.Y.Z.zip` and `dist\HebiBuild-vX.Y.Z.zip.sha256`.
It publishes nothing. To publish: commit and push `VERSION` (GitHub Desktop), then on github.com open
**Releases > Draft a new release**, create tag `vX.Y.Z`, attach **both** files and publish.

Other packages (personal use, they contain the licensed packs): `tools\make_portable.ps1` (portable folder for other PCs) and
`tools\make_android.ps1` (phone APK).

## How updates work

- The GitHub repo is the `REPO` constant at the top of `scripts/updater.gd` (`JZOUUU/HebiBuild`). The installed version is the `VERSION` file.
- On launch (installed Windows build only) HebiBuild asks `https://api.github.com/repos/JZOUUU/HebiBuild/releases/latest` in the
  background. Offline, no release yet, or any error: nothing happens, silently. Nothing is downloaded until you click.
- If the release tag (`vX.Y.Z`, semver compare against `VERSION`) is newer, **Help > Check for updates** turns into **Update to vX.Y.Z**.
- Clicking it downloads `HebiBuild-vX.Y.Z.zip` and its `.sha256` over HTTPS and compares the zip's SHA-256. On a mismatch it refuses and deletes the download.
- It refuses while there is unsaved work (scenes are autosaved first; an unsaved layout file has to be saved by you).
- A small PowerShell helper (written by the app, not downloaded) runs after HebiBuild exits: it keeps the old exe in `_backup\vOLD`, swaps in the new `HebiBuild.exe`, and restores the backup if anything fails. It asks before starting the new version.
- Only `HebiBuild.exe` is replaced. Your scenes, settings and model folders are never touched. Updating does not work from the Godot editor, and the phone version is not updated this way.

## Layout

| Path | What it is |
|---|---|
| `project.godot`, `main.tscn` | The Godot project (main scene) |
| `scripts/` | All the code (`main.gd` is the editor, `updater.gd` the self-update) |
| `shaders/`, `engine_templates/` | Terrain / water / grid shaders; Unity and Unreal export templates |
| `tools/` | `check.ps1`, `make_release.ps1`, `smoke_test.gd`, `updater_test.gd`, `load_all.gd`, packaging scripts |
| `VERSION`, `export_presets.cfg` | Version and the Windows export preset |
| `KNOWN_ISSUES.md` | Known bugs, a performance review and candidate optimisations |

### Phone / portable builds

#### Portable copy for your other PCs (assets included)

```
powershell -ExecutionPolicy Bypass -File tools\make_portable.ps1
```

This builds `Documents\HebiBuild (Portable)` (about 1.8 GB). It contains the Godot runtime, the app, your asset packs
(GLB models and textures only), and your scenes and settings. Copy the folder to a USB stick or cloud drive and
double-click `HebiBuild.bat` on any PC: nothing to install or download.

- Scenes saved on one PC open on another. If a saved model path doesn't exist, the app finds the same file in the
  bundled `assets` folder.
- Re-running the script only copies what changed. `-Destination "E:\HebiBuild"` builds straight onto a drive,
  `-Slim` keeps only the texture packs as paint textures (about 1.2 GB), and `-UpdateScenes` merges this PC's
  scenes into an existing copy.
- Personal use only: the asset packs are licensed to you, so don't share the folder.



#### Android phone version (HebiBuild.apk)

## Features

- **Main menu & scenes**: the app opens on a list of your ongoing scenes, each a card with a thumbnail, name,
  last edit time, object count and timelapse frame count. Cards have Open, Replay, Video and a ··· menu
  (Rename, Duplicate, Export Immersive Timelapse, Delete). There are also New Scene, Continue and
  Open Layout File. Scene > Main Menu (Ctrl+M) returns to the list at any time.
  Each scene lives in `%APPDATA%\Godot\app_userdata\HebiBuild\scenes\<id>\`.
- **Autosave**: every 30 seconds, only when something changed. The file is written on a background thread and replaces
  the previous save (via a temp file, so a crash mid-save never corrupts it). The undo history is never touched, so
  Ctrl+Z still works after any number of autosaves. It also saves when switching scenes and on quit.
  You can turn it off under Scene > Autosave.
- **Timelapse (automatic)**: while you build, a hidden camera frames the whole level from a slowly orbiting 3/4 view
  and saves a frame every 10 s, but only when something changed. Editor helpers (gizmo, selection boxes, light bulbs)
  are never captured. **Video** turns the frames into a playable Motion-JPEG `.avi`, with no extra software needed.
- **Immersive timelapse**: the build history is recorded too: models appearing, moving and being removed (including
  undo and redo), terrain reshaping and repainting, water, and foliage.
  - **Replay** rebuilds the level step by step in 3D while you fly around it.
  - Controls: Space play/pause, Left/Right step, Up/Down speed, R restart, H hide help, hold right mouse to look,
	WASD/Q/E to fly, Shift for speed, Esc to exit.
  - **Export Immersive Timelapse to Godot Project** writes a drop-in `build_timelapse/` folder (timelapse.tscn,
	a standalone player script, timeline, and copies of the models, textures and shaders). Put it inside any Godot 4
	project and run `timelapse.tscn` as a bonus "how this level was built" feature.
- **Any window size**: the UI scales with the window, 1x at 1600 x 900, up to 2.2x on 4K, and never below 0.8x so
  text stays readable.
  - The toolbar wraps onto extra rows, and the side panel takes about 24 % of the width.
  - Below about 1000 px wide the side panel hides automatically. The **Panel** button brings it back, and the
	**Catalog** button collapses the bottom browser.
  - The 3D view always keeps at least ~38 % of the window height. The catalog remembers your preferred height and
	grows back on bigger windows.
  - The main menu, inventory and hotbar all adapt too.
- **Look and feel**: a simple, round, bubbly theme in green, purple, grey and black, drawn entirely by the app with no
  image assets. Tweens make everything soft and responsive:
  - Buttons swell on hover and squish when pressed, and menu cards bubble in one after another.
  - Panels and the inventory fade in, status messages flash, the hotbar slot bounces, models pop as they land,
	and the camera glides when focusing.
- **Catalog** (bottom): category tree built from the pack folders, search, auto-generated 256 px thumbnails (cached in `user://thumbs`).
  Drag its top edge to resize it; the thumbnails grow and shrink with it. You can also use the Size slider or Ctrl+Wheel.
- **Placing**: click a model, then click in the level. **Stamp** (toolbar) keeps placing copies until Esc or right-click.
  It snaps to the grid (0.125 to 4 m) and to rotation steps (5° to 90°). Hold **Alt** to switch snapping off temporarily, or press **G** to toggle it.
  You can stack models on other models. **Sit on Surface** rests the model's bottom on the surface; turn it off for modular kits
  (the model's origin is placed instead).
- **Editing**: click to select, drag to move, R rotate, PgUp/PgDn raise, [ ] scale, Ctrl+D duplicate, Del delete,
  full undo/redo (Ctrl+Z / Ctrl+Y). The inspector edits exact position, rotation and per-axis scale (with a uniform lock).
- **Gizmos**: 1 = Move, 2 = Rotate, 3 = Scale (also on the toolbar). Drag the X (red), Y (green) or Z (blue) handle.
  The white centre box moves the object on the ground or scales it uniformly. Grid and rotation snap apply, Alt inverts snap, Esc cancels.
- **Lights**: Add > Omni / Spot / Directional Light. They are normal objects, so you can move and aim them with the gizmo,
  undo changes, duplicate them, and save or export them. The inspector sets colour, energy, range, spot angle and shadows.
  View > Night Preview turns off the sun and sky so you can judge your lighting.
- **Terrain** (T, or Add > Terrain Tools): Planet Zoo-style sculpting on a heightmap (32 to 256 m, 0.25 to 1 m detail).
  - Brushes: Raise, Lower, Smooth, Flatten, Level, Roughen and Paint, each with size, strength and falloff.
  - Shift inverts raise/lower, Ctrl smooths, Alt+Click samples a height, and [ ] or Ctrl+Wheel changes brush size.
  - Paint uses 4 texture layers picked from the library, with adjustable tiling. Every stroke can be undone.
  - Objects sit on the terrain, and it is saved in layouts.
  - **Water** (in the terrain panel, or Add > Water Tool, which also works with no terrain): click inside a pool,
	a walled area or a hollow.
	- Placed models act as barriers: walls and pool sides hold water, and model floors support it.
	- **Fill to the brim** (default) finds the highest level that stays contained. Water that would spill out is refused.
	- The water has shallow and deep colours, shore foam and animated ripples.
	- Click water to select it and change its level; Shift+Click or Delete removes it.
	- Water re-floods after you sculpt or edit models. If a wall is removed and the water spills, it is hidden
	  until the area is closed again.
	- Per body: **Opacity**, **Hue shift** and **Dirt**. Dirt adds a murky tint, floating surface clumps and drifting
	  underwater clumps (particles).
	- **Flow**: drag the arrow on the water, or type a direction and speed. Ripples, foam and dirt move with the current.
	- **Physics** (optional): a water volume that floats objects and carries them along the flow
	  (an Area3D with buoyancy, drag and current, no script needed). Drop Test Ball previews it,
	  and exported .tscn scenes keep it.
- **First person** (V, Minecraft creative style):
  - Movement: fly with WASD, Space and Shift; Ctrl sprints. Pressing Space twice within 1 second (or F) switches
	between flying and walking with gravity and collision; N turns on no-clip.
  - The player is sized for these PSX packs (0.32 m wide, 1.6 m tall), so it fits doorways down to 0.45 x 1.65 m.
	- It ducks automatically under low lintels, and Shift crouches manually while walking.
	- It steps over thresholds up to 0.35 m.
	- It slides sideways into a doorway if you walk slightly off-centre.
	- Door panels (models named "door…", not doorways or frames) open for the player, like automatic doors.
  - Building: right-click places the hotbar item at the crosshair, left-click selects, middle-click picks the
	model you look at, X removes it, and 1-9 or the mouse wheel choose a hotbar slot.
  - **Inventory (E)**: a centred Minecraft-style browser of every model (categories, search, size slider) with
	the 9 hotbar slots underneath. The settings panel on the right stays usable, and E or Esc closes the inventory.
	Esc works even while typing in the search box. E types into the search while you are in it; Enter or a click
	anywhere else ends typing.
	- Click a model to put it in the selected slot, or hover a model and press 1-9 to send it to that slot.
	- Drag a model onto a slot, or drag a slot onto another slot to swap them.
	- Clear a slot with right-click, its × button, or Delete while hovering it. Clear All empties the hotbar.
  - **Q** empties the hotbar slot you are holding while playing (like dropping the item).
  - Every tool (paint, terrain, water, rotate, raise, scale) works from the crosshair.
  - **Foliage painting**: build a palette by clicking catalog models while the Foliage tool is active, then paint.
	It has density, spacing, a random scale range and align-to-slope, and Shift erases. Plants are drawn with MultiMesh,
	stay on the ground when you sculpt, and are never placed in water.
  - Export:
	- GLB: the painted terrain is baked into one texture, water gets a transparent material, and each plant becomes a node.
	- .tscn: keeps the terrain shader, a HeightMapShape3D collision, the animated water shader, and foliage as MultiMeshInstance3D.
- **Godot scene export** (Ctrl+Shift+E): `.tscn` or `.scn`. Each object exports as None, Static, Rigid, Area or Soft body,
  with Trimesh, Convex or Box collision (set in the inspector). Sun and environment are optional.
  Metallic and roughness are set per material slot. Textures are embedded with lossless compression.
- **Textures**: per-surface texture replacement from the texture library (every image in the asset folder) or any image file.
  It also has tiling and tint. **P** = paint mode: click surfaces in the level (Shift+Click = whole object, Alt+Click = sample).
  You can drag and drop an image file onto a surface. "Apply to all copies" changes every instance of a model.
- **Files**:
  - Export the level, or just the selection, as `.glb` or `.gltf` (replaced textures are embedded).
  - Import any GLB/GLTF as a new catalog model (Ctrl+I or drag and drop).
  - **Import Scene** loads a GLB/GLTF with each top-level node as its own editable object, so exported levels can be re-opened.
  - Save and open layouts (`.json`) to keep working on a level with links to the source models.

- **Scenes button**: the first button in the top bar (home icon) saves the current scene and goes back to the scene list
  (same as Scene > Main Menu / Ctrl+M). **Continue** there returns to where you were.
- **Script Items** (Decorate > Script Items, also the Add menu): ready-made logic markers you place like any model:
  Player Spawner (position + facing), Trigger Zone (scale it), Timer (`interval: N` in its notes) and Custom Script
  (describe or paste logic in its notes). They are editor-only markers; the details live in the object's tags and
  notes. Godot `.tscn` export turns them into nodes (group `script_items`, meta `script_item`, `tags`, `notes`; trigger
  zones also get a `triggered(body, tags)` area script), Unity / Unreal data gets an entry with transform and box, and
  mesh exports (FBX / OBJ / STL) skip them.
- **Whole-metre levels**: build levels (Shift+PgUp / PgDn) are a whole number of metres apart (the Storey setting steps in 1 m).

Press **F1** in the app for the full control list.

## Self test

`godot --path . -- --selftest` places models, retextures, undoes and redoes, saves and loads a layout, exports GLB and GLTF,
re-imports, and writes a screenshot to `%APPDATA%\Godot\app_userdata\HebiBuild\selftest\`. It needs the model packs: headless
without them it hangs (see `KNOWN_ISSUES.md`). Run it only by hand, with a throw-away `APPDATA` (and `-- --data <temp folder>`).

## Credits

Logo built from Kenney's Board Game Icons (CC0, www.kenney.nl).