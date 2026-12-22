# Visuals and application (Phases 12-14)

Decisions: [ADR-0017](../decisions/0017-forward-plus-procedural-visuals.md) (renderer, procedural assets), [ADR-0018](../decisions/0018-app-shell-and-camera.md) (app shell, camera).

## Who does what
| Script (`godot/scripts/`) | Job |
|---|---|
| `app/app.gd` | Startup screen or running session, saved camera settings, command line |
| `app/session_config.gd` | The choice (network, controller, density, seed) and every reason it cannot run |
| `app/city_session.gd` | Owns runner, views, camera, HUD; routes keys |
| `core/city_runner.gd` | Fixed steps from frame time, one controller per junction, live density, rolling statistics. Not a node, draws nothing |
| `visual/road_view.gd`, `city_scenery.gd`, `sky_view.gd` | Static world, built once |
| `visual/signal_view.gd` | Lamps from `junction_signals` |
| `visual/vehicle_fleet_view.gd` | All vehicles, one MultiMesh per type |
| `visual/mesh_lod.gd` | Simpler copies of generated models for distant instances |
| `camera/city_camera.gd` | Free flight, presets, following |
| `ui/` | Theme, startup screen, HUD, network map |

All shapes are generated in code (`mesh_kit.gd`, `surface_kit.gd`, `vehicle_meshes.gd`) and all surfaces are shaders, so the repository holds no image or model files.

## Techniques worth knowing
- **Rooms behind windows** (`facade.gdshader`): *interior mapping*. The shader follows the view ray into an imaginary box behind each pane and colours the wall, shelf or lamp it hits. No geometry is added.
- **Level of detail**: vehicles beyond 75 m, parked cars beyond 60 m, people beyond 72 m and trees beyond 95 m use copies with fewer triangles.
- **Graphics setting** on the startup screen: *High* adds bounced light (SSIL), evening haze, 4x MSAA and a larger shadow map; *Balanced* leaves them out.
- People walk in the vertex shader on simulated time, so they stop on pause.

## Animation comes from the simulation
| What you see | Source |
|---|---|
| Position, heading | Route position of the last two 0.1 s steps, interpolated; the picture is at most 0.1 s of simulated time behind the engine |
| Wheel rotation | Distance driven / wheel radius |
| Front wheel steering | Angle between the car and its path at the front axle |
| Brake lights | Engine acceleration below -0.7 m/s², or standing still |
| Indicators | Next movement of the vehicle's route, from 42 m before the junction |
| Body pitch, two-wheeler lean | Acceleration; speed² × curvature / g |
| Signal lamps and stop-line bars | `SignalState` of that junction |

**Amber.** The engine has no amber: between two phases it holds 3 s of all red. The lamps show amber for the first 2 s of that clearance. This is a display choice; no vehicle may enter during it, exactly as with red.

Vehicles fade in and out over 9 m where roads leave the city. Cars, wheel tracks and signals are never moved for looks.

`tests/test_app.gd` checks this headless: drawn vehicles are at the engine's position, frame-to-frame motion is continuous, lamps equal the signal state at every step, and a run with views, camera and irregular frame times ends in the same state hash as a plain loop.

## Limits
- The camera does not collide with buildings.
- Turning vehicles follow the lane-centre path of the engine with two axles; long vehicles do not swing wide.
- People on the pavements and cars in the car parks are decoration. They are not part of the simulation, so people never cross a road and parked cars never move.
- At 4x and 8x, if the computer cannot keep up, simulated time runs slower than chosen (the speed label turns red); step size and results do not change.

## Performance
Measured with `tests/perf_city.gd` (numbers in `experiments/phase12-performance/`):
RTX 4060 Laptop, Ryzen 7 7840HS, window 1920x1055, VSync off, 2 x 2 grid, heavy traffic (about 195 vehicles), 1x speed. **A training job with 6 simulation processes was loading the CPU**, so these are lower bounds.

| Setting | Mean FPS (lowest - highest view) | Worst p99 frame | GPU time | Triangles per frame |
|---|---|---|---|---|
| Day, Balanced | 200-268 | 7.0 ms | 3.3-4.6 ms | 1.9-3.4 M |
| Day, High | 161-210 | 7.1 ms | 4.4-5.8 ms | 1.9-3.3 M |
| Night, High | 136-194 | 8.1 ms | 4.7-6.9 ms | 1.7-3.1 M |

The first version of these visuals (files without `v2_`) ran at 88-146 FPS. Adding parks, people, parked cars and the outskirts brought it down to 65-88 FPS with up to 18 million triangles; the level-of-detail copies then cut that to about 3 million. Video memory is 325 MB (Balanced) or 560 MB (High). One simulation step takes about 1.1 ms with 195 vehicles; the budget at 8x speed is 12.5 ms. Before the upgrade the app drew one junction with box vehicles at 453-610 FPS (Phase 11 baseline).
