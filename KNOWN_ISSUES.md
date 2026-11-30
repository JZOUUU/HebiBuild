# HebiBuild: known issues and performance review

Read-only audit done on 2026-11-30 (session `hebibuild-standalone`) on the standalone copy, version 1.0.0.
**Nothing in this file has been changed in the code.** Line numbers are for `scripts/main.gd` unless another file is named,
and will drift as the code changes (search for the function name). No `TODO` / `FIXME` / `HACK` comments exist in `scripts/`.

## 1. Known bugs, ranked

| # | Severity | Issue | Where | Notes |
|---|---|---|---|---|
| 1 | Medium (dev only) | `--selftest` hangs headless without model packs: `Out of bounds get index '0'`, then the awaiting test never reaches `quit()` | `_self_test()` ~L6714: `var gobj := _objects()[0]` after `picks` is empty (no assets). The old location was `main.gd:6782` before the merged-project code was removed. | Never run `--selftest` unattended. Fix: bail out of the self test (and `quit(1)`) when `library.assets.is_empty()`. |
| 2 | Low | `ERROR: Parameter "t" is null` during `--selftest` | `_self_test()` end, ~L7121: `get_viewport().get_texture().get_image()` | The headless / dummy renderer has no viewport texture. Harmless: the code already checks `shot != null`. Only noise. Skip the screenshot when `DisplayServer.get_name() == "headless"`. |
| 3 | Medium | Unsaved *layout file* work (no scene id: Open Layout File) is not autosaved; only scenes are | `_autosave()` returns early if `current_scene_id == ""` | The new updater refuses to update while such work is unsaved; quitting via `_quit()` does not save it either. |
| 4 | Low | If `res://VERSION` is missing from the exported pack the app thinks it is 0.0.0 | `scripts/updater.gd` `current_version()` falls back to `0.0.0` if `res://VERSION` is missing from the pack | `export_presets.cfg` `include_filter` includes `VERSION`. If the file were ever missing, "0.0.0" would make every release look newer. The exe built by `make_release.ps1` was only checked by inspecting the exe, not by running its update check (see section 4). |
| 5 | Low | Fixed fallback asset path `C:/HebiBuild/assets` | `DEFAULT_ASSET_ROOT` (L7) used in 7 places | Only a default; it does not exist on most PCs ("No models found" message). Harmless but odd; could default to the portable `assets` folder or empty. |
| 6 | Low | Default level / storey height fixes: wall heights that are not whole metres no longer line up exactly with the next floor | `_whole_storey()` ~L2983 | Intentional trade-off (2026-11-30 decision), listed for completeness. |
| 7 | Low | Timelapse recorder / player skip script items and speakers | `timeline_recorder.gd` | Known gap, no workaround. |
| 8 | Info | The in-app updater has never run against a real GitHub release | `scripts/updater.gd` | Needs a first published release (see `KNOWN_ISSUES` section 4). |
| 9 | Info | `Escape`/`typing` handling relies on `gui_get_focus_owner()` type checks every frame | `camera_rig.gd:72-75` | Keys W/A/S/D/Q/E move the camera unless a LineEdit/TextEdit has focus; other text controls (SpinBox inner edit, Tree edit) are not detected. Possible stray camera movement while typing in such fields. Not reproduced, from reading only. |

Carried from the vault (`Open Tasks.md`, `Projects/HebiDuo.md`, `HebiTools.md`): the `"t" is null` warning (row 2, was `main.gd:7189` before removing the launcher code),
the whole-metre level decision (row 6), the timelapse gap (row 7). The parse error that once broke master (a literal `\n` in the
`DEFAULT_ASSET_ROOT` comment) is fixed; `tools\check.ps1` exists to catch that class of error before a push.

## 2. Performance review (reading only, nothing measured yet)

Frame-time code paths, all in `_process`, the biggest first:

1. **`_draw_overlay()` rebuilds the whole selection / hover line mesh every frame** (`main.gd` L5255+; called from `_process` ~L2406).
   It clears surfaces and re-adds every box each frame, and for trigger areas (`PlacedObject.show_labels`, on by default)
   it calls `_objects()` (L5282) every frame, which allocates a new `Array[PlacedObject]` and walks every child of `objects_root`
   (`_objects()`, L2443, also checks `is_queued_for_deletion()` per child). Cost grows with object count, even when nothing is selected.
2. **`_objects()` is called 76 times in `main.gd`**, many of them in loops over all objects (e.g. `_update_sounds` L1876,
   `_update_status` L5430 for just `.size()`, `_autosave` L3441 `meta.objects = _objects().size()`). Each call allocates and filters.
   `_update_status()` runs after every history change and message expiry, so it pays this per edit.
3. **`_prune_selection()` is called every frame when not dragging** (L2390) and does `selection.duplicate()` each time (L2535): an allocation per frame even for an empty selection.
4. **`gizmo.redraw()` every frame** (`_process` L2405, `transform_gizmo.gd` L87) clears and rebuilds an ImmediateMesh even when the gizmo has no target (it returns early only after `_im.clear_surfaces()`; cheap), and `gizmo.hit_test(mouse_pos)` runs every frame (L2404).
5. **`_update_xray_grid()`** sets 5 shader parameters every frame (L1844-1848) even when nothing changed.
6. **`grid_mat.set_shader_parameter("fade_distance", ...)` every frame** (L2377).
7. **PAINT mode raycasts every frame** (L2373-2376, `_raycast_screen`) to find the hovered mesh.
8. **`camera_rig.gd:72` `_process`**: `gui_get_focus_owner()` plus ~10 `Input.is_key_pressed` calls and `_apply()` every frame, even when the camera is still.
9. **`catalog_panel.gd:685` `_process`**: scrollbar maths and string formatting each frame while visible; hover card logic each frame.
10. **`terrain.gd:244` `_process`**: iterates `_dirty` / `_foliage_dirty` dictionaries each frame (cheap when empty). `_update_collision()` (L452) copies the **whole height array** (`res * res` floats, up to 256 m / 0.25 m = 1M floats) after every sculpt, throttled to ~0.12 s.

Allocation / load costs outside `_process`:

- **Autosave** (`_autosave()` L3429): `_layout_data()` + `JSON.stringify` run on the main thread (only the file write is threaded). A big scene (thousands of objects, large terrain) will hitch every 30 s when dirty. `terrain.to_dict()` serialises the heightmap.
- **Timelapse capture** (`_capture_timelapse()` L3477): `recorder.sample()` calls `JSON.stringify(o.overrides)` per object per capture (`timeline_recorder.gd` L57) and renders a frame; runs every 10 s when dirty.
- **Collision per model** (`placed_object.gd` ~L781): `create_trimesh_shape()` per mesh instance: expensive for dense models; recomputed on `replace_model`.
- **Asset scan** (`asset_library.gd` `rescan()`): walks 1,400+ models at start (no model is loaded until placed; thumbnails are cached in `user://thumbs`). `instantiate()` duplicates a cached node tree per placement (`duplicate()`, L142): reasonable.
- **Water** (`water_system.gd` `rebuild()` L56): frees and re-floods all bodies whenever models change (`_water_dirty`), on the main thread.
- `main.gd` is a **278 KB, ~7,300-line single script**: slow to open in the editor and slow to reload on every `--import`; consider splitting only if it hurts.

### Candidate optimisations (not applied, awaiting your approval one by one)

| # | Change | Expected benefit | Risk |
|---|---|---|---|
| A | Cache the object list: keep an `Array[PlacedObject]` updated on add / remove (or a dirty flag) instead of rebuilding in `_objects()`; use `.get_child_count()` for counts | Large with many objects; removes per-frame allocation (finding 1-2) | Low-medium: every add/remove path (undo, load, duplicate, scatter, timelapse replay) must update it; stale cache bugs |
| B | Redraw the overlay only when selection / hover / ghost / mode changed (dirty flag); skip trigger-area loop unless such objects exist | Medium to large (finding 1) | Low: overlay is purely visual; risk is a missed invalidation (stale boxes) |
| C | `_prune_selection()`: iterate in place / only when something was freed; skip when `selection.is_empty()` | Small, free | Very low |
| D | Skip `gizmo.redraw()` / `hit_test` when no target and not dragging; set shader params only on change | Small | Very low |
| E | Do the autosave serialisation incrementally or in a thread (needs a snapshot of the data) | Removes 30 s hitches in big scenes | Medium: thread safety of the node data |
| F | Camera `_process` early-out when no keys and distance already at goal | Tiny | Very low |
| G | Terrain: only copy the changed region into the HeightMap shape, or lengthen the throttle | Smoother sculpting on large terrain | Medium: `HeightMapShape3D` needs the full array; may not be possible |
| H | Split `main.gd` into several scripts | Editor / load time, maintainability | High (large refactor, touches everything); do last, if at all |

## 3. How to measure (do this before and after any optimisation)

1. Make a heavy test scene: place or scatter a few thousand objects, add terrain and a water body. Save it, and always use the same scene.
2. Run the project from the Godot editor (F5). Enable **Debugger > Profiler** (and **Monitors**: FPS, Process time, Objects, Draw calls, Primitives, Memory) and press Start.
3. Frame time: look at the **Time** column for `_process` per script (main.gd, camera_rig.gd, transform_gizmo.gd), grouped by function, with the camera idle, with an object selected, in PAINT mode and while sculpting.
4. Quick numbers without the profiler: temporarily print `Performance.get_monitor(Performance.TIME_PROCESS)` once a second, or use `Time.get_ticks_usec()` around `_draw_overlay()` / `_objects()` and print the average over 300 frames.
5. Hitches: look at the profiler graph spike every 30 s (autosave) and 10 s (timelapse); `Performance.TIME_PROCESS` max over the last 60 frames.
6. Compare before / after on the same scene, same window size, same camera position. Record frames per second and the per-function ms in the commit message of the optimisation.
7. Safety net: run `tools\check.ps1` after each change. It does not measure speed; it only proves nothing broke at load.

## 4. What was not verified in this audit

- No profiling was done (headless run only); all performance findings are from reading the code.
- The updater's download / install against a real GitHub release, and a real update from an older installed exe, were not run (no published release exists yet). The version compare, checksum, release parsing and the install helper (swap, backup, rollback) were run with fake data.
- The exported exe's own `res://VERSION` lookup was not run (headless export only, exe inspected for the file).
- `--selftest` was not run (hangs without model packs).
