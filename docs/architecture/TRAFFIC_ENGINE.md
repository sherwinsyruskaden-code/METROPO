# Traffic Engine (Phase 3)

Decisions and rationale: [ADR-0009](../decisions/0009-simulation-model.md).

## Layout
| File | Role |
|---|---|
| `godot/scripts/simulation/sim_config.gd` | Loads and validates `configs/simulation/default.json` |
| `sim_segment.gd` | Lane or connection as a polyline with vehicles sorted by position `s` |
| `sim_vehicle.gd` | Vehicle state (position, speed, route, claim) |
| `signal_state.gd` | Current phase (set externally) and green-group lookup |
| `traffic_sim.gd` | The engine: `step()`, spawning, IDM, claims, metrics, `state_hash()` |
| `godot/scripts/core/sim_runner.gd` | Visual mode only: fixed-step accumulator, pause, speed, phase keys |
| `godot/scripts/environment/vehicle_view.gd` | Draws vehicles with one MultiMesh (read-only) |
| `godot/tools/headless_sim.gd` | Headless runner producing a JSON report |

The simulation never touches nodes; views read it.

## Step order (each 0.1 s)
1. Advance demand: spawn arrivals into pending queues, insert where entry space allows.
2. Per approach lane, front vehicle: decide whether to claim its connection (green + no conflicting claim, within decision distance).
3. Compute IDM acceleration against leader (or the stop line without a claim), integrate speed and position (speed never negative).
4. Move vehicles between segments (lane to connection to out lane), release claims, remove exited vehicles.
5. Collision and invariant counters.

## Units and conventions
SI units. Network conventions as in `ROAD_NETWORK.md` (north = -Z, right-hand traffic). Defaults: vehicle 4.5 x 1.8 m, min gap 2 m, headway 1.5 s, max accel 2 m/s2, comfortable decel 3 m/s2, stop line 5 m before lane end.

## Controls (Phase 1-10 scene; the application has its own keys, see the README)
`P` next phase (then all-red), `Space` pause, `[` / `]` simulation speed 0.5x to 8x. Vehicle colour: red standing, green moving.

## Running
```powershell
godot --headless --path godot --script res://tools/headless_sim.gd -- --seconds=3600 --seed=1 --phase-seconds=30 --demand-scale=1.0 --out=report.json
```
Signal control is provided by `docs/architecture/SIGNAL_CONTROL.md`; this tool cycles all phases every `--phase-seconds` as a stand-in.

## Tests
`godot/tests/test_sim_core.gd`, 46 checks: config validation, architecture separation, geometry, free flow, stopping at red, queues, car following, junction exclusion, Poisson demand and profile, determinism, and a 1800 s soak with rapid phase flips (0 collisions, 0 overruns, invariants every step).

## Measurements
3600 s simulated, seed 1, phases cycled every 30 s. Hardware: Ryzen 7 7840HS, headless, other apps open. Raw reports: `experiments/phase3-sim-throughput/`.
| Demand | Wall time | Speed-up | Peak / mean vehicles | Collisions |
|---|---|---|---|---|
| x1 (300 vph/approach) | 7.1 s | about 500x real time | 41 / 24.6 | 0 |
| x3 (oversaturated) | 44-50 s | about 72-80x | 63 / 60 | 0 |

Per-vehicle cost rises with vehicle count; not yet profiled or optimised.

## Limitations
No lane changing, permissive turns or pedestrians. Conflicts are static geometry; protected phases only. This page describes the engine as built in Phase 3: the all-red clearance came with the controllers ([SIGNAL_CONTROL.md](SIGNAL_CONTROL.md)) and connected junctions in Phase 14 ([CITY_NETWORK.md](CITY_NETWORK.md)).
