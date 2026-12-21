# Multiple intersections and independent PPO (Phase 8)

Design: ADR-0013. Code: `godot/scripts/rl/corridor_environment.gd`, `TrafficSim.inject_arrival` / `exit_events`, `python/metropo/env.py` (`MultiAgentEnv`), `train_multi.py`, `evaluate_multi.py`. Config: `configs/rl/corridor3.json`, `configs/training/ppo_corridor.json`.

## Model
Three intersections I0, I1, I2 in a west-east row, each a full single-intersection simulation, advanced in lock-step (0.1 s). Vehicles leaving through an east/west exit re-enter the neighbour 25 s later. Approaches fed by a link have no demand of their own; the other approaches follow the scenario. One agent per intersection: 28-float local observation, local reward, 5 s decisions, same action semantics as Phase 6. Collisions: 0 in every episode of every controller.

## Independent PPO
One `ActorCritic`, optimiser and rollout buffer per intersection, no parameter sharing, no shared information. Each agent was **initialised from the single-agent policy** (Phase 6 run4) and fine-tuned for 100 updates (2 episodes of 1800 s per update, lr 3e-4, random scenario per episode). Training took 2386 s (CPU, one process; about 24 s per update). Run record: `experiments/phase8-corridor/run1` (checkpoints git-ignored).

## Evaluation
5 scenarios x 8 unseen seeds (1000-1007) x 4 controllers = 160 episodes, 0 collisions. Values are network aggregates (travel time, throughput, queue = mean over intersections; unserved = sum; return = sum). Tables: `experiments/phase8-corridor/eval/` (`summary.txt`, `paired.txt`, per-episode CSV).

Summary (mean travel time per intersection, s / vehicles unserved):

| scenario | fixed-time | actuated | zero-shot single-agent policy | independent PPO |
|---|---|---|---|---|
| light | 48.8 / 19 | 32.9 / 23 | 32.9 / 20 | 32.7 / 19 |
| medium | 78.2 / 118 | 71.7 / 90 | 46.0 / 51 | 46.9 / 63 |
| heavy | 90.8 / 422 | 93.5 / 331 | 79.6 / 278 | 69.9 / 383 |
| ns_dominant | 82.1 / 358 | 82.8 / 251 | 65.6 / 130 | 59.1 / 161 |
| rush | 83.7 / 82 | 73.7 / 37 | 61.0 / 24 | 57.2 / 75 |

## Findings
(Phase 9 extends this on a spill-back-coupled corridor: [MAPPO.md](MAPPO.md).)
- Learned control clearly beats both baselines on travel time in every scenario except light (tie with actuated); paired 95% intervals exclude 0 (for example -24.8 s vs actuated on medium for the independent agents, -25.6 s for the unchanged single-agent policy).
- On vehicles unserved, independent agents beat actuated on medium and ns_dominant, but are worse than actuated on heavy and rush (about +52 and +38, intervals exclude 0), while the single-agent policy run unchanged is better there. They trade queue length against served vehicles, as in Phase 7.
- **Fine-tuning did not help.** The single-agent policy used unchanged at all three intersections ("zero-shot") has a return equal to or better than the fine-tuned independent agents everywhere; the difference is significant on heavy (-1878, interval excludes 0) and rush (-475). Likely reasons, not tested: the training reward is very noisy (random scenario per episode, 2 episodes per update), 100 updates at lr 3e-4 is a small, noisy step, and the last checkpoint was used without model selection.
- Reading: in this corridor the coupling is weak (fixed delay, no spill-back), so each intersection's best policy is close to the single-intersection one; independent learning gave no measurable gain over transferring it. Whether coordination matters needs a stronger coupling (Phase 9 studies it).

## Limitations
One training seed; 8 evaluation seeds per scenario; model-specific coupling (ADR-0013); aggregation counts through traffic once per intersection; no tuning of fine-tuning hyper-parameters; baselines are untuned textbook controllers.

## Reproduce
From the repository root (`PYTHONPATH=python`, `METROPO_GODOT` set, as in `docs/REPRODUCE.md`):
```powershell
.venv\Scripts\python -m metropo.train_multi --config configs\training\ppo_corridor.json --out experiments\phase8-corridor\run1
.venv\Scripts\python -m metropo.evaluate_multi --agents ppo_independent=experiments\phase8-corridor\run1 --zero-shot experiments\phase6-ppo\run4\last.pt --seeds 8 --out experiments\phase8-corridor\eval
```
The training needs the Phase 6 run4 checkpoint (`init_checkpoint`), which is git-ignored: retrain it first (see `docs/REPRODUCE.md`).

Correction (Phase 9): the original `eval/paired.txt` did not name the candidate in each row (the blocks appear in the order zero-shot, then independent, and the zero-shot-vs-reference rows come last); `paired.json` is unambiguous. Later evaluations (`evaluate_multi.py`) label every row.
