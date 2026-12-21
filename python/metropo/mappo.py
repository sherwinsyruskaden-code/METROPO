"""MAPPO building blocks: a centralised critic and the multi-agent PPO update.

Centralised training, decentralised execution (CTDE):
- every intersection has its own actor that sees only its local observation, at training
  and at execution time;
- one critic sees the JOINT observation (all intersections concatenated) and outputs one
  value per agent. It is used only during training (advantages); it is discarded afterwards.

Actor and critic have separate parameters and separate optimisers, and each is gradient-clipped
on its own (the single-agent run showed a shared clip suppresses the policy gradient).
"""

from __future__ import annotations

import numpy as np
import torch
from torch import nn

from metropo.ppo import PPOConfig, _mlp


class CentralCritic(nn.Module):
    """V_i(joint observation) for each of n agents."""

    def __init__(self, joint_size: int, n_agents: int, hidden: list[int] | None = None) -> None:
        super().__init__()
        hidden = hidden or [128, 128]
        self.joint_size, self.n_agents, self.hidden = joint_size, n_agents, list(hidden)
        self.net = _mlp([joint_size, *hidden, n_agents], 1.0)

    def forward(self, joint: torch.Tensor) -> torch.Tensor:
        return self.net(joint)


def mix_rewards(rewards: np.ndarray, team_weight: float) -> np.ndarray:
    """rewards: (T, n_agents). Each agent's training reward = (1-w)*own + w*team mean.

    w = 0: purely local rewards (credit is clean, but agents are not asked to help
    neighbours); w = 1: fully cooperative team reward.
    """
    team = rewards.mean(axis=1, keepdims=True)
    return (1.0 - team_weight) * rewards + team_weight * team


def mappo_update(
    actors: list[nn.Module],
    critic: CentralCritic,
    actor_opt: torch.optim.Optimizer,
    critic_opt: torch.optim.Optimizer,
    batch: dict[str, torch.Tensor],
    cfg: PPOConfig,
    rng: np.random.Generator,
    train_actors: bool = True,
) -> dict[str, float]:
    """PPO-clip epochs for all actors against the centralised critic.

    batch: joint (N, J); ret (N, A); and per agent k: obs_k, act_k, logp_k, adv_k.
    Advantages are normalised per agent. With train_actors=False only the critic learns
    (warm-up for a freshly initialised critic).
    """
    n = batch["joint"].shape[0]
    n_agents = len(actors)
    advs = []
    for k in range(n_agents):
        a = batch[f"adv_{k}"]
        advs.append((a - a.mean()) / (a.std() + 1e-8))
    stats = {"policy_loss": 0.0, "value_loss": 0.0, "entropy": 0.0, "approx_kl": 0.0,
             "clip_frac": 0.0}
    count = 0
    for _ in range(cfg.epochs):
        order = rng.permutation(n)
        for start in range(0, n, cfg.minibatch_size):
            idx = torch.as_tensor(order[start : start + cfg.minibatch_size], dtype=torch.long)
            value_loss = 0.5 * (critic(batch["joint"][idx]) - batch["ret"][idx]).pow(2).mean()
            policy_loss = torch.zeros(())
            entropy = torch.zeros(())
            kl = 0.0
            clip = 0.0
            if train_actors:
                for k, actor in enumerate(actors):
                    d = actor.dist(batch[f"obs_{k}"][idx])
                    logp = d.log_prob(batch[f"act_{k}"][idx])
                    ratio = torch.exp(logp - batch[f"logp_{k}"][idx])
                    clipped = torch.clamp(ratio, 1 - cfg.clip_ratio, 1 + cfg.clip_ratio)
                    policy_loss = policy_loss - torch.min(
                        ratio * advs[k][idx], clipped * advs[k][idx]
                    ).mean() / n_agents
                    entropy = entropy + d.entropy().mean() / n_agents
                    with torch.no_grad():
                        kl += float((batch[f"logp_{k}"][idx] - logp).mean()) / n_agents
                        outside = (ratio - 1).abs() > cfg.clip_ratio
                        clip += float(outside.float().mean()) / n_agents
                actor_loss = policy_loss - cfg.entropy_coef * entropy
                actor_opt.zero_grad()
                actor_loss.backward()
                for actor in actors:
                    nn.utils.clip_grad_norm_(actor.actor.parameters(), cfg.max_grad_norm)
                actor_opt.step()
            critic_opt.zero_grad()
            (cfg.value_coef * value_loss).backward()
            nn.utils.clip_grad_norm_(critic.parameters(), cfg.max_grad_norm)
            critic_opt.step()
            stats["policy_loss"] += float(policy_loss.detach())
            stats["value_loss"] += float(value_loss.detach())
            stats["entropy"] += float(entropy.detach())
            stats["approx_kl"] += kl
            stats["clip_frac"] += clip
            count += 1
    return {k: v / count for k, v in stats.items()}
