# Development Roadmap — METROPO

**Status: all phases (0-16) are complete and the project is closed.** The full history is in [COMPLETE_DEVELOPMENT_HISTORY.md](../final-handover/COMPLETE_DEVELOPMENT_HISTORY.md); this page keeps the plan as it was written.

Each phase started only after the owner approved it. No performance targets are set until experiments exist; "acceptance criteria" are about correctness and completeness, not improvement magnitude.

Common to all phases: update README status and docs; small reviewable commits; report only tests actually run.

## Phase 0 — Project initialisation and engineering foundation
- **Status**: complete (commit `af0da5b`).
- **Objectives**: repository, documents, conventions, Git workflow.
- **Deliverables**: README, CLAUDE.md, SRS, system architecture, ADR 0001–0006, roadmap, agent strategy, interface requirements, directory skeleton, `.gitignore`.
- **Dependencies**: none.
- **Acceptance**: documents mutually consistent; no code or dependencies added; committed on a branch.
- **Testing**: document review (links resolve, terminology consistent).

## Phase 1 — Godot project setup and 3D environment foundation
- **Status**: complete — acceptance criteria below met on 2026-12-19 (Godot 4.8-stable, Mobile renderer). Details: [GODOT_FOUNDATION.md](../architecture/GODOT_FOUNDATION.md), [ADR-0007](../decisions/0007-godot-mobile-renderer-baseline.md).
- **Objectives**: working Godot 4 project; a small static 3D scene; headless launch verified.
- **Deliverables**: `godot/project.godot`, ground/road segment, simple intersection geometry, basic buildings (primitive meshes), camera rig with 2–3 views, version pinned in docs.
- **Dependencies**: Phase 0; Godot 4.x installed (approval needed).
- **Acceptance**: scene opens and runs; cameras switch; the project runs headless without errors; frame time measured and recorded on the reference laptop.
- **Testing**: manual run checklist; headless smoke test script; profiler capture.

## Phase 2 — Single-intersection simulation
- **Status**: complete (merged with pull request 2). Delivered as a data-driven network (no vehicles): [ROAD_NETWORK.md](../architecture/ROAD_NETWORK.md), [ADR-0008](../decisions/0008-json-road-network-model.md). The scene is now built from validated data; signal timing, cycling and the signal state machine are deliberately deferred to Phases 3-4.
- **Objectives**: data-defined single intersection with lanes and connections; basic signal phases (visual).
- **Deliverables**: network data format in `configs/`, lane/connection model, signal controller state machine, markings.
- **Dependencies**: Phase 1.
- **Acceptance**: network loads from config; signal cycles through phases deterministically; logic separate from rendering nodes.
- **Testing**: unit tests of network loading and signal state machine (GDScript test approach chosen and documented, e.g. a lightweight runner).

## Phase 3 — Traffic movement and simulation engine (complete)
- **Objectives**: vehicles with acceleration/braking, lane following, turning, safe gaps, queues, collision avoidance, seeded variable demand; fixed time step; headless mode.
- **Deliverables**: vehicle model (ADR for car-following model), spawner/demand, metrics collector, headless runner, determinism check.
- **Dependencies**: Phase 2.
- **Acceptance**: no collisions/overlaps over long runs under tested scenarios; queues form at red; same seed → same trajectory; headless faster-than-real-time ratio measured and recorded.
- **Testing**: unit tests (car-following invariants, no negative speed, gap ≥ min), determinism test, long-run soak test, profiling before any optimisation.

## Phase 4 — Traditional traffic signal controllers and baselines (complete)
- **Objectives**: fixed-time and actuated controllers; evaluation scenarios and metrics.
- **Deliverables**: controller implementations behind a common control interface, scenario set (demand profiles), metric definitions, baseline results record in `experiments/`.
- **Dependencies**: Phase 3.
- **Acceptance**: baselines run on identical scenarios and seeds; results reproducible; metrics documented.
- **Testing**: controller unit tests; scenario reproducibility test.

## Phase 5 — Reinforcement-learning environment design (complete)
- **Objectives**: specify and build the Godot↔Python interface and Gym-style environment.
- **Deliverables**: interface spec in `interfaces/`, transport ADR, RL environment (`python/metropo/env.py`, `godot/scripts/rl`) with observation/action/reward definitions and rationale, random-policy and baseline-via-env runs.
- **Dependencies**: Phase 4; Python environment set up (approval for dependencies).
- **Acceptance**: `reset/step` contract honoured; deterministic given seed; timeouts handled; round-trip cost per step measured.
- **Testing**: env contract tests, protocol tests, integration test running headless Godot from Python.

## Phase 6 — Single-agent PPO implementation and training (complete)
- **Objectives**: small PPO agent controlling one intersection; understand and debug training.
- **Deliverables**: PPO implementation, small networks, training script with seeds/config/checkpoints, logging.
- **Dependencies**: Phase 5; PyTorch install approved (CPU first).
- **Acceptance**: training runs end-to-end and is reproducible; sanity checks pass (e.g. learning on a trivial scenario); one training process at a time.
- **Testing**: unit tests for advantage estimation and PPO loss on known inputs; overfit-a-tiny-case test; smoke training run.

## Phase 7 — Evaluation and reproducibility (complete)
- **Objectives**: fair, multi-seed comparison of trained agent vs baselines; reproducibility.
- **Deliverables**: evaluation harness, result tables/plots, experiment records, how-to-reproduce guide, trained model loadable in visual mode.
- **Dependencies**: Phase 6.
- **Acceptance**: results reported with variability across seeds; limitations stated honestly, including if the agent does not beat baselines.
- **Testing**: evaluation determinism test; re-run reproduces recorded numbers within documented tolerance.

## Phase 8 — Multiple independent PPO agents (complete)
- **Objectives**: multi-intersection network; one independent PPO agent per intersection.
- **Deliverables**: multi-intersection scenario, multi-agent environment wrapper, training/evaluation updates.
- **Dependencies**: Phase 7; interface supports multiple intersections.
- **Acceptance**: runs and trains; compared to baselines and to single-agent results under identical scenarios.
- **Testing**: multi-agent env contract tests; integration tests; regression of single-intersection results.

## Phase 9 — MAPPO and multi-agent coordination (complete)
- **Objectives**: centralised-critic/decentralised-actor training; study coordination.
- **Deliverables**: MAPPO implementation, ablation versus independent PPO, documentation of observability assumptions.
- **Dependencies**: Phase 8.
- **Acceptance**: fair comparison with Phase 8 using identical scenarios and seeds; findings documented.
- **Testing**: unit tests of centralised critic inputs; reproducibility checks.
- **Result**: spill-back coupling added (ADR-0014); MAPPO (CTDE) implemented; 3 training seeds each of independent PPO and MAPPO, 324 evaluation episodes. MAPPO is not consistently better than independent PPO and neither beats the single-agent policy reused unchanged. Details and negative results: [MAPPO.md](../architecture/MAPPO.md).

## Phase 10 — Advanced extensions (complete)
- **Objectives**: pursue selected extensions: GNNs, traffic forecasting, emergency-vehicle coordination.
- **Deliverables**: chosen extension(s) with ADR, experiments, documentation. Scope chosen with the owner at the time.
- **Dependencies**: Phase 9 (or Phase 7 for forecasting).
- **Acceptance**: each extension compared to the prior best method; negative results recorded.
- **Testing**: per-extension unit tests; resource budget check.
- **Result**: two extensions chosen from the Phase 9 findings (ADR-0015): gentler MAPPO fine-tuning and an unseen-demand test. GNNs, forecasting and emergency vehicles were considered and not built. Results: [PHASE10_EXTENSIONS.md](../architecture/PHASE10_EXTENSIONS.md).

## Phases 11-15 — Connected city, visuals and four agents (complete)
- **Phase 11, audit and design**: [UPGRADE_PLAN.md](../architecture/UPGRADE_PLAN.md), ADRs 0016-0019.
- **Phase 12, visuals**: procedural city and vehicles, day/sunset/night, High and Balanced graphics ([VISUALS.md](../architecture/VISUALS.md), ADR-0017).
- **Phase 13, cameras and HUD**: free flight, follow mode, live metrics, map, speed/pause/density controls (ADR-0018).
- **Phase 14, connected networks and startup screen**: one simulation with real roads between junctions; single, corridor, 2 x 2 grid and custom networks ([CITY_NETWORK.md](../architecture/CITY_NETWORK.md), ADR-0016).
- **Phase 15, four agents**: 3 runs each of independent PPO and MAPPO, 594 evaluation episodes. MAPPO beat independent PPO in 9 of 11 scenarios; neither beat the reused single-junction policy ([FOUR_AGENTS.md](../architecture/FOUR_AGENTS.md), ADR-0019). *The MAPPO advantage did not repeat in Phase 16.*

## Phase 16 — Research validation and finalisation (complete)
- **Audit** of the engine fix found by the Phase 15 evaluation ([ENGINE_FIX_AUDIT.md](../architecture/ENGINE_FIX_AUDIT.md)).
- **Replication**: test plan committed first ([VALIDATION_PROTOCOL.md](../architecture/VALIDATION_PROTOCOL.md)); three new training runs per algorithm on the corrected engine; 1870 evaluation episodes, 0 collisions.
- **Result**: MAPPO is not shown to beat independent PPO; all 12 four-agent runs score below the policy they started from with greedy actions (mostly not with sampled ones); the reused single-junction policy has the same score as actuated control over its three seeds.
- **Deliverables**: [research report](../report/RESEARCH_REPORT.md), [project summary](../PROJECT_SUMMARY.md), resumable training, launch-combination tests, pinned package versions.
- No further phase is planned. Ideas are listed in section 11 of the report.
