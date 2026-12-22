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
| `camera/city_camera.gd` | Free flight, presets, following |
| `ui/` | Theme, startup screen, HUD, network map |

All shapes are generated in code (`mesh_kit.gd`, `surface_kit.gd`, `vehicle_meshes.gd`) and all surfaces are shaders, so the repository holds no image or model files.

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
- Pedestrians and parked cars are not simulated, so none are drawn.
- At 4x and 8x, if the computer cannot keep up, simulated time runs slower than chosen (the speed label turns red); step size and results do not change.

## Performance
Measured with `tests/perf_city.gd` (numbers in `experiments/phase12-performance/`):
RTX 4060 Laptop, Ryzen 7 7840HS, window 1920x1055, VSync off, 2 x 2 grid, 1x speed. **A training job with 6 simulation processes was loading the CPU and an old copy of the app was open**, so these are lower bounds.

| Setting | Vehicles | Mean FPS (lowest - highest view) | Worst p99 frame | GPU time | Draw calls |
|---|---|---|---|---|---|
| Day, medium | 79-88 | 128-146 | 9.9 ms | 5.3-6.8 ms | 185-232 |
| Day, heavy | 193-202 | 94-118 | 13.5 ms | 7.3-9.5 ms | 185-221 |
| Night, heavy | 193-206 | 88-107 | 14.8 ms | 8.0-10.2 ms | 163-215 |

Video memory 314 MB (124 MB before). One simulation step takes 0.7 ms (about 80 vehicles) to 1.1 ms (about 195); the budget at 8x speed is 12.5 ms. Before the upgrade the app drew one junction with box vehicles at 453-610 FPS and 0.4-0.6 ms GPU time (Phase 11 baseline): the new picture costs roughly 15 times more GPU time and stays above 60 FPS in every view measured.
