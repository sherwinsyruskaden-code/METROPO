# Final results and research findings

What METROPO found, what the numbers mean, and what must not be concluded. The formal version with all tests is the [research report](../report/RESEARCH_REPORT.md); all tables are in [tables.md](../../experiments/phase16-validation/results/tables.md). For this document the main table was recalculated from the 1870 raw episodes in `experiments/phase16-validation/eval/episodes.json`.

## 1. The main table
Averages over 11 traffic scenarios and 10 traffic seeds on the 2 x 2 grid. Learned controllers are averages of three training runs.

| Controller | Score | Average wait | Travel time | Vehicles per hour | Queue | Unserved |
|---|---|---|---|---|---|---|
| Fixed-time | 0 | 90 s | 155 s | 1975 | 62 | 222 |
| Actuated | 0.30 | 85 s | 146 s | **2119** | 61 | **147** |
| Shared PPO | 0.30 | **62 s** | **135 s** | 2051 | **52** | 182 |
| Independent PPO | 0.27 | 74 s | 146 s | 2017 | 68 | 199 |
| MAPPO | 0.17 | 75 s | 147 s | 1984 | 70 | 214 |

No collisions in 1870 episodes. Bold marks the best average, not a proven difference.

### What the columns mean
- **Score** = `1 - return / fixed-time's return`, calculated per scenario and then averaged. The return counts the time vehicles stand still, including those that cannot enter. So 0.30 means 30% less standing than with fixed-time control, 0 the same, below 0 worse. Averaging per scenario gives light and heavy traffic the same weight.
- **Average wait** and **travel time** count only vehicles that reached their destination.
- **Vehicles per hour** counts finished trips.
- **Queue** is the average number of standing vehicles in the whole network.
- **Unserved** vehicles were still on the road or outside the network at the end.

**Read them together.** Shared PPO has a much shorter wait than actuated control (62 against 85 s), yet leaves 35 more vehicles unserved. Vehicles that never finish do not appear in the average wait, so part of its advantage may come from who is counted.

## 2. The three questions
"Interval" is the range in which the true difference plausibly lies (95% confidence interval). If it contains 0, the data allow either sign. "p" is the probability of a difference at least this large if there were no real one.

| Question | Difference in score | Interval | p | Verdict |
|---|---|---|---|---|
| Is MAPPO better than independent PPO? (3 new runs each) | -0.090 | -0.282 to +0.081 | 0.60 | not established |
| The same with the earlier runs (6 each) | -0.012 | -0.144 to +0.094 | 0.90 | not established |
| Does independent PPO improve its starting policy? | -0.123 | -0.209 to -0.051 | not computable | worse (greedy actions) |
| Does MAPPO improve its starting policy? | -0.213 | -0.406 to -0.071 | not computable | worse (greedy actions) |
| Independent PPO against Shared PPO (3 seeds each) | -0.037 | -0.150 to +0.071 | 0.60 | not established |
| MAPPO against Shared PPO (3 seeds each) | -0.127 | -0.321 to +0.047 | 0.50 | not established |

The starting policy is one single policy, so no permutation test over runs exists for it. The plan had overlooked that; it is recorded as a deviation.

## 3. Runs differ more than methods
| Method | Score of each run |
|---|---|
| Shared PPO, seeds 1 to 3 | 0.39, 0.22, 0.30 |
| Independent PPO, seeds 4 to 6 | 0.33, 0.17, 0.29 |
| MAPPO, seeds 4 to 6 | 0.23, 0.32, **-0.03** |
| Independent PPO, seeds 1 to 3 (Phase 15) | 0.32, 0.15, 0.28 |
| MAPPO, seeds 1 to 3 (Phase 15) | 0.36, 0.30, 0.30 |

Within most methods the runs lie 0.16 to 0.35 apart, although only the seed differs. The method averages above differ by at most 0.14. Anyone looking only at seeds 1 to 3 would conclude that MAPPO wins; anyone looking only at seeds 4 to 6 would conclude the opposite. **Both would be reading luck.** This is why the unit of comparison must be the training run, not the episode: 1000 episodes of one lucky run are still one lucky run.

## 4. Greedy and drawn actions
Part of the test was repeated with actions drawn at random by probability, as in training (two traffic seeds, 154 episodes, *exploratory*).

| Score | Most likely action | Drawn action |
|---|---|---|
| Starting policy | 0.36 | 0.32 |
| Independent PPO, average | 0.27 | 0.31 |
| MAPPO, average | 0.16 | 0.29 |
| MAPPO, seed 6 alone | -0.08 | +0.28 |

Most of the "damage" from further training therefore concerns the deterministic version of the policy. PPO improves the policy *including* its randomness, and nothing in training checks whether the most likely action alone is good. There is still no sign of an improvement over the starting policy, and MAPPO is not ahead either way.

## 5. Why did MAPPO not win here?
The experiment shows **that** no advantage was found, not **why**. These explanations fit the data but **were not tested**:

1. **Little left to gain.** The starting policy had already practised 600 episodes on similar local traffic.
2. **Noisy signal.** Each update saw six episodes from seven very different scenarios; how hard the drawn traffic was mattered more than small improvements of the policy.
3. **Unequal start.** Independent PPO inherited trained critics. MAPPO's central critic began from nothing, with four updates to catch up.
4. **Actors cannot see the neighbour.** The central critic helps judging, but when acting no agent knows what is coming towards it.
5. **Short training.** 50 updates, one learning rate, no search for good settings.

It is also possible that MAPPO has a moderate advantage that six runs cannot detect.

## 6. What is justified and what is not
| Justified | Not justified |
|---|---|
| In this experiment MAPPO was not shown to beat independent PPO | "MAPPO does not work" or "both are equal" |
| All 12 four-agent runs scored below their starting policy with greedy actions | "Multi-agent learning is useless" |
| Shared PPO and actuated control have about the same score (+0.002, interval -0.077 to +0.083), with opposite strengths | "AI beats ordinary traffic lights" |
| All learned methods and actuated control had better average scores than this fixed-time plan | the same for a tuned fixed-time plan; none was tested |
| On one junction PPO beat untuned baselines on medium, uneven and rush-hour traffic (Phase 7) | that this carries over to real junctions |
| The earlier claim that MAPPO wins is withdrawn | quoting Phase 15 without this correction |

**Scenario by scenario,** Shared PPO is better than actuated control in three and worse in three of eleven after correction for multiple tests. With heavy balanced traffic both four-agent methods score below fixed-time control.

## 7. Limitations
- Few training runs: three new ones per method, six in total. Only large differences can be seen.
- One network (2 x 2), one training length, one starting policy.
- MAPPO differs from independent PPO in critic **and** reward; the parts cannot be separated.
- Baselines use textbook settings; no coordinated baseline such as a green wave was tested.
- Shared PPO was trained on cars only and tested with buses and trucks.
- The simulation has no overtaking, pedestrians or driver errors and was not compared with real traffic.
- The check in section 4 is small and was planned after the results were known.

## 8. What the project contributes
1. A transparent, tested simulator in which this question can be studied on a laptop.
2. A documented case in which a plausible positive result disappeared on repetition.
3. A practical warning: the training curve of a policy with random actions can hide that its deterministic version is poor.
