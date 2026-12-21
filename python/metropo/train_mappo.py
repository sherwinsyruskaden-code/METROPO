"""MAPPO on the linked corridor: decentralised actors, one centralised critic.

    python -m metropo.train_mappo --config <cfg.json> --out <run dir>

Same environment, scenarios, budget, optimiser settings and warm start as `train_multi`
(independent PPO), so the only differences are the critic (joint input, all agents) and the
optional team-reward mixing. See docs/architecture/MULTI_INTERSECTION.md.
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
from metropo.mappo import CentralCritic, mappo_update, mix_rewards
from metropo.ppo import ActorCritic, PPOConfig, compute_gae
from metropo.train import load_checkpoint, save_checkpoint


def collect_episodes(
    env: MultiAgentEnv,
    actors: list[ActorCritic],
    critic: CentralCritic,
    scenarios: list[str],
    n: int,
    rng: np.random.Generator,
    gamma: float,
    lam: float,
    reward_scale: float,
    team_weight: float,
) -> tuple[dict[str, torch.Tensor], list[dict[str, Any]]]:
    ids = env.agent_ids
    na = len(ids)
    keep: dict[str, list[Any]] = {"joint": [], "ret": []}
    for k in range(na):
        keep.update({f"obs_{k}": [], f"act_{k}": [], f"logp_{k}": [], f"adv_{k}": []})
    episodes: list[dict[str, Any]] = []
    for _ in range(n):
        scenario = scenarios[int(rng.integers(len(scenarios)))]
        obs, _ = env.reset(seed=int(rng.integers(1, 2**31 - 1)), options={"scenario": scenario})
        ep_obs = [[] for _ in range(na)]
        ep_act = [[] for _ in range(na)]
        ep_logp = [[] for _ in range(na)]
        ep_joint: list[np.ndarray] = []
        ep_val: list[np.ndarray] = []
        ep_rew: list[list[float]] = []
        done, info = False, {}
        while not done:
            joint = np.concatenate([obs[i] for i in ids])
            with torch.no_grad():
                ep_val.append(critic(torch.as_tensor(joint)).numpy())
            ep_joint.append(joint)
            actions = {}
            for k, i in enumerate(ids):
                a, logp, _ = actors[k].act(obs[i])
                ep_obs[k].append(obs[i])
                ep_act[k].append(a)
                ep_logp[k].append(logp)
                actions[i] = a
            obs, rew, term, trunc, info = env.step(actions)
            ep_rew.append([rew[i] for i in ids])
            done = term or trunc
        joint = np.concatenate([obs[i] for i in ids])
        with torch.no_grad():
            last_v = critic(torch.as_tensor(joint)).numpy()  # time-limit bootstrap
        rewards = np.array(ep_rew)
        mixed = mix_rewards(rewards, team_weight) * reward_scale
        values = np.array(ep_val)
        rets = np.zeros_like(values)
        for k in range(na):
            adv, ret = compute_gae(mixed[:, k], values[:, k], float(last_v[k]), gamma, lam)
            keep[f"adv_{k}"].append(adv)
            rets[:, k] = ret
            keep[f"obs_{k}"] += ep_obs[k]
            keep[f"act_{k}"] += ep_act[k]
            keep[f"logp_{k}"] += ep_logp[k]
        keep["joint"] += ep_joint
        keep["ret"].append(rets)
        episodes.append(
            {
                "scenario": scenario,
                "return": float(rewards.sum()),
                "mean_travel_time_s": float(
                    np.mean([info[i]["episode_metrics"]["mean_travel_time_s"] for i in ids])
                ),
                "collisions": int(sum(info[i]["episode_metrics"]["collisions"] for i in ids)),
            }
        )
    batch: dict[str, torch.Tensor] = {
        "joint": torch.as_tensor(np.array(keep["joint"]), dtype=torch.float32),
        "ret": torch.as_tensor(np.concatenate(keep["ret"]), dtype=torch.float32),
    }
    for k in range(na):
        batch[f"obs_{k}"] = torch.as_tensor(np.array(keep[f"obs_{k}"]), dtype=torch.float32)
        batch[f"act_{k}"] = torch.as_tensor(keep[f"act_{k}"], dtype=torch.long)
        batch[f"logp_{k}"] = torch.as_tensor(keep[f"logp_{k}"], dtype=torch.float32)
        batch[f"adv_{k}"] = torch.as_tensor(np.concatenate(keep[f"adv_{k}"]), dtype=torch.float32)
    return batch, episodes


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
        ids = env.agent_ids
        actors: list[ActorCritic] = []
        for _ in ids:
            if cfg.get("init_checkpoint"):
                actors.append(load_checkpoint(Path(cfg["init_checkpoint"])))
            else:
                a = ActorCritic(env.obs_size, env.n_actions, cfg["hidden_sizes"])
                with torch.no_grad():
                    a.actor[-1].bias[0] = 1.5
                actors.append(a)
        critic = CentralCritic(env.obs_size * len(ids), len(ids), cfg.get("critic_hidden"))
        actor_params = [p for a in actors for p in a.actor.parameters()]
        actor_opt = torch.optim.Adam(actor_params, lr=ppo_cfg.learning_rate, eps=1e-5)
        critic_opt = torch.optim.Adam(critic.parameters(), lr=cfg["critic_learning_rate"], eps=1e-5)
        warmup = int(cfg.get("critic_warmup_updates", 0))
        t0 = time.perf_counter()
        with open(out / "progress.csv", "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["update", "wall_s", "mean_return", "mean_travel_time_s", "collisions",
                        "value_loss", "entropy", "approx_kl", "clip_frac"])
            for u in range(1, int(cfg["updates"]) + 1):
                batch, eps = collect_episodes(
                    env, actors, critic, cfg["train_scenarios"], int(cfg["episodes_per_update"]),
                    rng, cfg["gamma"], cfg["gae_lambda"], cfg.get("reward_scale", 1.0),
                    float(cfg.get("team_reward_weight", 0.5)),
                )
                st = mappo_update(actors, critic, actor_opt, critic_opt, batch, ppo_cfg, rng,
                                  train_actors=u > warmup)
                row = [
                    u,
                    round(time.perf_counter() - t0, 1),
                    round(float(np.mean([e["return"] for e in eps])), 3),
                    round(float(np.mean([e["mean_travel_time_s"] for e in eps])), 2),
                    sum(e["collisions"] for e in eps),
                    round(st["value_loss"], 5), round(st["entropy"], 4),
                    round(st["approx_kl"], 5), round(st["clip_frac"], 4),
                ]
                w.writerow(row)
                f.flush()
                print(f"update {u:3d} return {row[2]:8.2f} travel {row[3]:6.1f}s "
                      f"vloss {row[5]:.3f} ent {row[6]:.3f} t {row[1]:.0f}s", flush=True)
                for k, i in enumerate(ids):
                    save_checkpoint(actors[k], out / f"last_{i}.pt")
                torch.save(critic.state_dict(), out / "critic.pt")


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
