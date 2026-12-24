# Complete development history

How METROPO was built, from the first commit on 2026-12-19 to its completion on 2026-12-24. Sources: Git history, pull requests, experiment records, decision records and local work-session timestamps. The original plan had phases 0 to 10; phases 11 to 15 were added on 22 December and phase 16 on 23 December.

## 1. Time

### What can be stated, and how sure it is
| Quantity | Value | Basis | Certainty |
|---|---|---|---|
| Calendar time | 4 days 22 hours (19 Dec 14:47 to 24 Dec 12:50) | first commit to the last commit before this handover | exact |
| Training, all 28 recorded runs | **21.2 hours** | elapsed time in every `progress.csv` | measured |
| Active development, testing and debugging together | **about 9 hours** until 24 Dec 13:00 | local work-session timestamps; pauses over 10 minutes not counted | estimate: 5.2 h if only pauses up to 5 minutes count, 10.2 h with 15 minutes |
| Testing and debugging alone | unknown | never recorded separately | |
| Evaluation runs | about 6 hours for Phases 8, 9, 10 and 15 (0.7 + 1.8 + 2.5 + 0.8) | rounded values in the phase notes. The Phase 16 evaluation was paused for hours and its running time was not recorded | approximate, incomplete |
| Everything else (nights, breaks, unattended runs) | the rest of the calendar time | cannot be divided further | |

Active time by day: 19 Dec 0.4 h, 20 Dec 2.0 h, 21 Dec 3.2 h, 22 Dec 1.7 h, 23 Dec 0.9 h, 24 Dec 0.6 h (until 13:00; the closing documentation is not included). The categories overlap, since training often ran during other work, so **they must not be added up**.

### Why there is no working time per phase
Several phases were committed in one go after the work was finished, so the time between commits is not working time. The table shows when each phase was committed and how long its recorded training ran. Nothing more precise can be proved.

| Phase | Committed (first to last, local time) | Recorded training |
|---|---|---|
| 0 Foundation | 19 Dec 14:47 | |
| 1 3D environment | 19 Dec 15:09, merged 20 Dec 22:11 | |
| 2 Road network | 20 Dec 22:19, merged 22:25 | |
| 3 Traffic engine | 20 Dec 22:39 | |
| 4 Ordinary controllers | 20 Dec 22:47 | |
| 5 RL environment | 20 Dec 22:55 | |
| 6 PPO | 21 Dec 00:52 | 1.56 h (4 runs) |
| 7 Evaluation | 21 Dec 03:23 | 1.97 h (2 runs) |
| 8 Independent PPO | 21 Dec 10:55 | 0.66 h (1 run) |
| 9 MAPPO | 21 Dec 16:09 to 22 Dec 00:52 | 5.92 h (6 runs) |
| 10 Extensions | 22 Dec 01:56 to 15:34 | 2.95 h (3 runs) |
| 11 Audit and design | 22 Dec 17:06 | |
| 12 Visuals | 22 Dec 17:35 to 23 Dec 02:56 | |
| 13 and 14 Application, city networks | 22 Dec 17:06 to 23 Dec 02:46 | |
| 15 Four agents | 22 Dec 17:12 to 23 Dec 08:41 | 3.96 h (6 runs) |
| 16 Validation | 23 Dec 17:02 to 24 Dec 01:59 | 4.22 h (6 runs) |

```mermaid
flowchart LR
  A["0-2<br/>foundation"] --> B["3-4<br/>traffic and<br/>baselines"] --> C["5-7<br/>one agent"] --> D["8-10<br/>corridor,<br/>MAPPO"] --> E["11-14<br/>real city<br/>and app"] --> F["15<br/>four agents"] --> G["16<br/>repeat and<br/>correct"]
```

## 2. The phases

### Phase 0: foundation
- **Objective:** repository, rules, requirements, architecture and plan before any code.
- **Why necessary:** a simulator and a learning system can become entangled quickly. Fixing the borders first was cheap.
- **Implemented:** [requirements](../requirements/SRS.md), [architecture](../architecture/SYSTEM_ARCHITECTURE.md), [roadmap](../roadmap/DEVELOPMENT_ROADMAP.md), folder structure.
- **Decisions:** Godot, Python with PyTorch, PPO first, modular monolith, training without graphics, multi-agent learning later ([ADR-0001 to 0006](../decisions/README.md)).
- **Problems:** none recorded.
- **Validation:** documents reviewed for consistency; there was no code to test.
- **Commit:** `af0da5b`.

### Phase 1: Godot project and 3D environment
- **Objective:** a Godot project with a static junction and cameras that also starts without a window.
- **Why necessary:** to prove early that windowed and headless operation both work, since everything else depended on it.
- **Implemented:** road, buildings and street lights generated in code, three camera views, a check script. Notes: [GODOT_FOUNDATION](../architecture/GODOT_FOUNDATION.md).
- **Concepts:** scenes and nodes, generated meshes, renderer choice.
- **Decisions:** the light "Mobile" renderer ([ADR-0007](../decisions/0007-godot-mobile-renderer-baseline.md)), replaced in Phase 12.
- **Problems:** no particular bug is recorded.
- **Validation:** 37 structure and camera checks; about 800 to 980 frames per second in the three views without frame limit.
- **Commits:** `12a5e4b`, `cf6f233`, merged as `79c5143` (pull request 1).

### Phase 2: road network model
- **Objective:** describe the junction as data instead of placing it by hand.
- **Why necessary:** the picture, the traffic engine and the agents need the same description of lanes.
- **Implemented:** network format, loader, validator, conflict calculation; the 3D junction is built from the file ([ROAD_NETWORK](../architecture/ROAD_NETWORK.md)).
- **Files:** `configs/networks/four_way_intersection.json`, `godot/scripts/network/`.
- **Decisions:** JSON with plain typed classes ([ADR-0008](../decisions/0008-json-road-network-model.md)). Vehicles and signal timing were moved to Phases 3 and 4.
- **Problems:** a hidden one: opposite left turns were classified as free of conflict. It surfaced in Phase 3.
- **Validation:** tests with valid and deliberately broken networks.
- **Commits:** `fc8673c`, `6d80163`, `a3a388e` (pull request 2). `5055b99` then changed the workflow to commits directly on `main`.

### Phase 3: traffic engine
- **Objective:** vehicles that follow, brake, turn and queue without colliding, repeatably, without graphics.
- **Why necessary:** every later result is only as good as this engine.
- **Implemented:** car following, random arrivals, junction claims, collision check, state fingerprint ([TRAFFIC_ENGINE](../architecture/TRAFFIC_ENGINE.md)).
- **Files:** `godot/scripts/simulation/`, `configs/simulation/default.json`.
- **Decisions:** fixed 0.1 s step, Intelligent Driver Model, claims before entering ([ADR-0009](../decisions/0009-simulation-model.md)).
- **Problems and solution:** a long test with quickly changing lights found collisions. Opposite left turns pass about 1.2 m apart, less than a car's width, without their lines crossing. A "near" conflict (below 2 m) was added, and the shared left-turn phases became one protected phase per approach (`4268f2b`).
- **Validation:** 46 checks including 1800 s under stress; about 500 times real time at normal demand.
- **Commits:** `4268f2b`, `05912ed`, `50efe58`, `53919ec`.

### Phase 4: ordinary signal control
- **Objective:** fixed-time and actuated control, scenarios and metrics.
- **Why necessary:** without an honest comparison, a learned controller's numbers mean nothing.
- **Implemented:** a common controller interface, five traffic scenarios, the metrics collector ([SIGNAL_CONTROL](../architecture/SIGNAL_CONTROL.md)).
- **Decisions:** the base class owns the sequence green, all red, green, so every controller obeys the same safety rules ([ADR-0010](../decisions/0010-signal-controller-interface.md)). "Unserved vehicles" became a metric, so that blocked traffic cannot hide in averages.
- **Problems:** none recorded.
- **Validation:** 30 episodes, no collisions. Actuated control had shorter travel times in four of five scenarios.
- **Commits:** `c5c17f5`, `f659236`, `798aea9`, `679153b`.

### Phase 5: reinforcement-learning environment
- **Objective:** let Python control the simulation.
- **Why necessary:** learning needs a well-defined "observe, act, get reward" loop.
- **Implemented:** written protocol, server in Godot, client and environment in Python, 28-number observation, reward ([RL_ENVIRONMENT](../architecture/RL_ENVIRONMENT.md)).
- **Files:** `interfaces/README.md`, `godot/tools/rl_server.gd`, `godot/scripts/rl/`, `python/metropo/client.py`, `env.py`.
- **Decisions:** local TCP with one JSON object per line ([ADR-0011](../decisions/0011-godot-python-transport.md)).
- **Problems:** none recorded.
- **Validation:** protocol, shape and repeatability tests; round trip just under 2 ms, 45 to 76 decisions per second.
- **Commits:** `4f35a7f`, `13fe179`, `48605e5`.

### Phase 6: PPO for one junction
- **Objective:** a first agent that learns.
- **Why necessary:** one agent had to work before several could be studied ([ADR-0006](../decisions/0006-defer-multi-agent-learning.md)).
- **Implemented:** PPO, training program, comparison with the baselines ([TRAINING](../architecture/TRAINING.md)).
- **Files:** `python/metropo/ppo.py`, `train.py`, `evaluate.py`.
- **Decisions:** own small implementation on the processor ([ADR-0012](../decisions/0012-own-ppo-in-pytorch.md)).
- **Problems and solutions:** run 1 learned nothing in 44 updates. *First cause:* the value loss used up a shared gradient limit; actor and critic were then limited separately and rewards scaled down (run 2). *Second cause:* free phase choice meant constant switching; actions became "keep or advance", with an initial preference to keep (run 3). Run 4 used the full length and a somewhat higher learning rate. The failed runs are kept.
- **Validation:** unit tests, among them a GAE calculation by hand; 75 episodes. Better return than both baselines in four of five scenarios.
- **Commits:** `f76f14a`, `4e85ed1`, `14bc3fc`.

### Phase 7: evaluation and repeatability
- **Objective:** find out whether the Phase 6 result holds.
- **Why necessary:** one training run can be luck.
- **Implemented:** two more training seeds, confidence intervals, paired comparison, export of policies to the 3D view with a test that both languages agree ([EVALUATION](../architecture/EVALUATION.md)).
- **Problems:** training seed 2 was clearly worse on heavy and north-south traffic. This was the first sign of a theme that later decided the project.
- **Validation:** 375 episodes, no collisions; recorded episodes reproduce exactly.
- **Commits:** `30e7507`, `58f0c21`, `569e9a0`.

### Phase 8: several independent agents
- **Objective:** one agent per junction in a row of three.
- **Why necessary:** the step from one learner to several.
- **Implemented:** a corridor of three simulations connected by a fixed 25 s delay; independent PPO ([MULTI_INTERSECTION](../architecture/MULTI_INTERSECTION.md)).
- **Decisions:** linking existing simulations instead of rewriting the engine ([ADR-0013](../decisions/0013-linked-corridor-for-multi-agent.md)). It was quick, but it was not a real road, and Phase 14 replaced it.
- **Problems:** further training did not beat the copied single-junction policy. One suspected reason was that the junctions hardly affected each other.
- **Validation:** 160 episodes; a corridor of length one equals the old environment.
- **Commits:** `1b280c4`, `ac661db`, `53ba3e8`.

### Phase 9: MAPPO
- **Objective:** training with a shared critic, compared with independent PPO.
- **Why necessary:** this is the method designed for cooperating agents.
- **Implemented:** spill-back between junctions, MAPPO, three runs per method ([MAPPO](../architecture/MAPPO.md)).
- **Files:** `python/metropo/mappo.py`, `train_mappo.py`, `evaluate_multi.py`.
- **Decisions:** half own and half team reward, critic trained alone first ([ADR-0014](../decisions/0014-spillback-and-mappo-design.md)).
- **Problems:** neither method beat the copied policy; one MAPPO run collapsed on one scenario.
- **Validation:** 324 episodes, no collisions; the Phase 8 result was reproduced first.
- **Commits:** `ef87f24`, `3247ca0`, `7fa527b`, `7f51a9d`, `44e87d0`, `8bba837`.

### Phase 10: two follow-up questions
- **Objective:** was the learning rate too high, and do the policies work on traffic they never saw?
- **Why necessary:** Phase 9 left open whether the method or its settings had failed.
- **Implemented:** MAPPO with a third of the learning rate; four new scenarios ([PHASE10_EXTENSIONS](../architecture/PHASE10_EXTENSIONS.md)).
- **Decisions:** only extensions that answer an open question; graph networks, forecasting and emergency vehicles were not built ([ADR-0015](../decisions/0015-phase10-extensions.md)).
- **Outcome:** the gentler runs beat the Phase 9 MAPPO runs in all ten scenarios and none collapsed, but the copied policy was still not beaten.
- **Problems:** some Phase 9 figures needed correction (`ab6f608`); one interrupted run was restarted and repeated its updates exactly.
- **Validation:** 288 episodes on unseen and 432 on known scenarios, of which 324 were reused from Phase 9.
- **Commits:** `fd381ab`, `47e726f`, `cecc925`, `ab6f608`.

### Phase 11: audit and design of the city
- **Objective:** plan the step from a corridor of separate simulations to a connected city, without breaking old results.
- **Why necessary:** coordination should be studied on roads where queues are physical.
- **Implemented:** [UPGRADE_PLAN](../architecture/UPGRADE_PLAN.md), decision records 0016 to 0019 and measurements of the old version.
- **Problems:** none recorded.
- **Validation:** frame-rate baseline recorded for comparison.
- **Commit:** `5ea5ebd`.

### Phase 12: city and vehicle visuals
- **Objective:** a convincing 3D city.
- **Why necessary:** the project should be understandable by watching it. It has no influence on results.
- **Implemented:** roads, houses, trees and nine vehicle models generated in code; day, sunset and night; rooms behind windows; simpler models at a distance ([VISUALS](../architecture/VISUALS.md)).
- **Concepts:** shaders (small programs on the graphics card), drawing many copies in one call (MultiMesh), level of detail.
- **Decisions:** the stronger Forward+ renderer, no downloaded models ([ADR-0017](../decisions/0017-forward-plus-procedural-visuals.md)).
- **Problems and solution:** added detail raised the load to 18 million triangles and the rate fell to 65 to 88 frames per second; simplified distant copies reduced that to about 3 million.
- **Validation:** drawn vehicles must match the engine; 124 to 258 frames per second on the reference laptop.
- **Commits:** `32f064d`, `573faac`.

### Phase 13: cameras and live display
- **Objective:** move freely, follow vehicles, read live numbers.
- **Why necessary:** behaviour of agents must be inspectable, not only their averages.
- **Implemented:** six camera modes, display, minimap, controls for speed and demand. Files: `godot/scripts/camera/city_camera.gd`, `godot/scripts/ui/`.
- **Decisions:** camera keys and simulation keys do not overlap ([ADR-0018](../decisions/0018-app-shell-and-camera.md)).
- **Problems:** after use by hand, keys changed: Space and Ctrl for up and down, K for pause, later a faster descent; the follow camera was blocked by queued vehicles (`f41f3d1`).
- **Validation:** automated camera and display tests, plus use by hand.
- **Commits:** `fe320b6` (with Phase 14), `72b03d1`; later `f41f3d1`, `5e6753a`.

### Phase 14: connected networks and start screen
- **Objective:** one simulation with real roads between junctions, chosen on a start screen.
- **Why necessary:** Phases 8 to 10 only imitated the connection between junctions.
- **Implemented:** routes of any length, roads shared by two junctions, no entry without room behind the junction, vehicle types, four networks ([CITY_NETWORK](../architecture/CITY_NETWORK.md)).
- **Files:** `godot/scripts/city/city_network.gd`, `configs/networks/city/`, `godot/scripts/app/`.
- **Decisions:** extend the engine instead of writing a second one ([ADR-0016](../decisions/0016-connected-city-networks.md)).
- **Problems:** the main risk was changing old results by accident, so single-junction runs must still match the fingerprints recorded in Phase 4. One defect stayed unnoticed until Phase 15.
- **Validation:** collision, spill-back and repeatability tests under heavy traffic.
- **Commits:** `a939f39`, `fe320b6`, `39f81cf`.

### Phase 15: four agents on the grid
- **Objective:** independent PPO against MAPPO on the connected 2 x 2 grid.
- **Why necessary:** this is the project's main question on its main network.
- **Implemented:** a four-agent environment, six simulations in parallel, three runs per method ([FOUR_AGENTS](../architecture/FOUR_AGENTS.md)).
- **Files:** `godot/scripts/rl/city_environment.gd`, `python/metropo/city_rollout.py`, `train_city.py`, `evaluate_city.py`.
- **Decisions:** same start, budget and traffic for both methods ([ADR-0019](../decisions/0019-four-agent-training.md)).
- **Problem and solution:** the evaluation reported **one collision in 594 episodes**. A right turn is 10.9 m long, a bus 11.8 m. Once the front of a turning bus had left the turn, the driver behind no longer saw its tail. Fixed with a regression test (`0f0375c`), and all 594 episodes were run again: no collision.
- **Outcome at the time:** MAPPO ahead of independent PPO in 9 of 11 scenarios. **Phase 16 withdrew this conclusion.**
- **Commits:** `ec502e4`, `6b5df3a`, `0f0375c`, `2532652`, `32ce13d`, `7b32365`.

### Phase 16: validation and correction
- **Objective:** check the Phase 15 conclusion properly.
- **Why necessary:** the agents had learned on the engine with the bug, there were only three runs per method, and uncertainty had been measured over traffic instead of over training runs.
- **Implemented:** [audit of the bug](../architecture/ENGINE_FIX_AUDIT.md), a [test plan](../architecture/VALIDATION_PROTOCOL.md) committed before the first run, resumable training, six new runs, 1870 test episodes, new statistics, the [research report](../report/RESEARCH_REPORT.md).
- **Files:** `python/metropo/statistics.py`, `experiments/phase16-validation/`.
- **Outcome:** the advantage of MAPPO disappeared (difference -0.01 with six runs each).
- **Problems:** one MAPPO run was as weak as fixed-time control although its training looked normal, which led to the comparison of greedy and drawn actions. The plan demanded a test that cannot exist for one hypothesis; this is recorded as a deviation. A test hung in a fresh copy without policy files and was corrected (`6358bfe`).
- **Validation:** interrupted and uninterrupted training give identical weights; no collisions; suites also run on a fresh copy.
- **Commits:** `44b368c`, `497d43b`, `f41f3d1`, `2f87e1b`, `563c680`, `84990c3`, `aa0e5a0`, `f5c0e0f`, `6358bfe`.

### After Phase 16
`5e6753a` made the downward flight of the camera faster. The final cleanup and this documentation followed. No further phase is planned.

## 3. What the history teaches
1. **Most serious errors were found by measuring, not by reading code:** the left-turn collisions by a long random test, the bus by a collision counter independent of the rules, the false MAPPO conclusion by repetition.
2. **Failed runs were kept.** They explain why the final design looks as it does.
3. **The spread between training runs was visible in Phase 7** but taken fully into account only in Phase 16.
