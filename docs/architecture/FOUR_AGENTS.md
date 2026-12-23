# Four agents on the connected 2 x 2 grid (Phase 15)

> **Updated by Phase 16.** This page is kept as the record of the first experiment. Its finding 2 (MAPPO beats independent PPO) did **not** repeat with new training seeds and is withdrawn; finding 1 holds only for training seed 1 of the reused policy. Current results: [research report](../report/RESEARCH_REPORT.md).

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
594 episodes, 0 collisions. Return is the training objective (higher is better, 0 is perfect). IPPO and MAPPO are means over their 3 training runs.

| Return by scenario | Fixed-time | Actuated | Zero-shot | IPPO | MAPPO |
|---|---|---|---|---|---|
| light | -580 | **-239** | -337 | -378 | -384 |
| medium | -2327 | -1926 | **-1252** | -1580 | -1440 |
| heavy | -7408 | -6067 | **-5779** | -8008 | -7024 |
| north-south dominant | -4679 | -2532 | **-1641** | -2431 | -1818 |
| rush | -2621 | -1964 | **-1580** | -2104 | -1933 |
| hotspot north-west | -5056 | -3927 | -4724 | -3946 | **-3622** |
| east-west tide | -4494 | -2918 | **-2596** | -3900 | -2900 |
| pulse surge (held out) | -1713 | -1184 | **-990** | -1165 | -1039 |
| many left turns (held out) | -8337 | **-4929** | -5460 | -6231 | -5607 |
| hotspot south-east (held out) | -5050 | -4325 | **-3688** | -4190 | -3898 |
| diagonal crossing (held out) | -4149 | -3066 | -2655 | -3251 | **-2653** |

| Mean of the 7 trained-on / 4 held-out scenarios | Fixed-time | Actuated | Zero-shot | IPPO | MAPPO |
|---|---|---|---|---|---|
| Average travel time (s) | 150 / 167 | 139 / 156 | **130 / 145** | 146 / 162 | 140 / 151 |
| Average waiting time (s) | 85 / 102 | 79 / 96 | **59 / 72** | 74 / 89 | 68 / 79 |
| Throughput (vehicles/h) | 2020 / 1904 | **2163 / 2077** | 2141 / 2038 | 2044 / 1952 | 2114 / 2002 |
| Average queue (vehicles) | 61 / 66 | 60 / 65 | **52 / 59** | 70 / 74 | 61 / 64 |
| Unserved vehicles | 209 / 266 | **141 / 176** | 153 / 199 | 202 / 228 | 165 / 204 |

Number of scenarios (of 11) in which the paired 95% interval excludes 0, better/worse for the first named:

| Comparison | Return | Travel time | Waiting | Throughput | Unserved | Queue |
|---|---|---|---|---|---|---|
| MAPPO vs IPPO | 9/0 | 8/0 | 9/0 | 8/0 | 8/0 | 9/0 |
| MAPPO vs zero-shot | 1/5 | 0/7 | 0/11 | 1/5 | 1/5 | 0/8 |
| IPPO vs zero-shot | 1/10 | 0/11 | 0/11 | 0/8 | 1/9 | 0/11 |
| MAPPO vs actuated | 5/3 | 4/3 | 9/1 | 1/5 | 1/5 | 4/4 |
| IPPO vs actuated | 1/4 | 1/4 | 7/2 | 0/7 | 0/8 | 1/7 |
| Zero-shot vs actuated | 6/3 | 6/1 | 10/1 | 2/4 | 2/3 | 6/1 |

## Findings
1. **Training four agents did not beat reusing the single-junction policy.** Zero-shot has the better return in 10 of 11 scenarios against IPPO and in 5 against MAPPO (5 more are not distinguishable). The exception is the north-west hotspot, where both trained groups are clearly better: there the junctions have different jobs, and a policy adapted to its own junction helps.
2. **MAPPO beats independent PPO here**: better return in 9 of 11 scenarios, worse in none, and each of its three runs has a better mean return (-2710, -2987, -3117) than each IPPO run (-3228, -3290, -3623). This differs from Phases 9-10 (no consistent advantage), which used another road model and budget. Three runs per group are still few: this ordering has a 1 in 20 probability by chance alone. The intervals above cover the evaluation seeds, not the choice of training seed.
3. **What makes MAPPO better is not separated.** It differs from IPPO in the shared critic *and* in the half-team reward.
4. **No controller wins everything.** Zero-shot waits and queues least; actuated control serves slightly more vehicles overall and wins on light demand and on many left turns.
5. **The four agents are different policies.** On 1444 identical observations, two agents of the same run choose a different action in 20-25% of cases (minimum 15% for any pair), and each differs from its starting policy in 7-28%.
6. **Training did not clearly improve the training return** (first 10 against last 10 updates: better in 4 runs, worse in 2, all small against the noise of random scenarios). The evaluation shows a loss compared with the starting point, so the fine-tuning mostly drifted. A larger budget, a lower learning rate or keeping the best checkpoint by validation demand are the obvious next tests; none was tried here.

## A bug found by the evaluation
The first evaluation reported 1 collision. A bus is longer than the right-turn path, and once its front was on the next road, a vehicle behind it that went straight did not see its tail. The engine was fixed with a regression test (`test_city.gd`) and all 594 episodes were run again; the numbers above are from that second run. The first is kept in `eval_before_fix/` and leads to the same conclusions. **The agents were trained before the fix** (0 collisions in training); they were not retrained.

## Limits
- 3 training seeds per algorithm, 6 evaluation seeds, one network, one training budget, no hyper-parameter search for the grid.
- Travel and waiting time count only vehicles that left the city, so read them together with unserved vehicles.
- Simulation only; nothing here says how a controller would do on real streets.

## In the app
The startup screen offers `Shared PPO` (zero-shot), `Independent PPO` and `MAPPO`. The runs shown are `ippo_s3` and `mappo_s3`, chosen by the best training return over the last 10 updates, before looking at evaluation results. On the evaluation `mappo_s3` is the weakest of the three MAPPO runs, which is what an honest selection rule can give.

## Reproduce
From the repository root, with `PYTHONPATH=python` and `METROPO_GODOT` set. The warm start is git-ignored; retrain it as described in [REPRODUCE.md](../REPRODUCE.md).
```
bash experiments/phase15-four-agents/train_all.sh       # 6 runs, one at a time, about 40 min each
python -m metropo.evaluate_city --agents ippo_s1=experiments/phase15-four-agents/ippo_s1 ... mappo_s3=experiments/phase15-four-agents/mappo_s3 --zero-shot experiments/phase6-ppo/run4/last.pt --seeds 6 --out experiments/phase15-four-agents/eval     # about 50 min
python experiments/phase15-four-agents/analyse.py
python -m metropo.export_policy --run experiments/phase15-four-agents/mappo_s3 --out-dir experiments/policies/grid2x2_mappo
```
