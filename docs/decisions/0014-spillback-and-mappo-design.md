# ADR-0014: Spill-back coupling and the MAPPO design

- Status: Accepted (revisable)
- Date: 2026-12-21

## Context
Phase 8 (ADR-0013) linked intersections with a fixed delay and no spill-back. Its result, that fine-tuned independent agents did not beat the unchanged single-agent policy, suggested the coupling was too weak for a coordination study: an upstream agent could never be hurt by a congested downstream one, and information flowed one way. A MAPPO comparison on that environment would test little.

## Decision 1: add queue spill-back (optional, default off)
- A link is blocked when the downstream intersection has at least `block_pending` (5) vehicles waiting outside its entry, and released at `release_pending` (1). While blocked, the upstream exit lane ends in a virtual standing obstacle, so the queue grows back into that intersection's junction, and no vehicle is granted a claim to enter the junction towards a blocked exit (no box-blocking).
- Safety found by testing: with standing vehicles inside the junction, a follower on a sibling connection (same in-lane, other movement) did not see them and overlapped (14 collisions in one heavy episode). In spill-back mode vehicles now treat standing vehicles at the start of a sibling connection as leaders. After the fix: 0 collisions in all tested episodes.
- **Compatibility:** all new rules are active only while some exit is blocked, so Phase 3-8 behaviour is bit-identical; `corridor3` (no spill-back) is unchanged and a test re-runs recorded Phase 8 episodes and demands identical numbers. Spill-back is `corridor3_spill`. Scenario `ew_corridor_heavy` (heavy east-west through traffic, light side streets) is added for the corridor; the five single-intersection scenarios are unchanged.
- The environment reports `blocked_exit_s` per intersection, so overload and gridlock are visible, not hidden in a reward.

## Decision 2: MAPPO as CTDE with per-agent actors and a joint critic
- Actors: one per intersection, same architecture and warm start as Phase 8, local 28-float observation only, at training and execution time.
- Critic: one MLP (128-128) on the concatenated observations of all intersections (84 floats), outputting one value per agent. Discarded after training. Separate optimiser and gradient clipping for actors and critic; PPO-clip, per-agent GAE and advantage normalisation; minibatches shared across agents.
- Reward: each agent trains on `0.5 * own + 0.5 * team mean` (fixed in advance, not tuned): pure local rewards give clean credit but no incentive to help a neighbour; pure team reward is noisy for three agents. The critic is warmed up for 5 updates with frozen actors because it starts from scratch while the actors are pre-trained.
- Fair comparison: independent PPO (`ppo_corridor_spill.json`) and MAPPO (`mappo_corridor_spill.json`) share environment, scenarios, budget (100 updates x 2 episodes), learning rate, warm start and seeds; only the critic differs (own local critic, warm-started, vs joint critic). Both are trained on the spill-back corridor, because Phase 8's agents were trained without it.
- The interface and protocol are unchanged.

## Alternatives considered
- Full network engine: see ADR-0013. Parameter sharing between actors: intersections differ in position (end versus middle) and Phase 8 used separate agents. Giving actors neighbour observations: would test a different question (communication) than CTDE and violates the stated local-observation execution.

## Limitations
Spill-back is a simple threshold rule, not a full queue-storage model; the block signal is derived from the neighbour's entry queue only. Still one road geometry (a row of identical four-way junctions).
