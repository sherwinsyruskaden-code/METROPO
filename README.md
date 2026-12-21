# METROPO

> **Status: Phase 9 complete — MAPPO with a centralised critic on a spill-back-coupled corridor (`docs/architecture/MAPPO.md`). Honest result: MAPPO is not consistently better than independent PPO, and neither beats the single-agent policy reused unchanged; travel time alone is misleading because learned policies can serve fewer vehicles. Earlier: Phase 8 complete — three linked intersections with one independent PPO agent each (`docs/architecture/MULTI_INTERSECTION.md`); learned control beats both baselines on travel time, but fine-tuning the agents did not beat reusing the single-agent policy. Earlier: Phase 7 complete — evaluation and reproducibility.** 375-episode comparison of baselines and three independently trained PPO policies with bootstrap intervals (`docs/architecture/EVALUATION.md`); `docs/REPRODUCE.md` explains how to run everything; a trained policy can be exported and run in the app (key `C`). PPO is clearly better on medium, skewed and ramping demand, tied on light demand, and mixed under saturation; training seeds vary a lot. Next: Phase 10 (extensions).
>
> Earlier: Phase 6 — single-agent PPO. A small in-repo PPO (PyTorch, CPU) trained for 67 min beats the fixed-time and actuated baselines on 4 of 5 demand scenarios (5 seeds; see `docs/architecture/TRAINING.md`, including the failed first attempts). Rigorous multi-seed evaluation is Phase 7.
>
> Earlier: Phase 5 — RL environment and Godot-Python interface. `MetropoEnv` (Python, Gymnasium-style) drives the headless Godot simulation over a loopback JSON protocol (`interfaces/README.md`); see `docs/architecture/RL_ENVIRONMENT.md`. No learning agent yet (Phase 6).
>
> Earlier: Phase 4 — signal controllers and baselines. Fixed-time and vehicle-actuated controllers, five demand scenarios and a baseline runner (`docs/architecture/SIGNAL_CONTROL.md`); key `C` cycles controllers in the visual app. No AI yet.
>
> Earlier: Phase 3 — traffic movement and simulation engine. Vehicles (IDM car following, claim-based junction admission, seeded demand) run in a deterministic node-free engine, headless at ~500x real time and visualised in `godot/` (keys: P next phase, Space pause, [ ] speed). Details: `docs/architecture/TRAFFIC_ENGINE.md`.
>
> Earlier: Phase 2 — data-driven intersection network. A 3D four-way intersection built from a validated JSON road network (lanes, turning connections, static signal phases) with three switchable cameras exists in `godot/`. 

METROPO is a custom 3D urban traffic simulation and intelligent traffic-management platform. Its long-term aim is a visually convincing simulated city in which reinforcement-learning (RL) agents learn to control traffic signals, and eventually coordinate across multiple intersections.

## Objectives

1. Build a custom 3D traffic simulator (not SUMO) with realistic vehicle behaviour.
2. Provide a reproducible RL environment on top of it.
3. Establish classical signal-control baselines, then train a single PPO agent and compare it fairly against them.
4. Extend to multiple independent PPO agents, then MAPPO coordination.
5. Keep everything runnable on a 16 GB laptop alongside other applications.

## Technology stack (planned)

| Concern | Choice | Status |
|---|---|---|
| Simulation + visualisation | Godot 4.8 (standard build, Mobile renderer) | Foundation built (Phase 1) |
| AI backend / RL environment | Python | Planned (Phase 5) |
| Neural networks | PyTorch (CPU first) | Planned (Phase 6) |
| Algorithm | PPO, later MAPPO | Planned |
| Optional extensions | GNNs, traffic forecasting | Optional (Phase 10) |
| Version control | Git + GitHub | Active |

No dependencies are installed in Phase 0. Rationale for each choice is in [docs/decisions](docs/decisions/README.md).

## High-level architecture

```
Godot simulation  <->  Simulation interface  <->  Python AI backend  ->  RL agent
 (3D, traffic,         (to be specified,         (Gym-style env,         (PPO, later
  rendering)            not yet built)            training, eval)         MAPPO)
```

A modular monolith: one repository, clear module boundaries, no microservices. The traffic simulation must be able to run **headless** (no rendering) for training. Details: [SYSTEM_ARCHITECTURE.md](docs/architecture/SYSTEM_ARCHITECTURE.md).

## Planned phases

0. Project initialisation (done)
1. Godot project setup and 3D environment foundation (done)
2. Single-intersection simulation: data-driven network (done, in review)
3. Traffic movement and simulation engine
4. Traditional signal controllers and baselines
5. RL environment design
6. Single-agent PPO implementation and training
7. Evaluation and reproducibility
8. Multiple independent PPO agents
9. MAPPO and multi-agent coordination
10. Advanced extensions (GNNs, forecasting, emergency vehicles)

Full detail: [DEVELOPMENT_ROADMAP.md](docs/roadmap/DEVELOPMENT_ROADMAP.md).

## Requirements

Reference development machine: Windows 11, AMD Ryzen 7 7840HS, RTX 4060 Laptop (8 GB VRAM), 16 GB RAM, VS Code, Git. Software to be installed later, per phase: Godot 4.x, Python 3.11+ (exact versions fixed when adopted), PyTorch.

## Run the Godot project
1. Install the **standard** Godot 4.8-stable build (not .NET) from https://godotengine.org/download (portable; no installer).
2. Open Godot, *Import* `godot/project.godot`, press **F5**. Or run `Godot_v4.8-stable_win64.exe --path godot`.
3. Controls: `1` City Overview, `2` Intersection, `3` Inspection, `Tab` next view, `O` toggle lane/movement overlay, `Esc` quit.
4. Headless checks: `powershell -File godot/tests/run_headless_checks.ps1` (set `METROPO_GODOT` to the console exe if not in the default path).

Details and measured performance: [GODOT_FOUNDATION.md](docs/architecture/GODOT_FOUNDATION.md). The road network format and validation rules: [ROAD_NETWORK.md](docs/architecture/ROAD_NETWORK.md).

## Repository layout

```
godot/         Godot project (project.godot, scenes, scripts, assets, resources, tests)
ai/            Python: environment, agents, networks, training, evaluation
interfaces/    Simulation <-> AI interface specification
tests/         simulation, ai, integration
experiments/   Experiment records (configs + summaries, not heavy artifacts)
configs/       Shared configuration (road networks in configs/networks/)
docs/          architecture, requirements, decisions (ADRs), roadmap
```

## Documentation index

- [SRS](docs/requirements/SRS.md) · [System architecture](docs/architecture/SYSTEM_ARCHITECTURE.md) · [Godot foundation](docs/architecture/GODOT_FOUNDATION.md) · [Road network](docs/architecture/ROAD_NETWORK.md) · [Agent strategy](docs/architecture/AGENT_STRATEGY.md) · [ADRs](docs/decisions/README.md) · [Roadmap](docs/roadmap/DEVELOPMENT_ROADMAP.md) · [Interface requirements](interfaces/README.md)
