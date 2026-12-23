# METROPO: project summary

**A 3D traffic simulator built from scratch, with reinforcement-learning agents that control its traffic lights.**
Individual project. Godot 4 (GDScript), Python, PyTorch, NumPy, pytest. Code and full [research report](report/RESEARCH_REPORT.md) in this repository.

## The question
Do four traffic lights that learn together control traffic better than one trained policy copied to all four?

## What I built
- **Traffic engine**: every vehicle is simulated with the Intelligent Driver Model; junctions prevent conflicting movements; queues spill back between junctions. It is deterministic and runs without graphics for training.
- **3D application**: connected city networks with day and night, several cameras, live metrics and six interchangeable signal controllers.
- **Learning backend**: PPO, independent PPO and MAPPO written in PyTorch without an RL library; six simulations in parallel on a laptop CPU; training can be interrupted and resumed with bit-identical results.
- **Evaluation**: 15 trained runs and 2 standard controllers, 11 traffic scenarios (4 never seen in training), 10 traffic seeds, 1870 episodes, with a test plan committed before the runs.

## What I found
| Controller | Score: share of fixed-time's waiting removed | Average wait | Vehicles per hour |
|---|---|---|---|
| Fixed-time | 0 | 90 s | 1975 |
| Actuated (detectors) | 0.30 | 85 s | **2119** |
| One PPO policy, copied to all junctions | 0.30 | **62 s** | 2051 |
| Four independent PPO agents | 0.27 | 74 s | 2017 |
| Four MAPPO agents | 0.17 | 75 s | 1984 |

Means over all scenarios; learned controllers over three training runs each.

- **Training the four agents together did not help.** All 12 four-agent runs scored below the policy they started from. A follow-up check showed why one run failed badly: PPO trains a policy that acts with some randomness, and always taking its most likely action can be much worse.
- **My first conclusion was wrong, and I found out by repeating it.** Three MAPPO runs had beaten three independent PPO runs. With new seeds and statistics that count training runs instead of episodes, the advantage disappeared (difference -0.01 with six runs each, 95% interval -0.14 to +0.09).
- **The copied policy waits less, detector control serves more vehicles.** Neither is better on everything.

## What was hard
- **A one-in-594 bug.** One collision in one evaluation episode led to an engine error: drivers did not see the tail of a vehicle that had just turned off. I fixed it with a regression test, measured its effect (0.033% of driving decisions) and repeated all affected training runs anyway.
- **PPO that did not learn.** The first runs failed because the value loss crowded out the policy gradient under a shared clipping limit, and because free phase choice wasted time on switching. Separate clipping and a "keep or advance" action fixed it.
- **Honest statistics with few runs.** With three runs per group no permutation test can go below p = 0.10, so the plan said in advance what would count as evidence.

## Limits
Simulation only, one 2 x 2 network, three to six training runs per method, baselines not tuned.

## Talking points for an interview
1. Why does the engine have no graphics code, and what does that make possible?
2. Why is the training run, not the episode, the right unit for comparing algorithms?
3. What does a central critic see that an independent one does not, and why might it not help here?
4. Why can a policy look fine in training and fail in the test? (Random against most likely actions.)
5. How do you check that an interrupted training run continues exactly?
6. What would you do next? Choose checkpoints by testing the deterministic policy on validation traffic, then separate the critic from the reward with more runs.
