# ADR-0015: Phase 10 extensions chosen from the Phase 9 findings

- Status: Accepted (revisable)
- Date: 2026-12-22

## Context
Phase 9 (`docs/architecture/MAPPO.md`) found: (1) MAPPO is not consistently better than independent PPO; (2) neither beats the single-agent policy reused unchanged; (3) training return did not improve over 100 updates; (4) mean travel time alone flatters policies that serve fewer vehicles. The roadmap lists GNNs, forecasting and emergency vehicles as optional extensions. An extension is worth doing only if the results show a problem it addresses.

## Decision: two small extensions, both aimed at the open questions
1. **Gentler fine-tuning ablation.** MAPPO with a 3x lower actor learning rate (1e-4), everything else as Phase 9, 3 training seeds. Question: is the lack of gain caused by too-large noisy updates (drift away from a good warm start), or is there simply nothing to gain in this corridor? If the low-lr runs match or beat zero-shot while the Phase 9 runs do not, drift was the cause; if they only match it, there is no gain from fine-tuning here; if they are still worse, the signal/algorithm needs work.
2. **Demand-generalisation test (evaluation only, no training).** Four held-out scenarios never used in training: a sudden surge (`pulse_surge`), a north-south mirror of the corridor scenario (`ns_corridor_heavy`), an unusual turn mix (`left_turn_heavy`) and one heavy entry (`east_lopsided`). Compare fixed-time, actuated, zero-shot, independent PPO, MAPPO and the low-lr MAPPO. Question: do the learned policies hold up outside their training distribution, and does any fine-tuned variant generalise better or worse than the unchanged single-agent policy? This is cheap, adds no code beyond scenario files, and speaks directly to the credibility of a learned controller.

## Not chosen (and why)
- **GNN:** the observation is a fixed three-intersection row with local features; there is no variable topology for a graph model to exploit, and Phase 9 shows the bottleneck is not missing information (a critic with joint information did not help). Revisit only with a larger or irregular network.
- **Traffic forecasting:** needs a data source and a predictor whose benefit would have to be shown over the reactive policy; no evidence here that anticipation is the missing piece, and it adds a model to maintain.
- **Emergency vehicles:** requires new vehicle types, priority rules in the engine and an extended observation; a large change to an engine whose Phase 3-9 behaviour is pinned by regression tests, unrelated to the open questions.
- **Reward redesign:** Phase 9 found no sign the reward is exploited (runs with low travel time had worse returns); the metric, not the reward, was misleading. The reporting fix (always show return, throughput and unserved with travel time) is already in the evaluation tables.

## Evaluation rules (fixed before running)
Same six-seed paired design as Phase 9 (evaluation seeds 1000-1005), training seeds 1-3, no tuning on the evaluation scenarios, all results reported including negative ones. The held-out scenarios are listed in `HELDOUT_SCENARIOS` and excluded from every training config.

## Outcome
Gentler fine-tuning beat Phase 9 MAPPO in all 10 scenarios and removed the collapsed runs, but matched rather than beat zero-shot; the single-agent policy beat actuated on 3 of 4 unseen scenarios. See [PHASE10_EXTENSIONS.md](../architecture/PHASE10_EXTENSIONS.md), including why this does not prove that no gain is possible.

## Consequences
Small cost (one 3-run training batch of about 3 h on CPU, one evaluation). No new dependencies, no interface or engine change. A negative result is acceptable and will be recorded.
