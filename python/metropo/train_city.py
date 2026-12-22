"""Train one agent per junction of a connected city: independent PPO or MAPPO.

    python -m metropo.train_city --config configs/training/grid_ippo.json --seed 1 --out <dir>

`algorithm` in the config:
- "ippo": every junction has its own actor, critic, optimiser and reward. Nothing is shared.
- "mappo": every junction has its own actor (local observation); one critic sees the joint
  observation during training only, and rewards are mixed with the team mean (ADR-0014).
Everything else (scenarios, budget, warm start, episode seeds) is identical, so the
comparison isolates the centralised critic and the shared reward.
"""

from __future__ import annotations

import argparse
import csv
import json
import time
from pathlib import Path
from typing import Any

import numpy as np
import torch

from metropo.city_rollout import Episode, EpisodeJob, NumpyActor, WorkerPool, torch_values
from metropo.mappo import CentralCritic, mappo_update, mix_rewards
from metropo.ppo import ActorCritic, PPOConfig, compute_gae, ppo_update
from metropo.train import load_checkpoint, save_checkpoint


def _tensor(parts: list[np.ndarray], dtype: torch.dtype = torch.float32) -> torch.Tensor:
    return torch.as_tensor(np.concatenate(parts), dtype=dtype)


def ippo_batches(
    episodes: list[Episode], nets: list[ActorCritic], cfg: dict[str, Any]
) -> list[dict[str, torch.Tensor]]:
    """One independent batch per agent: own observations, own reward, own critic."""
    out = []
    for k, net in enumerate(nets):
        advs, rets = [], []
        for ep in episodes:
            v = torch_values(net.value, ep.obs[:, k])
            adv, ret = compute_gae(
                ep.rewards[:, k] * cfg["reward_scale"], v[:-1], float(v[-1]),
                cfg["gamma"], cfg["gae_lambda"],
            )
            advs.append(adv)
            rets.append(ret)
        out.append({
            "obs": _tensor([ep.obs[:-1, k] for ep in episodes]),
            "act": _tensor([ep.actions[:, k] for ep in episodes], torch.long),
            "logp": _tensor([ep.logp[:, k] for ep in episodes]),
            "adv": _tensor(advs), "ret": _tensor(rets),
        })
    return out


def mappo_batch(
    episodes: list[Episode], critic: CentralCritic, cfg: dict[str, Any]
) -> dict[str, torch.Tensor]:
    """Joint critic input and values for all agents; actors still see local observations."""
    n = critic.n_agents
    advs: list[list[np.ndarray]] = [[] for _ in range(n)]
    rets = []
    for ep in episodes:
        v = torch_values(critic, ep.obs.reshape(len(ep.obs), -1))
        mixed = mix_rewards(ep.rewards, cfg["team_reward_weight"]) * cfg["reward_scale"]
        ret = np.zeros_like(v[:-1])
        for k in range(n):
            adv, ret[:, k] = compute_gae(
                mixed[:, k], v[:-1, k], float(v[-1, k]), cfg["gamma"], cfg["gae_lambda"]
            )
            advs[k].append(adv)
        rets.append(ret)
    batch = {
        "joint": _tensor([ep.obs[:-1].reshape(len(ep.obs) - 1, -1) for ep in episodes]),
        "ret": _tensor(rets),
    }
    for k in range(n):
        batch[f"obs_{k}"] = _tensor([ep.obs[:-1, k] for ep in episodes])
        batch[f"act_{k}"] = _tensor([ep.actions[:, k] for ep in episodes], torch.long)
        batch[f"logp_{k}"] = _tensor([ep.logp[:, k] for ep in episodes])
        batch[f"adv_{k}"] = _tensor(advs[k])
    return batch


def make_jobs(rng: np.random.Generator, scenarios: list[str], n: int) -> list[EpisodeJob]:
    """Scenarios are drawn without replacement (as far as possible) to reduce noise."""
    order: list[int] = []
    while len(order) < n:
        order += list(rng.permutation(len(scenarios)))
    return [
        EpisodeJob(scenarios[order[i]], int(rng.integers(1, 2**31 - 1)),
                   int(rng.integers(1, 2**31 - 1)))
        for i in range(n)
    ]


def train(cfg: dict[str, Any], out: Path, workers: int, godot: str | None = None) -> None:
    algorithm = cfg["algorithm"]
    if algorithm not in ("ippo", "mappo"):
        raise ValueError(f"unknown algorithm {algorithm!r}")
    out.mkdir(parents=True, exist_ok=True)
    (out / "config.json").write_text(json.dumps(cfg, indent=2))
    torch.set_num_threads(int(cfg.get("torch_threads", 2)))
    torch.manual_seed(int(cfg["seed"]))
    job_rng = np.random.default_rng([int(cfg["seed"]), 1])
    update_rng = np.random.default_rng([int(cfg["seed"]), 2])
    ppo_cfg = PPOConfig(**{k: cfg[k] for k in (
        "learning_rate", "clip_ratio", "entropy_coef", "value_coef", "max_grad_norm", "epochs",
        "minibatch_size")})
    with WorkerPool(cfg["env_config"], workers, godot) as pool:
        ids = pool.agent_ids
        nets: list[ActorCritic] = []
        for _ in ids:
            if cfg.get("init_checkpoint"):
                nets.append(load_checkpoint(Path(cfg["init_checkpoint"])))
            else:
                net = ActorCritic(pool.obs_size, pool.n_actions, cfg["hidden_sizes"])
                with torch.no_grad():
                    net.actor[-1].bias[0] = 1.5  # start by mostly keeping the current phase
                nets.append(net)
        warmup = int(cfg.get("critic_warmup_updates", 0))
        if algorithm == "ippo":
            opts = [torch.optim.Adam([
                {"params": n.actor.parameters(), "lr": cfg["learning_rate"]},
                {"params": n.critic.parameters(), "lr": cfg["critic_learning_rate"]},
            ], eps=1e-5) for n in nets]
        else:
            critic = CentralCritic(pool.obs_size * len(ids), len(ids), cfg.get("critic_hidden"))
            actor_opt = torch.optim.Adam(
                [p for n in nets for p in n.actor.parameters()], lr=cfg["learning_rate"], eps=1e-5)
            critic_opt = torch.optim.Adam(
                critic.parameters(), lr=cfg["critic_learning_rate"], eps=1e-5)
        t0 = time.perf_counter()
        with open(out / "progress.csv", "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["update", "wall_s", "mean_return", *[f"return_{i}" for i in ids],
                        "mean_travel_time_s", "throughput_vph", "unserved", "collisions",
                        "value_loss", "entropy", "approx_kl"])
            for u in range(1, int(cfg["updates"]) + 1):
                jobs = make_jobs(job_rng, cfg["train_scenarios"], int(cfg["episodes_per_update"]))
                eps = pool.play([NumpyActor(n) for n in nets], jobs)
                if algorithm == "ippo":
                    stats = []
                    for k, batch in enumerate(ippo_batches(eps, nets, cfg)):
                        for g in opts[k].param_groups[:1]:
                            g["lr"] = cfg["learning_rate"] if u > warmup else 0.0
                        stats.append(ppo_update(nets[k], opts[k], batch, ppo_cfg, update_rng))
                    st = {m: float(np.mean([s[m] for s in stats])) for m in stats[0]}
                else:
                    st = mappo_update(nets, critic, actor_opt, critic_opt,
                                      mappo_batch(eps, critic, cfg), ppo_cfg, update_rng,
                                      train_actors=u > warmup)
                    torch.save(critic.state_dict(), out / "critic.pt")
                per_agent = np.mean([e.rewards.sum(axis=0) for e in eps], axis=0)

                def mean(key: str, episodes: list[Episode] = eps) -> float:
                    return float(np.mean([e.metrics[key] for e in episodes]))

                row = [u, round(time.perf_counter() - t0, 1), round(float(per_agent.sum()), 2),
                       *[round(float(x), 2) for x in per_agent],
                       round(mean("mean_travel_time_s"), 2), round(mean("throughput_vph"), 1),
                       round(mean("vehicles_unserved"), 1),
                       int(sum(e.metrics["collisions"] for e in eps)),
                       round(st["value_loss"], 5), round(st["entropy"], 4),
                       round(st["approx_kl"], 5)]
                w.writerow(row)
                f.flush()
                print(f"update {u:3d} return {row[2]:9.1f} unserved {row[-5]:6.1f}"
                      f" ent {st['entropy']:.3f} kl {st['approx_kl']:.4f} t {row[1]:.0f}s",
                      flush=True)
                for k, i in enumerate(ids):
                    save_checkpoint(nets[k], out / f"last_{i}.pt")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--config", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--updates", type=int)
    p.add_argument("--seed", type=int)
    p.add_argument("--workers", type=int, default=6)
    p.add_argument("--godot", type=str, default=None)
    a = p.parse_args()
    cfg = json.loads(a.config.read_text())
    if a.updates:
        cfg["updates"] = a.updates
    if a.seed is not None:
        cfg["seed"] = a.seed
    train(cfg, a.out, a.workers, a.godot)


if __name__ == "__main__":
    main()
