# Godot Foundation (Phase 1)

Describes the Godot project in `godot/` as built in Phase 1. **Phase 2 update:** the intersection is no longer hand-placed; it is built from a road network file, see [ROAD_NETWORK.md](ROAD_NETWORK.md). `scripts/network/` holds the (node-free) network model, `tests/` gained `test_network_model.gd` and `test_network_scene.gd`, and `RoadSegment` now takes lane count and lane width instead of a road width. It contains a static 3D environment and a camera system only: **no vehicles, signals, traffic logic or AI exist yet.**

## Requirements and how to run
- Godot **4.8-stable, standard build** (not .NET). Installed outside the repo at `%USERPROFILE%\Tools\Godot\4.8\` (release zip verified against the official SHA-512 sum). The binary is never committed.
- Open in the editor: start Godot, *Import* `godot/project.godot`, press **F5**.
- Run directly (windowed): `Godot_v4.8-stable_win64.exe --path godot`
- Headless checks (no window): `powershell -File godot/tests/run_headless_checks.ps1` (set `METROPO_GODOT` or pass `-Godot` if Godot lives elsewhere).
- Graphical baseline: `Godot_v4.8-stable_win64_console.exe --path godot --script res://tests/perf_baseline.gd -- --out=<dir> [--novsync]`

### Controls
| Key | Action |
|---|---|
| `1` | City Overview |
| `2` | Intersection View |
| `3` | Inspection View |
| `Tab` | Next view |
| `O` | Toggle lane / movement overlay (Phase 2) |
| `Esc` | Quit |

## Project structure
```
godot/
  project.godot            config: Mobile renderer, 1600x900, input actions, main scene
  scenes/
    main/                  main.tscn (root), camera_rig.tscn, hud.tscn
    environment/           initial_environment, ground, world_lighting, road_segment, building, streetlight
    intersections/         four_way_intersection.tscn
  scripts/
    core/                  main.gd (orchestration), hud.gd
    environment/           road_segment.gd, four_way_intersection.gd, building.gd, mesh_builder.gd
    camera/                camera_rig.gd, camera_viewpoint.gd
  assets/materials/        13 plain StandardMaterial3D .tres files (no textures, no models)
  resources/environment/   default_environment.tres (sky, tonemap)
  resources/camera/        three CameraViewpoint resources
  tests/                   validate_project.gd, run_headless_checks.ps1, perf_baseline.gd
```
There are no model or texture files; all shapes and surfaces are generated in code. The Godot project is self-contained; it does not reference anything outside `godot/`.

## Scene organisation
`Main` → `InitialEnvironment` (lighting, ground, `FourWayIntersection`, `Buildings`, `StreetLights`), `CameraRig`, `Hud`.
- **Reusable components**: `RoadSegment` (one road arm), `Building`, `Streetlight`.
- **Procedural geometry**: road arms and buildings are built in `_ready()` from exported dimensions (metres). Lane markings are merged into one mesh per paint colour by `MeshBuilder`, so a stripe costs no extra node.
- **Single source of truth**: `FourWayIntersection` owns road width / sidewalk width / arm length and pushes them to its four arms (`auto_build = false` on the arms; the intersection calls `build()`).
- **World coordinates**: metres, origin at the junction centre, Y up, North = -Z, East = +X. Road width 14 m (4 lanes of 3.5 m), sidewalks 3 m, arms 60 m. Right-hand traffic: stop lines are on the lanes approaching the junction.
- Environment scripts contain geometry only. They do not depend on the camera or HUD, and nothing in them is simulation logic.

## Camera architecture
- `CameraViewpoint` (Resource): name, position, look-at point, FOV; editable in the Inspector.
- `CameraRig` (one `Camera3D`): `go_to(index)` blends position, rotation (quaternion slerp) and FOV with a single 0.8 s cubic tween. No per-frame polling. Emits `viewpoint_changed`. Handles input actions `camera_view_1..3` and `camera_next`.
- `Main` connects the rig's signal to the HUD. The rig knows nothing about the HUD or the environment.

## Rendering configuration
See [ADR-0007](../decisions/0007-godot-mobile-renderer-baseline.md). Summary: Mobile renderer, MSAA 2x, one directional light with 2-split shadows (2048 map, 160 m range), procedural sky, filmic tonemap; no SSAO, SSR, glow, fog, GI or real-time point lights. Streetlight heads are emissive meshes only.

## Validation and measurements
Headless and graphical results are kept separate.

**Headless (`run_headless_checks.ps1`, Godot 4.8, no rendering):** project import; `--check-only` parse of all 9 scripts; `validate_project.gd` (37 checks: startup scene, renderer setting, all 36 scripts/scenes/resources load, every environment element present, three camera views reached with correct position/orientation/FOV, keys `1` and `Tab` switch views); main scene runs 120 frames. Last run: all passed. This does not show that anything renders, and there is no traffic to simulate.

**Graphical (`perf_baseline.gd`, real window):** the scene renders in all three views. Screenshots were inspected by eye during development; they are not committed. Raw numbers: [`experiments/phase1-performance-baseline/`](../../experiments/phase1-performance-baseline/).

Measured on the reference laptop (RTX 4060 Laptop, Vulkan, Forward Mobile), viewport 1600x900, MSAA 2x, 400 frames per view after 90 warm-up frames, with VS Code, a browser and other apps open. Frame time = wall-clock interval between frames. GPU/CPU render time = `RenderingServer.viewport_get_measured_render_time_gpu/cpu`.

| View | VSync on: FPS / avg ms / p95 ms | VSync off: FPS / avg ms / p95 ms | GPU render ms | Draw calls | Triangles |
|---|---|---|---|---|---|
| City Overview | 166 / 6.0 / 8.5 | 983 / 1.0 / 3.7 | 0.26 | 152 | 2,964 |
| Intersection View | 166 / 6.0 / 8.3 | 797 / 1.3 / 4.2 | 0.43 | 140 | 2,880 |
| Inspection View | 166 / 6.0 / 8.5 | 860 / 1.2 / 4.1 | 0.33 | 132 | 2,904 |

- Scene tree: 122 nodes at startup. Godot static memory ~67 MB; reported video memory ~97 MB.
- Process memory: working set 625-687 MB (PowerShell `Get-Process`, Godot process, measured at the end of each run). This includes the Vulkan driver and runtime, not only scene data.
- VSync on caps at about 166 FPS, which looks like the display's refresh rate (not verified separately). The uncapped figures show headroom, not a target.
- GPU utilisation: `nvidia-smi` mid-run reported 37-47% with VSync on and 73-96% with VSync off. This is a coarse, system-wide reading (other apps also use the GPU) and is indicative only.
- Occasional single-frame spikes (max 5-11 ms, one earlier run saw a 149 ms first-frame hitch) were seen; cause not investigated.
- Not measured: per-process GPU utilisation, power draw, performance with traffic (does not exist yet), editor overhead.

## Known limitations
- Camera transitions and keys were verified by simulated input events (headless) and by screenshots of each view. Hands-on use of the live window with a real keyboard is a manual check for the owner.
- Visual style is deliberately plain (flat colours, primitive boxes). Shadow edges are slightly jagged at the 2048 shadow-map size.
- Single junction, roads end abruptly at 67 m.
- (Resolved in Phase 2) Road dimensions now come from `configs/networks/`.
