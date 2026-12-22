# Phase 10: gentler fine-tuning and unseen demand

Why these two extensions and not others: [ADR-0015](../decisions/0015-phase10-extensions.md). Background: [MAPPO.md](MAPPO.md).

## Set-up
- **Gentler MAPPO** (`mappo_lowlr`): identical to Phase 9 MAPPO except actor learning rate 1e-4 instead of 3e-4. Training seeds 1-3, 100 updates each, 56-65 min per run.
- **Unseen demand**: `pulse_surge`, `ns_corridor_heavy`, `left_turn_heavy`, `east_lopsided` (`HELDOUT_SCENARIOS`, in no training config).
- 12 controllers, evaluation seeds 1000-1005, spill-back corridor. 288 episodes on unseen demand; 432 on the six training scenarios, of which 324 are the recorded Phase 9 episodes (one was re-run first and reproduced exactly). 0 collisions in all of them.

## Results: mean episode return (higher is better)
Learned groups are the mean of 3 training seeds. "Zero-shot" is the Phase 6 single-agent policy, unchanged, at all three intersections.

| Scenario | fixed-time | actuated | zero-shot | indep PPO | MAPPO | MAPPO low lr |
|---|---|---|---|---|---|---|
| *Unseen:* pulse_surge | -1617 | -1410 | -873 | -1689 | -1703 | **-846** |
| ns_corridor_heavy | -7244 | -5045 | **-3124** | -5343 | -6842 | -4124 |
| left_turn_heavy | -8659 | -6925 | **-6116** | -9383 | -9345 | -6410 |
| east_lopsided | -3395 | -1622 | -1758 | **-1045** | -3077 | -1369 |
| *Trained on:* light | -528 | -269 | **-241** | -310 | -296 | -252 |
| medium | -2389 | -1884 | **-887** | -2361 | -1767 | -1113 |
| heavy | -8943 | -7206 | **-6202** | -9346 | -10700 | -6549 |
| ns_dominant | -6356 | -4771 | **-3039** | -5477 | -4363 | -3387 |
| rush | -2643 | -2201 | -1588 | -2729 | -2783 | **-1579** |
| ew_corridor_heavy | -4671 | -3473 | -2282 | -3367 | -4460 | **-2234** |

Bold is the best mean, not a significance claim. All metrics, paired intervals and per-run values: `experiments/phase10-extensions/analysis.txt`.

## Findings
"Better/worse" means the paired 95% interval of the return excludes 0.
1. **The learning rate mattered more than the choice of algorithm.** Gentler MAPPO beats Phase 9 MAPPO in all 10 scenarios, and no run collapsed: on ew_corridor_heavy its three runs return -1690, -2255 and -2756, against -2240, -2112 and -9029 before. The Phase 9 failures were therefore at least partly a training-stability problem, not evidence against a centralised critic as such.
2. **It still does not beat reusing the single-agent policy.** Against zero-shot it is better on 1 scenario (east_lopsided), worse on 2 (medium, ns_corridor_heavy) and not distinguishable on 7. There is still no demonstrated coordination gain.
3. **The single-agent policy generalises, with one exception.** On unseen demand it beats actuated on 3 of 4 scenarios and fixed-time on all 4. On east_lopsided it does not beat actuated (-136, interval includes 0) and serves slightly fewer vehicles.
4. **Gentler MAPPO beats actuated on 9 of 10 scenarios** (light is a tie), including all four unseen ones. The gain is mostly in delay: throughput is within noise of actuated on 7 scenarios, higher on medium (+32 vph) and ew_corridor_heavy (+114 vph), and slightly lower on left_turn_heavy (-22 vph).
5. **Default-rate fine-tuning generalises badly.** Phase 9 MAPPO is worse than zero-shot on all four unseen scenarios and independent PPO on three. Independent PPO is, however, the best controller on east_lopsided, so it is not uniformly bad.
6. **Learned policies block links more on north-south demand.** On ns_corridor_heavy, actuated has 0 s of blocked exits, zero-shot 217 s, gentler MAPPO 812 s and Phase 9 MAPPO 1402 s.

## How far these conclusions go
- The gentler runs changed the policy much less (mean approximate KL per update 0.001 against 0.004). Matching zero-shot may partly mean staying close to it, so this does not prove that nothing can be learned here; a longer or lower-noise training run could still find a gain.
- Independent PPO was not re-run at the low rate, so nothing here compares the two algorithms at their best settings.
- The low rate was chosen after seeing Phase 9 results on the same six training scenarios and evaluation seeds. The four unseen scenarios are the cleaner test.
- 3 training seeds and 6 evaluation seeds; many comparisons without a multiplicity correction, so treat narrow single results as suggestive. One corridor layout, simulated traffic only, untuned textbook baselines.

## Reproduce
From the repository root in Git Bash, with `METROPO_GODOT` set. Needs the git-ignored Phase 6 run4 checkpoint and the Phase 9 checkpoints (retrain them first, see [REPRODUCE.md](../REPRODUCE.md)).
```
bash experiments/phase10-extensions/train_all.sh      # about 3 h
bash experiments/phase10-extensions/evaluate_all.sh   # about 2.5 h, can be interrupted and restarted
PYTHONPATH=python .venv/Scripts/python experiments/phase10-extensions/analyse.py
```
One seed-1 run was interrupted at update 23 and restarted; the repeated updates matched the first attempt exactly.
