"""Train a single-agent PPO controller on the Godot environment.

    python -m metropo.train --config <cfg.json> --out <run dir>

Writes progress.csv, config.json and (git-ignored) checkpoints under --out. One process,
CPU only. All randomness derives from the config seed.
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

from metropo.env import MetropoEnv
from metropo.ppo import ActorCritic, PPOConfig, compute_gae, ppo_update


def collect_episodes(
    env: MetropoEnv,
    net: ActorCritic,
    scenarios: list[str],
    n: int,
    rng: np.random.Generator,
    gamma: float,
    lam: float,
    reward_scale: float = 1.0,
) -> tuple[dict[str, torch.Tensor], list[dict[str, Any]]]:
    obs_l, act_l, logp_l, adv_l, ret_l = [], [], [], [], []
    episodes: list[dict[str, Any]] = []
    for _ in range(n):
        scenario = scenarios[int(rng.integers(len(scenarios)))]
        obs, _ = env.reset(seed=int(rng.integers(1, 2**31 - 1)), options={"scenario": scenario})
        ep_obs, ep_act, ep_logp, ep_val, ep_rew = [], [], [], [], []
        done, info = False, {}
        while not done:
            a, logp, v = net.act(obs)
            ep_obs.append(obs)
            ep_act.append(a)
            ep_logp.append(logp)
            ep_val.append(v)
            obs, r, term, trunc, info = env.step(a)
            ep_rew.append(r)
            done = term or trunc
        last_v = float(net.value(torch.as_tensor(obs, dtype=torch.float32)))  # time-limit bootstrap
        adv, ret = compute_gae(
            np.array(ep_rew) * reward_scale, np.array(ep_val), last_v, gamma, lam
        )
        obs_l += ep_obs
        act_l += ep_act
        logp_l += ep_logp
        adv_l.append(adv)
        ret_l.append(ret)
        m = info["episode_metrics"]
        episodes.append(
            {
                "scenario": scenario,
                "return": float(np.sum(ep_rew)),
                "mean_travel_time_s": m["mean_travel_time_s"],
                "throughput_vph": m["throughput_vph"],
                "collisions": m["collisions"],
            }
        )
    batch = {
        "obs": torch.as_tensor(np.array(obs_l), dtype=torch.float32),
        "act": torch.as_tensor(act_l, dtype=torch.long),
        "logp": torch.as_tensor(logp_l, dtype=torch.float32),
        "adv": torch.as_tensor(np.concatenate(adv_l), dtype=torch.float32),
        "ret": torch.as_tensor(np.concatenate(ret_l), dtype=torch.float32),
    }
    return batch, episodes


def save_checkpoint(net: ActorCritic, path: Path) -> None:
    torch.save(
        {
            "state": net.state_dict(),
            "obs_size": net.obs_size,
            "n_actions": net.n_actions,
            "hidden": net.hidden,
        },
        path,
    )


def load_checkpoint(path: Path) -> ActorCritic:
    ck = torch.load(path, map_location="cpu", weights_only=True)
    net = ActorCritic(ck["obs_size"], ck["n_actions"], ck["hidden"])
    net.load_state_dict(ck["state"])
    return net


def train(cfg: dict[str, Any], out: Path, godot: str | None = None) -> Path:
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
    best_path = out / "best.pt"
    with MetropoEnv(godot_exe=godot) as env:
        net = ActorCritic(env.observation_space.shape[0], env.action_space.n, cfg["hidden_sizes"])
        if env.spec.get("action_mode") == "relative":
            with torch.no_grad():  # start by mostly keeping the phase: random switching is costly
                net.actor[-1].bias[0] = 1.5
        opt = torch.optim.Adam(net.parameters(), lr=ppo_cfg.learning_rate, eps=1e-5)
        t0 = time.perf_counter()
        best = -np.inf
        with open(out / "progress.csv", "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(
                [
                    "update",
                    "env_steps",
                    "wall_s",
                    "mean_return",
                    "mean_travel_time_s",
                    "mean_throughput_vph",
                    "collisions",
                    "policy_loss",
                    "value_loss",
                    "entropy",
                    "approx_kl",
                    "clip_frac",
                ]
            )
            steps = 0
            for u in range(1, int(cfg["updates"]) + 1):
                batch, eps = collect_episodes(
                    env,
                    net,
                    cfg["train_scenarios"],
                    int(cfg["episodes_per_update"]),
                    rng,
                    cfg["gamma"],
                    cfg["gae_lambda"],
                    cfg.get("reward_scale", 1.0),
                )
                stats = ppo_update(net, opt, batch, ppo_cfg, rng)
                steps += batch["obs"].shape[0]
                ret = float(np.mean([e["return"] for e in eps]))
                row = [
                    u,
                    steps,
                    round(time.perf_counter() - t0, 1),
                    round(ret, 3),
                    round(float(np.mean([e["mean_travel_time_s"] for e in eps])), 2),
                    round(float(np.mean([e["throughput_vph"] for e in eps])), 1),
                    sum(e["collisions"] for e in eps),
                ] + [round(v, 5) for v in stats.values()]
                w.writerow(row)
                f.flush()
                print(
                    f"update {u:3d} steps {steps:6d} return {ret:8.2f} travel {row[4]:6.1f}s "
                    f"entropy {stats['entropy']:.3f} kl {stats['approx_kl']:.4f} t {row[2]:.0f}s",
                    flush=True,
                )
                save_checkpoint(net, out / "last.pt")
                if ret > best:  # noisy (random scenarios); proper model selection is Phase 7
                    best = ret
                    save_checkpoint(net, best_path)
    return out / "last.pt"


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--config", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--updates", type=int, help="override the number of updates (smoke tests)")
    p.add_argument("--seed", type=int, help="override the config seed")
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
