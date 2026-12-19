# ADR-0003: PPO as the initial RL algorithm

- Status: Accepted (revisable — see Consequences)
- Date: 2026-12-19

## Context
We need a reliable algorithm for discrete signal-phase control that is stable, simple enough to understand, and extends to multi-agent (MAPPO).

## Decision
Use Proximal Policy Optimisation (PPO) for the first agent. Start with a discrete action space (choose next phase).

## Alternatives considered
- DQN / Double DQN: common for traffic signals, off-policy and sample efficient, but replay buffers and extension to MAPPO are less direct. Kept as a possible comparison.
- A2C: simpler but less stable.
- SAC: suited to continuous actions.
- Tabular Q-learning: only for toy cases.

## Advantages
Stable, widely used, on-policy (simple data handling), works with discrete/continuous actions, natural path to MAPPO, small-network friendly on CPU.

## Disadvantages
On-policy methods need more simulation samples than off-policy; sensitive to reward and hyperparameters; requires fast headless simulation.

## Consequences
Simulation throughput becomes a key constraint. If PPO underperforms baselines after careful tuning, revisit (e.g. DQN) via a new ADR. Results must be compared to Phase 4 baselines.
