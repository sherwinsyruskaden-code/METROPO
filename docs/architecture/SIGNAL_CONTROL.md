# Signal Control and Baselines (Phase 4)

Decision record: [ADR-0010](../decisions/0010-signal-controller-interface.md).

## Controller interface
`SignalController` (`godot/scripts/control/`) is called once per step **before** `TrafficSim.step()`: `controller.update(sim)`. It reads the simulation through its public API only and calls `sim.set_phase()`. The base class owns the phase state machine (green, then all-red clearance of `intergreen_s`, then the next green); subclasses implement `_decide(sim)` = "which phase should be green next".

The all-red clearance stands in for yellow plus all-red. Vehicles already past the stop line keep their junction claim, so the next phase cannot enter until they clear; the clearance is therefore a comfort/realism interval, and safety does not rely on its length.

| Controller | Logic |
|---|---|
| `FixedTimeController` | Repeats a plan of (phase, green seconds). Default cycle 108 s: NS through 25, N 10, S 10, EW through 25, E 10, W 10, plus 6 x 3 s clearance. |
| `ActuatedController` | Detector zone = last 35 m before each stop line; a vehicle counts as demand for a phase if its own movement is green in that phase. Min green 6 s, gap-out after 3 s without detection, max green 35 s. Next phase = next in cyclic order that has demand; with no demand anywhere the current green rests. |

Parameters: `configs/controllers/default.json`. `ControllerLoader.create(kind, net, path, errors)` validates and builds a controller.

## Scenarios and metrics
`configs/scenarios/*.json` (schema v1) swap the demand block of the base simulation config: light/medium/heavy balanced (150/300/450 vph per approach), `ns_dominant` (500 N+S, 150 E+W), `rush_profile` (multiplier 0.5, 1.5, 0.5). Each lasts 1800 s.

`MetricsCollector` (`scripts/simulation/`) reports throughput, mean travel time, stopped time, stops per vehicle, queue mean/max (sampled each second), speed, collisions, overruns, and **vehicles unserved** (generated but not yet exited, including waiting arrivals), so leaving cars waiting cannot hide in the averages. `Evaluation.run_episode` runs one (controller, scenario, seed) headless and is shared by the tool and the tests.

## Reproducing the baselines
```powershell
godot --headless --path godot --script res://tools/run_baselines.gd -- --seeds=1,2,3 --out=experiments/phase4-baselines
```
All controllers see the same seeds, hence the same random demand. Visual mode: key `C` cycles manual / fixed_time / actuated.

## Results (means of seeds 1-3, 1800 s each; Ryzen 7 7840HS, headless; 30 episodes in about 170 s)
| Scenario | Controller | Throughput vph | Mean travel s | Mean stopped s | Mean queue | Unserved |
|---|---|---|---|---|---|---|
| heavy_balanced | fixed_time | 1472.7 | 93.1 | 60.8 | 28.2 | 185.7 |
| heavy_balanced | actuated | 1494.7 | 100.2 | 71.2 | 32.5 | 141.0 |
| light_balanced | fixed_time | 628.7 | 48.2 | 26.5 | 5.0 | 7.3 |
| light_balanced | actuated | 633.3 | 36.8 | 16.6 | 3.2 | 5.7 |
| medium_balanced | fixed_time | 1118.7 | 84.0 | 54.6 | 19.3 | 42.7 |
| medium_balanced | actuated | 1140.0 | 78.2 | 52.2 | 18.0 | 25.7 |
| ns_dominant | fixed_time | 1094.7 | 79.1 | 49.2 | 16.9 | 127.0 |
| ns_dominant | actuated | 1222.0 | 74.5 | 47.5 | 17.6 | 62.7 |
| rush_profile | fixed_time | 959.3 | 89.7 | 59.1 | 17.9 | 29.7 |
| rush_profile | actuated | 1015.3 | 81.7 | 55.2 | 16.6 | 11.7 |

Raw per-episode data: `experiments/phase4-baselines/results.{json,csv}`. All episodes: 0 collisions, 0 stop-line overruns.

Reading: actuated control lowers travel time and unserved vehicles in all scenarios except heavy balanced demand, where the intersection is saturated and both controllers are limited by capacity (actuated throughput is slightly higher but travel time is worse). These are the numbers a learned controller must beat.

## Limitations
One intersection, one fixed phase set, protected movements only. Fixed-time plan is hand-chosen, not optimised (e.g. Webster); the actuated parameters are textbook values, not tuned. Three seeds give indicative, not statistically strong, comparisons (Phase 7 adds proper multi-seed evaluation).
