# METROPO: project overview

Start here. This folder explains the finished project to somebody who has never seen it, including the background needed to follow it. Every number was checked against the code or the committed experiment data on 2026-12-24.

## In one minute
METROPO is a 3D city traffic simulator with traffic lights that learn. It has two halves:

- a **traffic engine and 3D city** written in the Godot game engine, which moves every vehicle individually;
- a **learning backend** in Python and PyTorch, which trains neural networks to control the lights and compares them with ordinary signal control.

It was built to answer one question:

> Do four traffic lights that learn **together** control traffic better than **one** trained policy copied to all four?

**In this experiment they did not.** Training four agents together was not shown to beat copying one policy, and the more elaborate method, MAPPO, was not shown to beat the simpler one, independent PPO. The project also contains a result that was first believed and later withdrawn, because repeating the experiment did not confirm it. How that was found out is as much a part of the project as the simulator.

## Words you need
| Word | Meaning here |
|---|---|
| Simulation | A program that calculates, step by step, how traffic would move under fixed rules |
| Junction | Where two roads cross; each has its own traffic lights |
| Phase | A set of movements that have green together, for example "north and south, straight and right" |
| Controller | The rule that decides which phase is green next |
| Agent | A controller that learned its rule from experience |
| Policy | The learned rule itself: situation in, action out. Here it is a small neural network |
| Episode | One simulated half hour (1800 s) from empty roads to the end |
| Seed | The starting number of a random generator. The same seed gives the same "random" traffic, so a run can be repeated exactly and two controllers can face identical traffic |
| Headless | Running without a window or graphics |
| Baseline | An ordinary method that a new method must beat to be interesting |

## What was built
| Part | What it does | Explained in |
|---|---|---|
| Traffic engine | Car following, junction rules, queues, spill-back, collision check; 0.1 s steps; repeatable | [TRAFFIC_SIMULATION_GUIDE](TRAFFIC_SIMULATION_GUIDE.md) |
| Road networks | One junction, a row of three, a 2 x 2 grid, a custom grid | [TRAFFIC_SIMULATION_GUIDE](TRAFFIC_SIMULATION_GUIDE.md) |
| Six controllers | Manual, fixed-time, actuated, shared PPO, independent PPO, MAPPO | [REINFORCEMENT_LEARNING_GUIDE](REINFORCEMENT_LEARNING_GUIDE.md) |
| 3D application | City with day, sunset and night, six camera modes, live numbers, start screen | [VISUALS](../architecture/VISUALS.md) |
| Connection | A small protocol between Godot and Python | [SYSTEM_ARCHITECTURE_GUIDE](SYSTEM_ARCHITECTURE_GUIDE.md) |
| Learning | PPO, independent PPO and MAPPO written from the published ideas, no RL library | [REINFORCEMENT_LEARNING_GUIDE](REINFORCEMENT_LEARNING_GUIDE.md) |
| Experiments | 28 recorded training runs, every evaluation episode, a test plan fixed in advance | [TRAINING_AND_EXPERIMENTS](TRAINING_AND_EXPERIMENTS.md) |

## The result
| Controller | Score | Average wait | Vehicles per hour |
|---|---|---|---|
| Fixed-time | 0 | 90 s | 1975 |
| Actuated (reacts to detectors) | 0.30 | 85 s | **2119** |
| Shared PPO (one policy, copied) | 0.30 | **62 s** | 2051 |
| Independent PPO (four agents) | 0.27 | 74 s | 2017 |
| MAPPO (four agents, trained together) | 0.17 | 75 s | 1984 |

The score is the share of fixed-time's waiting that a controller removes. What these numbers do and do not prove: [FINAL_RESULTS_AND_RESEARCH_FINDINGS](FINAL_RESULTS_AND_RESEARCH_FINDINGS.md).

## Reading order
1. This page
2. [SYSTEM_ARCHITECTURE_GUIDE](SYSTEM_ARCHITECTURE_GUIDE.md): the parts and how they talk
3. [TRAFFIC_SIMULATION_GUIDE](TRAFFIC_SIMULATION_GUIDE.md): how traffic moves
4. [REINFORCEMENT_LEARNING_GUIDE](REINFORCEMENT_LEARNING_GUIDE.md): from "what is a neural network" to MAPPO
5. [TRAINING_AND_EXPERIMENTS](TRAINING_AND_EXPERIMENTS.md): every experiment
6. [FINAL_RESULTS_AND_RESEARCH_FINDINGS](FINAL_RESULTS_AND_RESEARCH_FINDINGS.md): what can be concluded
7. [COMPLETE_DEVELOPMENT_HISTORY](COMPLETE_DEVELOPMENT_HISTORY.md): how it came about, phase by phase, with time
8. [TECHNICAL_INTERVIEW_PREPARATION](TECHNICAL_INTERVIEW_PREPARATION.md): questions and answers
9. [PROJECT_RUNBOOK](PROJECT_RUNBOOK.md): how to run everything
10. [PROJECT_COMPLETION_REPORT](PROJECT_COMPLETION_REPORT.md): final state

The formal write-up is the [research report](../report/RESEARCH_REPORT.md); a one-page version is the [project summary](../PROJECT_SUMMARY.md).
