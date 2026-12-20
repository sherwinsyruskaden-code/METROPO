# Single-Agent PPO Training (Phase 6)

Decision record: [ADR-0012](../decisions/0012-own-ppo-in-pytorch.md). Environment: [RL_ENVIRONMENT.md](RL_ENVIRONMENT.md).

## Algorithm and settings
PPO-clip with GAE, separate actor and critic MLPs (28-64-64-6 and 28-64-64-1, tanh), Adam, orthogonal init. Config: `configs/training/ppo_default.json` (lr 7e-4, gamma 0.99, lambda 0.95, clip 0.2, entropy 0.01, 8 epochs, minibatch 180, 2 episodes = 720 decisions per update, 300 updates = 216,000 decisions, `reward_scale` 0.1). Training scenarios: all five, one random scenario and seed per episode. One process, CPU, 2 torch threads.

## Reproduce
```powershell
.venv\Scripts\python -m pip install --index-url https://download.pytorch.org/whl/cpu torch   # CPU wheel, once
$env:METROPO_GODOT = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
cd python
..\.venv\Scripts\python -m metropo.train --config ..\configs\training\ppo_default.json --out ..\experiments\phase6-ppo\run4
..\.venv\Scripts\python -m metropo.evaluate --checkpoint ..\experiments\phase6-ppo\run4\last.pt --seeds 5 --out ..\experiments\phase6-ppo\eval_run4
```
Training took 4026 s (67 min, about 54 decisions/s) on a Ryzen 7 7840HS with other apps open. Checkpoints are git-ignored; `progress.csv` per run is committed.

## What went wrong first (kept as records in `experiments/phase6-ppo/run1..3`)
| Run | Change | Outcome |
|---|---|---|
| run1 | absolute phase actions, one gradient clip over both networks, raw reward | 43 updates, no learning (entropy stayed 1.79 = uniform) |
| run2 | per-network gradient clipping, `reward_scale` 0.1, lr 5e-4, 8 epochs | entropy fell, but greedy policy far worse than baselines after 40 updates |
| run3 | relative actions (keep / next / ...), initial bias towards keep | medium demand clearly better than run2, still behind baselines after 40 updates |
| run4 | lr 7e-4, 300 updates | beats both baselines on 4 of 5 scenarios (below) |

Lessons: (1) the value-loss gradient was shrinking the policy gradient under a shared clip; (2) with free phase choice, exploration constantly changes phases and wastes clearance time, while the keep/next parametrisation makes "when to end this green" the learning problem; (3) mean return across mixed scenarios is a poor progress signal (scenario difficulty dominates), so comparisons must be per scenario.

## Result (5 seeds 1000-1004 per scenario, greedy policy, 1800 s episodes)
Return = environment reward summed over the episode (higher, i.e. closer to 0, is better). Travel time counts only vehicles that finished; "unserved" counts vehicles still waiting at the end.

| Scenario | Controller | Return | Travel s | Throughput vph | Mean queue | Unserved |
|---|---|---|---|---|---|---|
| heavy_balanced | actuated | -2879 | 101.9 | 1521 | 33.6 | 143.6 |
| heavy_balanced | fixed_time | -2971 | 95.4 | 1457 | 29.0 | 158.4 |
| heavy_balanced | **ppo** | **-2572** | 87.2 | 1561 | 26.7 | 154.6 |
| light_balanced | actuated | **-80** | 31.4 | 599 | 2.2 | 4.8 |
| light_balanced | fixed_time | -184 | 49.8 | 593 | 5.1 | 8.2 |
| light_balanced | ppo | -89 | 33.9 | 595 | 2.5 | 6.2 |
| medium_balanced | actuated | -692 | 75.5 | 1138 | 17.6 | 34.4 |
| medium_balanced | fixed_time | -986 | 83.6 | 1116 | 19.1 | 46.8 |
| medium_balanced | **ppo** | **-319** | 49.0 | 1150 | 8.7 | 22.4 |
| ns_dominant | actuated | -1031 | 71.6 | 1205 | 16.5 | 53.4 |
| ns_dominant | fixed_time | -1848 | 81.0 | 1092 | 17.5 | 102.4 |
| ns_dominant | **ppo** | **-378** | 49.8 | 1265 | 9.2 | 23.2 |
| rush_profile | actuated | -777 | 79.2 | 987 | 15.4 | 7.8 |
| rush_profile | fixed_time | -945 | 82.3 | 940 | 15.6 | 21.2 |
| rush_profile | **ppo** | **-496** | 64.2 | 986 | 10.6 | 7.0 |

All episodes: 0 collisions. Raw: `experiments/phase6-ppo/eval_run4/`.

## Caveats (be honest)
- Only 5 seeds and one training run (one training seed): differences are indicative, not statistically tested. Phase 7 adds more seeds, confidence intervals and several training seeds.
- On light demand the actuated controller is as good or slightly better; PPO's advantage is on medium, skewed and ramping demand.
- Baselines use textbook parameters and the actuated controller decides every step, while PPO decides every 5 s with 6 s minimum green; parameters were not tuned for either side.
- The checkpoint is the last update, not a selected best (selection on noisy mixed-scenario returns would be unreliable).
- The reward counts halted vehicles; a policy could in principle exploit that metric. Throughput and unserved vehicles move in the same direction here, so no exploitation is visible.
