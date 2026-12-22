# Upgrade plan, Phases 11-15

## Phase 11 audit
| Question | Finding |
|---|---|
| Why does traffic look stopped? | Not an engine bug. The app starts in **manual** mode with `PH_NS_THROUGH` held until `P` or `C` is pressed. Measured (600 s, medium demand, seed 1): held phase = 51 exited, 100 waiting outside, queues 16/16; phases cycled every 30 s = 165 exited, 2 waiting. Few cars are visible because there is one junction with 60 m arms (about 19 vehicles on average) and no density control. |
| Why does motion look jerky? | The engine steps at 10 Hz and `VehicleView` draws the last step without interpolation. |
| Vehicles | One box per vehicle, one length (4.5 m), no wheels, lamps or types. |
| Signals | Phase state exists in the engine but no signal head is drawn. |
| Three intersections | `CorridorEnvironment` runs three *separate* one-junction simulations joined by a fixed 25 s delay (ADR-0013). There is no road between them, so they cannot be shown as one city. |
| What a real 2x2 grid needs | Routes over several junctions, lanes shared by two junctions, one signal state per junction, box-blocking protection, demand per entry road, per-junction controllers and observations. |

Baseline before any change (RTX 4060 Laptop, 1920x1055, VSync off, `tests/perf_baseline.gd`): 453-610 FPS, 0.4-0.6 ms GPU, 140-160 draw calls, 4.8k triangles, 124 MB video memory. Engine: 225-400x real time headless with one junction.

## Design
```mermaid
flowchart LR
  J[configs/networks/city/*.json] --> C[CityNetwork]
  C --> S[TrafficSim: one engine, all junctions]
  S --> E[CityEnvironment: observations, rewards, metrics]
  E <-->|TCP JSON lines| P[Python: PPO / MAPPO]
  P -->|exported actors| M[policies/*.json]
  S --> R[SimulationRunner]
  M --> R
  R --> V[Views: roads, city, vehicles, signals, HUD, camera]
```
Views only read the simulation. The engine, environment and controllers contain no nodes, so headless runs are unchanged.

## Order
1. Foundation: `CityNetwork` and multi-junction engine (needed by every later phase; earlier results must stay bit-identical).
2. Phase 12: roads, city, vehicles, signals, lighting ([ADR-0017](../decisions/0017-forward-plus-procedural-visuals.md)).
3. Phase 13: free camera, follow mode, HUD, controls ([ADR-0018](../decisions/0018-app-shell-and-camera.md)).
4. Phase 14: network selection, 2x2 grid, startup screen ([ADR-0016](../decisions/0016-connected-city-networks.md)).
5. Phase 15: four agents, independent PPO and MAPPO, evaluation ([ADR-0019](../decisions/0019-four-agent-training.md)).

## Rules kept
Phase 0-10 configs, records and documents stay. The old one-junction scene (`scenes/main/main.tscn`) and corridor environment stay as regression references. No new dependency and no downloaded asset.
