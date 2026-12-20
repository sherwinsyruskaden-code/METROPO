"""Proximal Policy Optimisation (PPO-clip) for discrete actions, in plain PyTorch.

Small on purpose (ADR-0012): an actor-critic MLP, generalised advantage estimation and the
clipped surrogate objective. Pure functions where possible so they can be unit-tested
without the simulator.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np
import torch
from torch import nn
from torch.distributions import Categorical


def _init(layer: nn.Linear, gain: float) -> nn.Linear:
    nn.init.orthogonal_(layer.weight, gain)
    nn.init.zeros_(layer.bias)
    return layer


def _mlp(sizes: list[int], out_gain: float) -> nn.Sequential:
    layers: list[nn.Module] = []
    for i in range(len(sizes) - 1):
        last = i == len(sizes) - 2
        layers.append(_init(nn.Linear(sizes[i], sizes[i + 1]), out_gain if last else 2**0.5))
        if not last:
            layers.append(nn.Tanh())
    return nn.Sequential(*layers)


class ActorCritic(nn.Module):
    """Separate policy and value networks (no shared trunk: simpler to reason about)."""

    def __init__(self, obs_size: int, n_actions: int, hidden: list[int] | None = None) -> None:
        super().__init__()
        hidden = hidden or [64, 64]
        self.obs_size, self.n_actions, self.hidden = obs_size, n_actions, list(hidden)
        self.actor = _mlp([obs_size, *hidden, n_actions], 0.01)
        self.critic = _mlp([obs_size, *hidden, 1], 1.0)

    def dist(self, obs: torch.Tensor) -> Categorical:
        return Categorical(logits=self.actor(obs))

    def value(self, obs: torch.Tensor) -> torch.Tensor:
        return self.critic(obs).squeeze(-1)

    @torch.no_grad()
    def act(self, obs: np.ndarray, greedy: bool = False) -> tuple[int, float, float]:
        """Return (action, log_prob, value) for one observation."""
        t = torch.as_tensor(obs, dtype=torch.float32)
        d = self.dist(t)
        a = torch.argmax(d.logits) if greedy else d.sample()
        return int(a), float(d.log_prob(a)), float(self.value(t))


def compute_gae(
    rewards: np.ndarray, values: np.ndarray, last_value: float, gamma: float, lam: float
) -> tuple[np.ndarray, np.ndarray]:
    """GAE(lambda) for ONE episode segment that ends with a time-limit truncation.

    `values[t]` = V(s_t); `last_value` = V(s_T) of the final observation (bootstrap).
    Returns (advantages, returns) with returns = advantages + values.
    """
    n = len(rewards)
    adv = np.zeros(n, dtype=np.float32)
    running = 0.0
    for t in reversed(range(n)):
        next_value = last_value if t == n - 1 else values[t + 1]
        delta = rewards[t] + gamma * next_value - values[t]
        running = delta + gamma * lam * running
        adv[t] = running
    return adv, adv + values.astype(np.float32)


@dataclass
class PPOConfig:
    learning_rate: float = 3e-4
    clip_ratio: float = 0.2
    entropy_coef: float = 0.01
    value_coef: float = 0.5
    max_grad_norm: float = 0.5
    epochs: int = 4
    minibatch_size: int = 180


def ppo_update(
    net: ActorCritic,
    optimizer: torch.optim.Optimizer,
    batch: dict[str, torch.Tensor],
    cfg: PPOConfig,
    rng: np.random.Generator,
) -> dict[str, float]:
    """Several epochs of minibatch PPO-clip updates on one batch. Returns mean statistics."""
    n = batch["obs"].shape[0]
    adv = batch["adv"]
    adv = (adv - adv.mean()) / (adv.std() + 1e-8)
    stats = {
        "policy_loss": 0.0,
        "value_loss": 0.0,
        "entropy": 0.0,
        "approx_kl": 0.0,
        "clip_frac": 0.0,
    }
    count = 0
    for _ in range(cfg.epochs):
        order = rng.permutation(n)
        for start in range(0, n, cfg.minibatch_size):
            idx = torch.as_tensor(order[start : start + cfg.minibatch_size], dtype=torch.long)
            d = net.dist(batch["obs"][idx])
            logp = d.log_prob(batch["act"][idx])
            ratio = torch.exp(logp - batch["logp"][idx])
            clipped = torch.clamp(ratio, 1 - cfg.clip_ratio, 1 + cfg.clip_ratio)
            policy_loss = -torch.min(ratio * adv[idx], clipped * adv[idx]).mean()
            value_loss = 0.5 * (net.value(batch["obs"][idx]) - batch["ret"][idx]).pow(2).mean()
            entropy = d.entropy().mean()
            loss = policy_loss + cfg.value_coef * value_loss - cfg.entropy_coef * entropy
            optimizer.zero_grad()
            loss.backward()
            # clip each network separately: a large value-loss gradient must not shrink the
            # policy gradient (found when the first run did not learn)
            nn.utils.clip_grad_norm_(net.actor.parameters(), cfg.max_grad_norm)
            nn.utils.clip_grad_norm_(net.critic.parameters(), cfg.max_grad_norm)
            optimizer.step()
            with torch.no_grad():
                stats["policy_loss"] += float(policy_loss)
                stats["value_loss"] += float(value_loss)
                stats["entropy"] += float(entropy)
                stats["approx_kl"] += float((batch["logp"][idx] - logp).mean())
                stats["clip_frac"] += float(((ratio - 1).abs() > cfg.clip_ratio).float().mean())
            count += 1
    return {k: v / count for k, v in stats.items()}
