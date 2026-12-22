# Four agents on the connected 2 x 2 grid (Phase 15)

Decision record: [ADR-0019](../decisions/0019-four-agent-training.md). Network model: [CITY_NETWORK.md](CITY_NETWORK.md).

## Question
Does training four signal agents together on a truly connected network beat (a) classical controllers and (b) one single-junction policy reused four times? And does a centralised critic (MAPPO) beat independent learning (IPPO)?

## What each agent is
- **Four separate neural networks**, one per junction (I0-I3), each with its own weights and optimiser. They start from the same Phase 6 policy and are trained on their own junction's data.
- **Local observation:** 28 numbers about its own junction only (queues, waiting, current phase, ...). Action: one of 6 phase requests every 5 s.
- **IPPO** (independent PPO): each agent also has its own critic (the network that estimates future reward during training) and is rewarded only for its own junction.
- **MAPPO:** one shared critic sees all four observations (112 numbers) during training, and the reward is 0.5 x own + 0.5 x team average. When driving, its actors use local observations only, exactly like IPPO.
- **Zero-shot** is the control group: the Phase 6 policy copied to all four junctions, with no training on the grid. It is *not* four-agent learning; it shows what that learning adds.

## Setup (identical for both algorithms)
| Item | Value |
|---|---|
| Training | 50 updates x 6 episodes of 1800 s (300 episodes per run), seeds 1, 2, 3 per algorithm |
| Demand | 7 scenarios: light, medium, heavy, north-south dominant, rush, hotspot at the north-west, east-west tide |
| Learning rate | 1e-4 (the gentler value supported by Phase 10) |
| MAPPO only | critic learning rate 1e-3, first 4 updates train the critic alone |
| Evaluation | 9 controllers x 11 scenarios x 6 seeds = 594 episodes; 4 scenarios are held out from training |
| Selection | last checkpoint of every run; nothing was selected on evaluation results |

Configuration: `configs/training/grid_ippo.json`, `grid_mappo.json`. The analysis script was written before any evaluation result existed.

Resources: one training process with six headless Godot workers. Measured working set during training: about 75-80 MB per worker and 80 MB (780 MB committed) for Python.

## Results
Not available yet: training is running.
