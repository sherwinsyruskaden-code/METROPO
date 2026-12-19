# METROPO

> **Status: Phase 0 — project initialisation.** No simulation, AI, or Godot project exists yet. This repository currently contains planning documents and the directory skeleton only.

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
| Simulation + visualisation | Godot 4 | Planned (Phase 1) |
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

0. Project initialisation (current)
1. Godot project setup and 3D environment foundation
2. Single-intersection simulation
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

## Repository layout

```
godot/         Godot project (scenes, scripts, assets, project docs)
ai/            Python: environment, agents, networks, training, evaluation
interfaces/    Simulation <-> AI interface specification
tests/         simulation, ai, integration
experiments/   Experiment records (configs + summaries, not heavy artifacts)
configs/       Shared configuration files
docs/          architecture, requirements, decisions (ADRs), roadmap
```

## Documentation index

- [SRS](docs/requirements/SRS.md) · [System architecture](docs/architecture/SYSTEM_ARCHITECTURE.md) · [Agent strategy](docs/architecture/AGENT_STRATEGY.md) · [ADRs](docs/decisions/README.md) · [Roadmap](docs/roadmap/DEVELOPMENT_ROADMAP.md) · [Interface requirements](interfaces/README.md)
