# ADR-0012: A small in-repo PPO on PyTorch (CPU)

- Status: Accepted (revisable)
- Date: 2026-12-20

## Context
Phase 6 trains the first learning controller (ADR-0003: PPO first). Constraints: 16 GB RAM, one training process, CPU-first, few dependencies, and a student owner who should be able to read the algorithm.

## Decision
- Implement **PPO-clip with GAE** (about 150 lines, `python/metropo/ppo.py`) on **PyTorch CPU** (`torch` 2.16, official CPU wheel from download.pytorch.org). Separate policy and value MLPs (64-64, tanh, orthogonal init), Adam, advantage normalisation, gradient clipping, entropy bonus.
- Collect **whole episodes** per update (2 episodes = 720 decisions) so GAE bootstraps correctly at the time-limit truncation.
- **Train on all five scenarios**, one random scenario and seed per episode (seeds from the config seed), so the policy is not tuned to a single demand level. Evaluation uses different seeds (1000+).
- No reward normalisation or observation normalisation yet: observations are already in [0, 1] and the reward scale is stable per scenario.
- Checkpoints (`*.pt`) stay out of git (CLAUDE.md rule 10); logs and result tables are committed.

## Alternatives considered
- **Stable-Baselines3**: fewer lines to write, but adds a large dependency tree (gymnasium, pandas, matplotlib, ...) and hides the algorithm; its Gymnasium requirement would force ADR-0011's choice too.
- **Shared actor-critic trunk**: fewer parameters, but a value loss can disturb the policy; separate networks are simpler to debug.
- **GPU training**: the networks and batches are tiny; the simulator is the bottleneck, and the CPU keeps VRAM free.

## Disadvantages
Own implementation means own bugs; mitigated by unit tests (GAE by hand calculation, toy-bandit learning, determinism). Only one parallel environment, so wall-clock is limited by the simulator (about 60-75 decisions/s).

## Consequences
Phase 8 (independent PPO agents) can reuse `ActorCritic` and `ppo_update` per agent; Phase 9 (MAPPO) changes the critic input and batch layout.
