# Validation protocol (Phase 16)

Fixed and committed **before** the first validation run started. Deviations, if any, are listed at the end.

## Purpose
Phase 15 suggested that (1) MAPPO beats independent PPO (IPPO) on the 2 x 2 grid and (2) neither beats the single-junction policy reused four times. It used an engine with a small bug during training ([audit](ENGINE_FIX_AUDIT.md)), 3 training seeds, and one seed of the reused policy. This stage tests both claims again as an independent replication.

## Runs
| Item | Value |
|---|---|
| Engine | commit `0f0375c` or later; the engine hash is stored with every run (`provenance.json`) |
| New training | IPPO and MAPPO, training seeds **4, 5, 6** (never used before), one run at a time |
| Settings | `configs/training/grid_ippo.json`, `grid_mappo.json`, unchanged from Phase 15 (50 updates x 6 episodes) |
| Starting point | single-agent PPO seed 1, as in Phase 15 |
| Checkpoint used | the last one; no selection |
| Baselines | fixed-time, actuated, single-agent PPO reused at every junction (training seeds 1, 2, 3) |
| Phase 15 agents | seeds 1-3, kept unchanged and evaluated again as "old engine" runs |
| Demand | the 7 training scenarios and the 4 held-out scenarios of Phase 15 |
| Evaluation seeds | **2000-2009** (never used before), the same for every controller, greedy actions |

## Measures
Average travel time, average waiting time (stopped seconds per vehicle that left), throughput, average queue, unserved vehicles, collisions, and return.

**Primary measure:** the *score* = 1 - return / (mean fixed-time return of the same scenario), averaged over the 11 scenarios. It is the share of fixed-time's waiting that a controller removes (0 = like fixed-time, 1 = no waiting) and gives light and heavy scenarios equal weight.

## Hypotheses
- **H1:** MAPPO has a higher score than IPPO (new runs, seeds 4-6).
- **H2:** four-agent training (each algorithm separately) changes the score compared with its own starting point, single-agent PPO seed 1.
- **H3:** the reused single-agent PPO *as a method* (mean of its 3 seeds) differs from each four-agent method.

## Statistics
- The training run is the unit of replication for claims about an algorithm. Evaluation episodes only make each run's estimate more precise.
- 95% intervals of score differences: bootstrap that resamples training seeds and evaluation seeds independently (10 000 draws, fixed random seed). With 3 runs per group these intervals tend to be too narrow; an exact permutation test over runs is reported next to them. With 3 against 3 runs its smallest possible two-sided p-value is 0.10, so **3 runs alone cannot reach p < 0.05**. The pooled comparison (old and new runs, 6 against 6) is reported as secondary evidence.
- Per scenario: paired differences over evaluation seeds with 95% bootstrap intervals; p-values from an exact sign-flip test with Holm correction over the 11 scenarios. These describe *these* trained runs, not the algorithm.
- A claim is called "supported" only if the new runs alone agree in direction, the interval excludes 0 and the pooled permutation test gives p < 0.05. Otherwise it is "not established".

## Deviations
1. **H2, permutation test.** The rule for a "supported" claim asks for a pooled permutation test. For H2 there is only one starting policy, so no such test exists (an oversight in the rule). H2 is reported with the two conditions that can be checked.
2. **Extra analysis.** After the results were known, part of the evaluation was repeated with sampled instead of greedy actions (`sampled_actions.py`), to examine one weak training run. It is marked as exploratory in the report (section 7.7). It changes no verdict, but it qualifies H2: most of the loss against the starting policy appears only with greedy actions.

The evaluation was paused once after 1560 episodes and continued; finished episodes were not run again. Nothing else changed: no run was dropped or repeated, and hypotheses, measures and test traffic are as fixed above.
