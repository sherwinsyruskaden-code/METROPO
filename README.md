# METROPO

**A 3D city traffic simulator built from scratch, with reinforcement-learning agents that control its traffic lights.**

![METROPO: a connected 2 x 2 grid of signalised junctions by day](docs/images/day_overview.jpg)

METROPO has two halves. A custom traffic engine and 3D city in **Godot 4** simulates every vehicle individually, from car following to queues that spill back into the previous junction. A **Python / PyTorch** backend trains signal controllers with PPO, independent PPO and MAPPO, all implemented in this repository, and compares them with standard fixed-time and actuated control.

The question behind it: **do four traffic lights that learn together control traffic better than one trained policy copied to all four?**

**The answer so far: no.** In 1870 test episodes on a 2 x 2 grid, training four agents together did not beat reusing one policy, and MAPPO was not shown to be better than independent PPO.

![Score of every training run](docs/report/figures/score_per_run.svg)

- All 12 four-agent training runs scored *below* the policy they started from when tested with the most likely action, as planned. With actions drawn at random, as during training, most of that gap disappeared in a small extra check, but there was still no gain.
- An earlier experiment here had suggested that MAPPO wins. It did not repeat with new training seeds, so that conclusion is withdrawn.
- One copied PPO policy waits least (62 s on average, actuated control 85 s, fixed-time 90 s); actuated control serves the most vehicles. Their combined scores are level.
- Runs of the same algorithm differ more than the algorithms do, which is why this project compares training runs, not single results.

| Controller | Score | Average wait | Vehicles per hour |
|---|---|---|---|
| Fixed-time | 0 | 90 s | 1975 |
| Actuated | 0.30 | 85 s | **2119** |
| One PPO policy, copied | 0.30 | **62 s** | 2051 |
| Independent PPO | 0.27 | 74 s | 2017 |
| MAPPO | 0.17 | 75 s | 1984 |

The score is the share of fixed-time's waiting that a controller removes; learned controllers are averages of three training runs. Method, statistics and negative results: **[research report](docs/report/RESEARCH_REPORT.md)**. Short version: **[project summary](docs/PROJECT_SUMMARY.md)**.

**Status:** complete (phases 0 to 16). No further development is planned.

## Features
- **Traffic engine**: Intelligent Driver Model car following, nine vehicle types from scooter to bus, junctions that vehicles must claim before entering, spill-back between junctions, an independent collision check. Fixed 0.1 s steps; the same seed gives the same result.
- **Connected networks**: a single junction, a three-junction corridor, a 2 x 2 grid, or a custom grid.
- **Six signal controllers**: manual, fixed-time, actuated, one shared PPO policy, independent PPO and MAPPO.
- **3D application**: day, sunset and night, six camera modes including following any vehicle, live metrics and minimap.
- **Headless training**: the engine runs without a window, several simulations side by side, on a laptop CPU. Four-agent training can be interrupted and continues with bit-identical results.
- **Careful evaluation**: test plan committed before the experiment, unseen traffic, repeated training runs, confidence intervals and significance tests.

| | |
|---|---|
| ![Junction by day](docs/images/day_intersection.jpg) | ![Junction at sunset](docs/images/sunset_intersection.jpg) |
| ![Street at night](docs/images/night_street.jpg) | ![Start screen](docs/images/app_start.jpg) |

## Architecture
```mermaid
flowchart LR
  subgraph Godot["Godot 4.8 (GDScript)"]
    N[Road network files] --> E[Traffic engine<br/>0.1 s steps, no graphics code]
    B[Fixed-time and actuated<br/>controllers] --> E
    E --> V[3D city, cameras, HUD]
  end
  subgraph Python["Python 3.11, PyTorch on CPU"]
    R[Parallel rollouts<br/>6 headless workers] --> T[PPO, independent PPO, MAPPO]
    T --> A[Evaluation and statistics]
  end
  E <-->|"observations, actions<br/>JSON over local TCP"| R
  T -->|exported policies| P[policy files] --> V
```
The 3D application and the training use the same engine. The two halves meet only through a written [protocol](interfaces/README.md). More: [system architecture](docs/architecture/SYSTEM_ARCHITECTURE.md) and [design decisions](docs/decisions/README.md).

| Part | Technology |
|---|---|
| Simulation and 3D view | Godot 4.8 (standard build, Forward+), GDScript |
| Learning | Python 3.11, PyTorch (CPU), NumPy; own PPO and MAPPO |
| Tests | headless Godot suites, pytest, ruff |

## Launch the simulation
1. Download the **standard** Godot 4.8 build (not .NET) from [godotengine.org](https://godotengine.org/download). It needs no installer.
2. Import `godot/project.godot` in Godot and press **F5**, or run `Godot_v4.8-stable_win64.exe --path godot`.
3. Choose network, controller, traffic and seed on the start screen.

The manual, fixed-time and actuated controllers work immediately. The learned controllers need trained policy files, which are not stored in the repository; the start screen shows the command that creates each one.

| Key | Action | Key | Action |
|---|---|---|---|
| `1` `2` `3` `4` | overview, junction, street, top view | `K` | pause |
| `F` | free flight: `W` `A` `S` `D`, `Space` up, `Left Ctrl` down (fast), `Shift` faster | `[` `]` | simulation speed |
| click a vehicle | follow it; `,` `.` for its neighbours | `-` `=` | less or more traffic |
| `Tab` | next junction | `C` | next controller |
| `T` | time of day | `P` | next phase (manual control) |
| `H` | hide the display | `R` | restart |
| `F1` | show all keys | `Esc` | back to the start screen |

## Train and evaluate
```powershell
python -m venv .venv
.venv\Scripts\python -m pip install -r python/requirements-lock.txt --extra-index-url https://download.pytorch.org/whl/cpu
$env:METROPO_GODOT = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
$env:PYTHONPATH = "python"
```
In a fresh copy, train one junction (about an hour), then four agents that start from it (about 40 minutes per run). The first command replaces an existing `run4` agent.
```powershell
.venv\Scripts\python -m metropo.train --config configs/training/ppo_default.json --seed 1 --out experiments/phase6-ppo/run4
.venv\Scripts\python -m metropo.train_city --config configs/training/grid_mappo.json --seed 1 --out experiments/my-mappo
```
Compare them with the baselines:
```powershell
.venv\Scripts\python -m metropo.evaluate_city --shared shared=experiments/phase6-ppo/run4/last.pt --agents mappo_s1=experiments/my-mappo --out experiments/my-eval
```

## Reproduce the results
[REPRODUCE.md](docs/REPRODUCE.md) lists the command behind every published number. The committed episode data is enough to regenerate all tables and figures of the report without training:
```powershell
.venv\Scripts\python experiments/phase16-validation/analyse.py
.venv\Scripts\python experiments/phase16-validation/figures.py
```
Tests:
```powershell
powershell -NoProfile -File godot/tests/run_headless_checks.ps1
cd python; ..\.venv\Scripts\python -m pytest
```

## Repository layout
```
godot/         traffic engine, 3D application, Godot tests and tools
python/        package `metropo`: environment, PPO and MAPPO, training, evaluation, statistics
interfaces/    protocol between the two
configs/       networks, traffic scenarios, controllers, training settings
experiments/   settings, training curves and results of every experiment
tests/         Python tests
docs/          report, architecture, decisions, roadmap
```

## Limitations
- Simulation only: no overtaking, pedestrians or driver errors, and no comparison with real traffic.
- One 2 x 2 network and few training runs (three new ones per method, six in total), so only large differences between methods can be detected.
- Fixed-time and actuated control use textbook settings that were not tuned.
- MAPPO differs from independent PPO in both critic and reward; the experiment cannot separate the two.
- Trained checkpoints are not in the repository. Tested on Windows 11 only.

## Documentation
**New here? Start with the [project overview](docs/final-handover/PROJECT_OVERVIEW.md)**, which explains the project from the beginning, without assuming knowledge of reinforcement learning.

| Handover guide | |
|---|---|
| [Architecture](docs/final-handover/SYSTEM_ARCHITECTURE_GUIDE.md) | parts, protocol, data flow |
| [Traffic simulation](docs/final-handover/TRAFFIC_SIMULATION_GUIDE.md) | car following, junctions, signals |
| [Reinforcement learning](docs/final-handover/REINFORCEMENT_LEARNING_GUIDE.md) | from neural networks to PPO and MAPPO |
| [Experiments](docs/final-handover/TRAINING_AND_EXPERIMENTS.md) and [findings](docs/final-handover/FINAL_RESULTS_AND_RESEARCH_FINDINGS.md) | every experiment, what can be concluded |
| [Development history](docs/final-handover/COMPLETE_DEVELOPMENT_HISTORY.md) | all phases, bugs, time |
| [Runbook](docs/final-handover/PROJECT_RUNBOOK.md) | install, run, train, evaluate, test, troubleshoot |
| [Interview preparation](docs/final-handover/TECHNICAL_INTERVIEW_PREPARATION.md) | questions and answers |
| [Completion report](docs/final-handover/PROJECT_COMPLETION_REPORT.md) | final state and test results |

Reference:
- [Research report](docs/report/RESEARCH_REPORT.md) and [one-page project summary](docs/PROJECT_SUMMARY.md)
- Method: [traffic engine](docs/architecture/TRAFFIC_ENGINE.md), [RL environment](docs/architecture/RL_ENVIRONMENT.md), [single-agent training](docs/architecture/TRAINING.md), [four agents](docs/architecture/FOUR_AGENTS.md), [validation protocol](docs/architecture/VALIDATION_PROTOCOL.md), [engine-fix audit](docs/architecture/ENGINE_FIX_AUDIT.md)
- Application: [city networks](docs/architecture/CITY_NETWORK.md), [visuals](docs/architecture/VISUALS.md)
- Project: [requirements](docs/requirements/SRS.md), [roadmap](docs/roadmap/DEVELOPMENT_ROADMAP.md), [decisions](docs/decisions/README.md)

Developed on Windows 11 with a Ryzen 7 7840HS, an RTX 4060 Laptop GPU and 16 GB of memory.
