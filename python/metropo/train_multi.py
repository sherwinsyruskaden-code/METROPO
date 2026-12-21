"""Independent PPO on the linked corridor: one separate agent per intersection.

    python -m metropo.train_multi --config <cfg.json> --out <run dir>

Each agent has its own network, optimiser, rollout buffer and reward; it sees only its own
intersection's observation. The agents interact only through the traffic they send each
other (ADR-0013). Optional `init_checkpoint` starts every agent from a single-agent policy
(same observation and action spaces); the agents then diverge independently.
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

from metropo.env import MultiAgentEnv
from metropo.ppo import ActorCritic, PPOConfig, compute_gae, ppo_update
from metropo.train import load_checkpoint, save_checkpoint


def collect_episodes(
    env: MultiAgentEnv,
    nets: dict[str, ActorCritic],
    scenarios: list[str],
    n: int,
    rng: np.random.Generator,
    gamma: float,
    lam: float,
    reward_scale: float,
) -> tuple[dict[str, dict[str, torch.Tensor]], list[dict[str, Any]]]:
    ids = env.agent_ids
    buf: dict[str, dict[str, list[Any]]] = {
        i: {"obs": [], "act": [], "logp": [], "adv": [], "ret": []} for i in ids
    }
    episodes: list[dict[str, Any]] = []
    for _ in range(n):
        scenario = scenarios[int(rng.integers(len(scenarios)))]
        obs, _ = env.reset(seed=int(rng.integers(1, 2**31 - 1)), options={"scenario": scenario})
        ep: dict[str, dict[str, list[Any]]] = {
            i: {"obs": [], "act": [], "logp": [], "val": [], "rew": []} for i in ids
        }
        done, info = False, {}
        while not done:
            actions = {}
            for i in ids:
                a, logp, v = nets[i].act(obs[i])
                ep[i]["obs"].append(obs[i])
                ep[i]["act"].append(a)
                ep[i]["logp"].append(logp)
                ep[i]["val"].append(v)
                actions[i] = a
            obs, rew, term, trunc, info = env.step(actions)
            for i in ids:
                ep[i]["rew"].append(rew[i])
            done = term or trunc
        for i in ids:
            last_v = float(nets[i].value(torch.as_tensor(obs[i], dtype=torch.float32)))
            adv, ret = compute_gae(
                np.array(ep[i]["rew"]) * reward_scale, np.array(ep[i]["val"]), last_v, gamma, lam
            )
            for k in ("obs", "act", "logp"):
                buf[i][k] += ep[i][k]
            buf[i]["adv"].append(adv)
            buf[i]["ret"].append(ret)
        episodes.append(
            {
                "scenario": scenario,
                "return": float(sum(np.sum(ep[i]["rew"]) for i in ids)),
                "mean_travel_time_s": float(
                    np.mean([info[i]["episode_metrics"]["mean_travel_time_s"] for i in ids])
                ),
                "collisions": int(sum(info[i]["episode_metrics"]["collisions"] for i in ids)),
            }
        )
    batches = {
        i: {
            "obs": torch.as_tensor(np.array(buf[i]["obs"]), dtype=torch.float32),
            "act": torch.as_tensor(buf[i]["act"], dtype=torch.long),
            "logp": torch.as_tensor(buf[i]["logp"], dtype=torch.float32),
            "adv": torch.as_tensor(np.concatenate(buf[i]["adv"]), dtype=torch.float32),
            "ret": torch.as_tensor(np.concatenate(buf[i]["ret"]), dtype=torch.float32),
        }
        for i in ids
    }
    return batches, episodes


def train(cfg: dict[str, Any], out: Path, godot: str | None = None) -> None:
    out.mkdir(parents=True, exist_ok=True)
    (out / "config.json").write_text(json.dumps(cfg, indent=2))
    torch.set_num_threads(int(cfg.get("torch_threads", 2)))
    torch.manual_seed(int(cfg["seed"]))
    rng = np.random.default_rng(int(cfg["seed"]))
    ppo_cfg = PPOConfig(
        learning_rate=cfg["learning_rate"],
        clip_ratio=cfg["clip_ratio"],
        entropy_coef=cfg["entropy_coef"],
        value_coef=cfg["value_coef"],
        max_grad_norm=cfg["max_grad_norm"],
        epochs=cfg["epochs"],
        minibatch_size=cfg["minibatch_size"],
    )
    with MultiAgentEnv(godot_exe=godot, config=cfg.get("env_config", "corridor3")) as env:
        nets: dict[str, ActorCritic] = {}
        for i in env.agent_ids:
            if cfg.get("init_checkpoint"):
                nets[i] = load_checkpoint(Path(cfg["init_checkpoint"]))
            else:
                nets[i] = ActorCritic(env.obs_size, env.n_actions, cfg["hidden_sizes"])
                with torch.no_grad():
                    nets[i].actor[-1].bias[0] = 1.5
        opts = {
            i: torch.optim.Adam(nets[i].parameters(), lr=ppo_cfg.learning_rate, eps=1e-5)
            for i in env.agent_ids
        }
        t0 = time.perf_counter()
        with open(out / "progress.csv", "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["update", "wall_s", "mean_return", "mean_travel_time_s", "collisions"])
            for u in range(1, int(cfg["updates"]) + 1):
                batches, eps = collect_episodes(
                    env, nets, cfg["train_scenarios"], int(cfg["episodes_per_update"]), rng,
                    cfg["gamma"], cfg["gae_lambda"], cfg.get("reward_scale", 1.0),
                )
                for i in env.agent_ids:
                    ppo_update(nets[i], opts[i], batches[i], ppo_cfg, rng)
                row = [
                    u,
                    round(time.perf_counter() - t0, 1),
                    round(float(np.mean([e["return"] for e in eps])), 3),
                    round(float(np.mean([e["mean_travel_time_s"] for e in eps])), 2),
                    sum(e["collisions"] for e in eps),
                ]
                w.writerow(row)
                f.flush()
                print(f"update {u:3d} return {row[2]:8.2f} travel {row[3]:6.1f}s t {row[1]:.0f}s",
                      flush=True)
                for i in env.agent_ids:
                    save_checkpoint(nets[i], out / f"last_{i}.pt")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--config", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--updates", type=int)
    p.add_argument("--seed", type=int)
    p.add_argument("--godot", type=str, default=None)
    a = p.parse_args()
    cfg = json.loads(a.config.read_text())
    if a.updates:
        cfg["updates"] = a.updates
    if a.seed is not None:
        cfg["seed"] = a.seed
    train(cfg, a.out, a.godot)


if __name__ == "__main__":
    main()
