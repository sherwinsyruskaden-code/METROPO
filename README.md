# METROPO

> **Status: Phases 0-15 are complete.** A connected 3D city (single junction, three-junction corridor, 2 x 2 grid or a custom network) runs in a custom Godot traffic engine. Its signals are controlled by hand, by fixed-time or actuated control, or by trained PPO and MAPPO agents.
>
> **Main result:** one PPO policy trained on a single intersection and reused unchanged is the best learned controller, on the earlier corridor and on the 2 x 2 grid. On the grid it has a better return than actuated control in 6 of 11 demand scenarios and a worse one in 3, with less waiting but slightly fewer vehicles served. Four agents trained together did not beat it; among those, MAPPO beat independent PPO in 9 of 11 scenarios. Details: [four agents](docs/architecture/FOUR_AGENTS.md), [Phase 10](docs/architecture/PHASE10_EXTENSIONS.md), [MAPPO on the corridor](docs/architecture/MAPPO.md), [single-agent evaluation](docs/architecture/EVALUATION.md).
>
> How to run everything: [REPRODUCE.md](docs/REPRODUCE.md). The city and its graphics: [VISUALS.md](docs/architecture/VISUALS.md). All results are from simulation.

METROPO is a custom 3D urban traffic simulation and intelligent traffic-management platform. Its long-term aim is a visually convincing simulated city in which reinforcement-learning (RL) agents learn to control traffic signals, and eventually coordinate across multiple intersections.

## Objectives

1. Build a custom 3D traffic simulator (not SUMO) with realistic vehicle behaviour.
2. Provide a reproducible RL environment on top of it.
3. Establish classical signal-control baselines, then train a single PPO agent and compare it fairly against them.
4. Extend to multiple independent PPO agents, then MAPPO coordination.
5. Keep everything runnable on a 16 GB laptop alongside other applications.

## Technology stack

| Concern | Choice |
|---|---|
| Simulation + visualisation | Godot 4.8 (standard build, Forward+ renderer), GDScript |
| AI backend / RL environment | Python 3.11+, NumPy |
| Neural networks | PyTorch (CPU only) |
| Algorithms | PPO, independent PPO, MAPPO (all implemented in this repository) |
| Checks | pytest, ruff, headless Godot suites |

Rationale for each choice is in [docs/decisions](docs/decisions/README.md).

## High-level architecture

```
Godot simulation  <->  loopback TCP, JSON lines  <->  Python environment  ->  agents
 (3D view, traffic      (interfaces/README.md)        (reset/step, training,   (PPO,
  engine, controllers)                                 evaluation)              MAPPO)
```

A modular monolith: one repository, clear module boundaries, no microservices. The traffic simulation must be able to run **headless** (no rendering) for training. Details: [SYSTEM_ARCHITECTURE.md](docs/architecture/SYSTEM_ARCHITECTURE.md).

## Phases (all complete)

0. Project initialisation
1. Godot project setup and 3D environment foundation
2. Single-intersection simulation: data-driven network
3. Traffic movement and simulation engine
4. Traditional signal controllers and baselines
5. RL environment design
6. Single-agent PPO implementation and training
7. Evaluation and reproducibility
8. Multiple independent PPO agents
9. MAPPO and multi-agent coordination
10. Extensions: gentler MAPPO fine-tuning and an unseen-demand test (GNNs, forecasting and emergency vehicles were not built, see ADR-0015)
11. Audit and design of the upgrade
12. City and vehicle visuals
13. Cameras, live metrics and controls
14. Connected city networks and the startup screen
15. Four trained agents on the 2 x 2 grid

Full detail: [DEVELOPMENT_ROADMAP.md](docs/roadmap/DEVELOPMENT_ROADMAP.md).

## Requirements

Reference development machine: Windows 11, AMD Ryzen 7 7840HS, RTX 4060 Laptop (8 GB VRAM), 16 GB RAM, VS Code, Git. Software: Godot 4.8-stable, Python 3.11+, NumPy, PyTorch (CPU build).

## Run the Godot project
1. Install the **standard** Godot 4.8-stable build (not .NET) from https://godotengine.org/download (portable; no installer).
2. Open Godot, *Import* `godot/project.godot`, press **F5**. Or run `Godot_v4.8-stable_win64.exe --path godot`.
3. Controls: `1` City Overview, `2` Intersection, `3` Inspection, `Tab` next view, `O` toggle lane/movement overlay, `C` signal controller, `P` next phase, `Space` pause, `[` `]` speed, `Esc` quit.
4. Headless checks: `powershell -File godot/tests/run_headless_checks.ps1` (set `METROPO_GODOT` to the console exe if not in the default path).

Details and measured performance: [GODOT_FOUNDATION.md](docs/architecture/GODOT_FOUNDATION.md). The road network format and validation rules: [ROAD_NETWORK.md](docs/architecture/ROAD_NETWORK.md).

## Repository layout

```
godot/         Godot project (project.godot, scenes, scripts, assets, resources, tests)
python/        Python package `metropo`: environment, agents, training, evaluation
interfaces/    Simulation <-> AI interface specification
tests/         simulation, ai, integration
experiments/   Experiment records (configs + summaries, not heavy artifacts)
configs/       Shared configuration (road networks in configs/networks/)
docs/          architecture, requirements, decisions (ADRs), roadmap
```

## Documentation index

- [SRS](docs/requirements/SRS.md) · [System architecture](docs/architecture/SYSTEM_ARCHITECTURE.md) · [Godot foundation](docs/architecture/GODOT_FOUNDATION.md) · [Road network](docs/architecture/ROAD_NETWORK.md) · [Agent strategy](docs/architecture/AGENT_STRATEGY.md) · [ADRs](docs/decisions/README.md) · [Roadmap](docs/roadmap/DEVELOPMENT_ROADMAP.md) · [Interface requirements](interfaces/README.md)
