# MAPPO and coordination on a coupled corridor (Phase 9)

Design rationale: [ADR-0014](../decisions/0014-spillback-and-mappo-design.md). Corridor model: [MULTI_INTERSECTION.md](MULTI_INTERSECTION.md).

## What was built
- **Stronger coupling (optional `corridor3_spill`).** Phase 8's corridor was weakly coupled (a fixed 25 s link). Now a link is *blocked* when the downstream entry has at least 5 waiting vehicles and released at 1. A blocked exit acts as a standing obstacle, so a queue at I1 stops I0 from discharging eastwards. Phase 3-8 behaviour is bit-identical when it is off (`tests/integration/test_corridor_reproduction.py` re-reproduces the recorded Phase 8 rows exactly). The coupling is real: averaged over the evaluation seeds, the baselines spend 105-355 s of blocked exit time per episode on medium demand and 1258-1615 s on heavy demand. Collisions found while building it (standing vehicles inside a junction that followers on a sibling connection could not see) were fixed in the engine; 0 collisions in all 324 evaluation episodes.
- **MAPPO (centralised training, decentralised execution).** Each intersection's actor sees only its own 28-float observation; one critic sees the joint 84-float observation and gives one value per agent. Separate optimisers and gradient clipping for actors and critic, per-agent GAE and advantage normalisation, PPO-clip. Training reward = 0.5 x own + 0.5 x team mean (fixed in advance, not tuned). Critic warm-up: 5 updates with frozen actors. Actors warm-start from the single-agent run4 policy, exactly like the independent agents. Execution needs no critic, so the exported policies are the same per-intersection actors as in Phase 8.
- **Fair comparison.** Independent PPO and MAPPO use the same environment (`corridor3_spill`), the same 6 training scenarios (including `ew_corridor_heavy`), budget (100 updates x 2 episodes), actor learning rate 3e-4, warm start and training seeds 1-3. Evaluation: 6 scenarios x 6 held-out seeds x 9 controllers = 324 episodes (`experiments/phase9-mappo/eval/`; `analyse.py` adds zero-shot comparisons and the exploitation check). Training takes 52-67 min per run on the dev laptop (CPU); evaluation took 1.8 h.

## Results (324 episodes, 0 collisions; means over 6 evaluation seeds)
Groups are the mean over 3 training seeds; the spread between training seeds is large (`seed_variance.json`).

| scenario | actuated | zero-shot | indep PPO | MAPPO |
|---|---|---|---|---|
| light | -269 | **-241** | -310 | -296 |
| medium | -1884 | **-887** | -2361 | -1767 |
| heavy | -7206 | **-6202** | -9346 | -10700 |
| ns_dominant | -4771 | **-3039** | -5477 | -4363 |
| rush | -2201 | **-1588** | -2729 | -2783 |
| ew_corridor_heavy | -3473 | -2282 | -3367 | -4460 |

(Episode return = the training objective, higher is better. Fixed-time is worse than actuated everywhere. Per-run and per-metric tables: `eval/summary.txt`, `eval/paired.txt`, `eval/analysis.txt`.)

## Findings
1. **MAPPO did not show superiority.** Against independent PPO (paired over evaluation seeds, training seeds averaged), MAPPO has a better return on medium (+594, interval excludes 0) and ns_dominant (+1115), but a worse return on heavy (-1354) and ew_corridor_heavy (-1093); light and rush are ties. It is not consistently better and with only 3 training seeds the group differences sit within the between-seed spread (e.g. indep return std on ew_corridor_heavy is 1382).
2. **The single-agent policy reused unchanged ("zero-shot") is the best controller** by return in all six scenarios, better than actuated with intervals excluding 0 in five (light is a tie), and better than both multi-agent methods everywhere (intervals exclude 0). Among the five controller groups it also has the highest throughput and the fewest unserved vehicles on every scenario except light (where all are within noise); individual MAPPO runs s1/s2 match it on medium. This repeats and strengthens the Phase 8 result: fine-tuning in the coupled corridor did not help.
3. **Mean travel time alone is misleading.** Except on light demand, MAPPO has a *lower* mean travel time than actuated by 12-24 s and independent PPO by 2-7 s, yet both serve fewer vehicles on most scenarios (e.g. heavy: -282 vph and +283 unserved for MAPPO vs actuated). Travel time is measured over vehicles that left the network, so a policy that lets a long queue build (those vehicles are not counted) looks fast. `mappo_s3` is the extreme case: lowest travel time of any run (50.8 s) but 759 vph and 450 unserved against 1070 vph and 180 for actuated.
4. **This is not reward exploitation in the strict sense**: the training return of those runs is *worse*, not better (mappo_s3 heavy return -15242 vs -7206 for actuated). The policy did not find a way to inflate its reward; the metric (travel time over exited vehicles) rewards it. Conclusion: judge by return, throughput and unserved together, never travel time alone.
5. **Training stability.** Training return (mean of first 10 vs last 10 updates; noisy because each episode draws a random scenario) did not improve: independent PPO -2426 to -3364, MAPPO s1/s2 about -1900 to -2700, MAPPO s3 -3678 to -2646. Seed variance is large for both (return std between training seeds, ew_corridor_heavy: 1382 independent). MAPPO s3 failed outright on four scenarios (low throughput, many unserved vehicles); MAPPO s1/s2 are comparable to the independent runs on throughput and better on travel time, but below zero-shot.
6. **Blocking varies widely by run.** Blocked exit time (the coupling signal) ranges from 325 s (independent s1) to 2335 s (independent s3), with zero-shot at 408 s, on ew_corridor_heavy, so a policy that is good locally can still keep shared links blocked. Full values are in `eval/summary.txt`.

## Likely reasons (not tested in Phase 9)
Fine-tuning from a good warm start with 200 noisy episodes and lr 3e-4 may mostly add drift (no model selection, last checkpoint used); the critic's extra information may not help because the coupling is still modest; the team-reward weight was fixed a priori. Phase 10 tested the first and the robustness of the winner: a 3x lower learning rate removed the collapses and beat these MAPPO runs everywhere, but still did not beat zero-shot overall ([PHASE10_EXTENSIONS.md](PHASE10_EXTENSIONS.md)).

## Limitations
3 training seeds per method (so between-seed uncertainty is only roughly estimated); 6 evaluation seeds; one corridor topology and one coupling model; MAPPO hyper-parameters not tuned (deliberately, to keep the comparison fair and not tuned toward a favourable result); no model selection by validation; last checkpoints used; the owner has not manually verified the visual views (see `docs/REPRODUCE.md`).

## Reproduce
From the repository root (`PYTHONPATH=python`, `METROPO_GODOT` set; run4 is git-ignored, retrain per `docs/REPRODUCE.md`):
```
bash experiments/phase9-mappo/train_all.sh        # 6 runs, one at a time, about 6 h
python -m metropo.evaluate_multi --env-config corridor3_spill --agents indep_s1=experiments/phase9-mappo/indep_s1 ... mappo_s3=experiments/phase9-mappo/mappo_s3 --zero-shot experiments/phase6-ppo/run4/last.pt --seeds 6 --out experiments/phase9-mappo/eval
python experiments/phase9-mappo/analyse.py
```
Checkpoints (`*.pt`) and logs are git-ignored; `progress.csv`, `config.json` and the eval tables are committed.
