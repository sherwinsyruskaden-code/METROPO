# Software Requirements Specification — METROPO

Status: final (written in Phase 0, extended until Phase 16). Requirement IDs are stable. Items under "Future ideas" are **not** requirements.
Priority: **M** = must (core goal), **S** = should, **O** = optional.

## 1. Problem statement
Traffic-signal timing strongly affects congestion, yet fixed-time and simple actuated controllers adapt poorly to varying demand. Reinforcement learning is a candidate approach, but studying it needs a simulator that is controllable, reproducible, fast enough to train on, and visual enough to inspect agent behaviour. METROPO builds that simulator and the RL tooling around it.

## 2. Objectives
- O1: A custom 3D traffic simulator with plausible vehicle behaviour.
- O2: Classical signal controllers as honest baselines.
- O3: A reproducible RL environment and a single-agent PPO controller.
- O4: Multi-intersection control (independent PPO, then MAPPO).
- O5: Run on a 16 GB laptop without monopolising it.

## 3. Functional requirements

### 3.1 Simulation (see also §6)
- FR-SIM-1 (M): Road network of lanes, intersections and connections, defined by data/config.
- FR-SIM-2 (M): Vehicles accelerate, brake, follow lanes and keep a safe gap to the leader.
- FR-SIM-3 (M): Vehicles perform turning movements through intersections.
- FR-SIM-4 (M): Queues form naturally at red signals.
- FR-SIM-5 (M): Traffic signals with phases, cycle timing, and an externally settable phase.
- FR-SIM-6 (M): Collision avoidance; collisions are detected and reported as errors, not silently ignored.
- FR-SIM-7 (M): Configurable, seedable, time-varying demand.
- FR-SIM-8 (M): Deterministic: same config + seed → same trajectory.
- FR-SIM-9 (S): Connected networks in which one vehicle drives from entry to exit across several junctions (single, three-junction corridor, 2 x 2 grid, custom; `docs/architecture/CITY_NETWORK.md`). *Phase 14.*

### 3.2 Visualisation
- FR-VIS-1 (M): 3D roads, intersections, markings, signals, vehicles, simple buildings.
- FR-VIS-2 (S): Multiple camera perspectives (overview, intersection, follow).
- FR-VIS-3 (S): Live overlay of agent decisions (current phase, chosen action, queue lengths, reward).
- FR-VIS-4 (M): Rendering is optional and cannot change simulation results.
- FR-VIS-5 (S): Detailed city, vehicles, day/sunset/night (`docs/architecture/VISUALS.md`). *Phase 12. Rain was part of the wish and was not built.*
- FR-VIS-6 (S): Startup screen for network, controller, demand, seed and visuals; every option takes effect. *Phase 14.*
- FR-VIS-7 (S): Live metrics, agent decisions, map with the camera position, and controls for speed, pause and demand. *Phase 13.*

### 3.3 AI
- FR-AI-1 (M): Gym-style environment (`reset`, `step`, observation/action/reward spaces) over the simulator.
- FR-AI-2 (M): Fixed-time and at least one actuated baseline controller using the same interface.
- FR-AI-3 (M): Single-agent PPO (PyTorch) with logged training.
- FR-AI-4 (S): Multiple independent PPO agents, one per intersection.
- FR-AI-5 (S): MAPPO with centralised critic and decentralised actors. *Implemented in Phase 9 (`docs/architecture/MAPPO.md`).*
- FR-AI-7 (S): Four separately trained agents on the connected 2 x 2 grid, independent PPO and MAPPO, evaluated against fixed-time, actuated and the reused single-agent policy (`docs/architecture/FOUR_AGENTS.md`). *Phase 15, repeated on new training seeds in Phase 16 (`docs/report/RESEARCH_REPORT.md`).*
- FR-AI-6 (O): GNN-based or forecasting extensions; emergency-vehicle handling. *Not built; reasons in ADR-0015.*

### 3.4 Experiments
- FR-EXP-1 (M): Every run records config, seed, code revision and metrics.
- FR-EXP-2 (M): Evaluation compares agent and baselines on identical scenarios and seeds.
- FR-EXP-4 (S): Training can be interrupted and resumed with identical results; every four-agent run records code version, engine hash and package versions. *Phase 16.*
- FR-EXP-3 (S): Saved models can be loaded to drive the live visual simulation.

## 4. Non-functional requirements
- NFR-1 Modularity: modules communicate only through documented interfaces.
- NFR-2 Reproducibility: seeded randomness, pinned dependency versions once introduced.
- NFR-3 Maintainability: small modules, typed public APIs, documentation kept current.
- NFR-4 Testability: logic testable without a GPU or window.
- NFR-5 Portability: Windows 11 primary; no OS-specific code in core logic.
- NFR-6 Licensing/cost: free and open-source tools only.

## 5. User-facing capabilities (target, by end of project)
Launch a scene, watch traffic flow; switch between controllers (fixed, actuated, trained agent); change demand level; switch cameras; view live metrics; run a headless training or evaluation from the command line.

## 6. Simulation requirements (detail)
Vehicle model details (e.g. car-following model) are chosen in Phase 3 and recorded in an ADR. Fixed simulation time step, decoupled from render frame rate. Intersection conflict handling (signals first; unsignalised out of scope initially). Metrics exposed: queue length, waiting time, throughput, mean speed, stops, collisions.

## 7. AI requirements (detail)
- Observation/action/reward definitions are designed in Phase 5 and justified there.
- Small networks (order of tens of thousands of parameters initially), CPU training first.
- Training uses the headless simulator, never the renderer.
- Agent results are only reported against baselines under identical conditions and multiple seeds.

## 8. Performance constraints
Targets are **budgets to be validated by measurement**, not claims:
- Interactive visual mode: aim for smooth frame rate on the reference laptop alongside other apps (target value set after Phase 1 profiling).
- Headless mode: must run substantially faster than real time (factor to be measured in Phase 3).
- Memory: whole system comfortably within ~8 GB RAM to leave room for other applications (to be verified).
- One training process at a time.

## 9. Hardware limitations
Reference: Ryzen 7 7840HS, RTX 4060 Laptop 8 GB VRAM, 16 GB RAM, Windows 11, other apps open. Consequences: modest render quality (low-poly/simple materials), small models, no large-scale parallel rollouts, no heavy containers/services.

## 10. Testing and evaluation requirements
- Unit tests for traffic logic and the RL environment contract.
- Determinism tests (seed → identical trajectory).
- Integration tests for the Godot↔Python interface (headless).
- Evaluation: multiple seeds, same scenarios for all controllers, report mean and variability; metrics listed in §6.
- No result is claimed without a recorded experiment.

## 11. Out of scope (for the current plan)
SUMO integration; real-world map import or calibration; pedestrians, cyclists, public transport; multi-city scale; web dashboards; databases/cloud/Docker; real-hardware deployment; online learning on real traffic.

## 12. Future ideas (not requirements)
GNN coordination, traffic forecasting, emergency-vehicle priority, weather/incidents, replay-from-recording tool, sim-to-real discussion.
