# Audit of the engine fix `0f0375c` (Phase 16)

## Short answer
- The bug was real, small and present in **every** Phase 15 training episode. It never affected Phases 3-10 or the single-agent policy.
- The Phase 15 comparison is **still internally valid**: both algorithms were trained on the same (old) engine, and all controllers were evaluated on the same (fixed) engine.
- It is **not a clean final experiment**: the agents learned on slightly different physics from those they were tested on, and no argument can prove that this left learning unchanged. The four-agent runs were therefore repeated on the fixed engine ([protocol](VALIDATION_PROTOCOL.md)).

## What the bug was
A vehicle leaving a lane must keep its distance from vehicles that left the same lane towards another turn ("siblings"), because they still share road space for the first 10 m. `TrafficSim._consider_siblings` looked only at vehicles whose *front* was on the sibling turn. A right turn is 10.9 m long. Once a vehicle's front had passed its end, its tail was still inside those 10 m but no longer visible to a follower going straight or left.

For a car this lasts a moment (its tail is 6-10 m into the turn). For a bus (11.8 m) the tail is still at the very start of the turn, so a follower could drive into it. That happened once in the 594 episodes of the first Phase 15 evaluation (`grid2x2/hotspot_nw`, seed 1001, controller `ippo_s3`).

## Where it applied
| Component | Affected? | Evidence |
|---|---|---|
| City engine (`TrafficSim` with a `CityNetwork`) | yes, from `a939f39` to before `0f0375c` | code history; `test_city.gd` regression test |
| One-junction engine (Phases 3-7, single-agent PPO) | no: siblings are not considered there at all | recorded Phase 4 state hashes and Phase 7 episodes still reproduce exactly |
| Linked corridor (Phases 8-10) | not changed by the fix. The spill-back variant has the same blind spot in a weaker form (cars only, tail between 6.4 and 8 m); its training and evaluation used one engine and recorded 0 collisions | `test_corridor_reproduction.py` |
| Graphics, controllers, observations, reward code | no code changed | the fix touches `traffic_sim.gd` and its test only |

## Which runs used which engine
| Runs | Engine | When |
|---|---|---|
| Single-agent PPO (`phase6-ppo/run4`, `run4_seed2`, `run4_seed3`) | one-junction engine | 20-21 Dec |
| Phase 15 training (`ippo_s1-3`, `mappo_s1-3`) | `ec502e4`, **before the fix** | 23 Dec, 02:43-06:42 |
| Phase 15 first evaluation (`eval_before_fix/`) | `6b5df3a`, **before the fix** | 23 Dec, until 07:38 |
| Phase 15 published evaluation (`eval/`) | `0f0375c`, after the fix | 23 Dec, 07:45-08:36 |

`godot/scripts/simulation` and `godot/scripts/rl` are identical in `ec502e4` and `6b5df3a`.

## How much it changed
**Driving decisions.** `godot/tools/audit_tail_fix.gd` runs the old rule and computes, for every vehicle and step, what the fixed rule would have done. The instrumented engine reproduces the recorded returns of all 21 checked episodes exactly (7 training scenarios x 3 controllers, seed 1000; `experiments/phase16-validation/audit/`).

| Quantity | Value |
|---|---|
| Vehicle-steps with a different acceleration | 0.033% |
| ... different by more than 1 m/s2 | 0.0005% |
| ... caused by a truck or bus | 0.0033% |
| Vehicles affected at least once | 7.7% |
| Episodes affected | 21 of 21 |

**Outcomes.** The same 594 episodes exist on both engines. Traffic is chaotic: after the first changed decision the two versions of an episode drift apart, so 592 of 594 returns differ, typically by several hundred. The *average* does not move:

| Metric, all controllers | Mean before the fix | After minus before (95% interval) |
|---|---|---|
| Return | -3196 | -23 [-62, +16] |
| Travel time (s) | 146.8 | +0.4 [-0.2, +1.0] |
| Waiting time (s) | 76.8 | +0.3 [-0.2, +0.7] |
| Throughput (vehicles/h) | 2054 | -2 [-8, +4] |
| Average queue | 64.0 | +0.4 [-0.2, +0.9] |
| Unserved vehicles | 190.6 | +1.2 [-2.2, +4.6] |

For no controller group does the return change detectably, and the conclusions are the same on both engines.

## Could it have affected ...
- **Vehicle movement:** yes, directly (table above).
- **Observations and rewards:** indirectly. Their code is unchanged, but they are computed from vehicle positions and speeds, which differ after the first affected decision.
- **Collisions:** yes, 1 in 594 evaluation episodes; 0 in 1800 training episodes.
- **Learning:** the training data are different samples of almost the same traffic, without a detectable shift. A systematic effect on what was learned is unlikely, but only retraining can show it.

## Provenance of the single-agent PPO
Restarting its training with the recorded configuration on today's engine reproduces the first two updates of all three seeds to the last recorded digit (`progress.csv`). Two points matter for the comparison:
- It was trained on one isolated junction with cars only. On the grid it meets buses, trucks and traffic shaped by neighbours for the first time.
- Phase 15 used **training seed 1 only**, both as the "zero-shot" reference and as the starting point of all four-agent runs, although Phase 7 had shown large differences between the seeds. The validation evaluates all three seeds.

## Outcome of the retraining
Six new runs on the corrected engine (seeds 4-6) gave no evidence that the bug shaped the earlier results: independent PPO changed by +0.013 in score (p = 0.70), MAPPO by -0.144 (p = 0.30), the latter mostly through one weak run. See the [research report](../report/RESEARCH_REPORT.md), section 7.6.
