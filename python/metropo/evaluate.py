"""Evaluate controllers on identical scenarios and seeds through the same environment.

    python -m metropo.evaluate --checkpoint <best.pt> --seeds 10 --out <dir>

Baselines (fixed_time, actuated) run inside Godot with the same episode loop, reward and
metrics as the learned policy; the PPO policy acts greedily. Seeds default to 1000+ so they
never overlap the random seeds used in training.
"""

from __future__ import annotations

import argparse
import csv
import json
from pathlib import Path
from typing import Any

import numpy as np

from metropo.env import MetropoEnv

SCENARIOS = ["light_balanced", "medium_balanced", "heavy_balanced", "ns_dominant", "rush_profile"]
METRICS = [
    "throughput_vph",
    "mean_travel_time_s",
    "mean_stopped_time_per_exited_s",
    "mean_total_queue",
    "max_total_queue",
    "vehicles_unserved",
    "stops_per_exited",
]


def run_episode(
    env: MetropoEnv, scenario: str, seed: int, controller: str | None, policy: Any | None = None
) -> dict[str, Any]:
    options: dict[str, Any] = {"scenario": scenario}
    if controller:
        options["controller"] = controller
    obs, _ = env.reset(seed=seed, options=options)
    total, done, info = 0.0, False, {}
    while not done:
        action = policy(obs) if policy is not None else 0
        obs, r, term, trunc, info = env.step(action)
        total += r
        done = term or trunc
    return {"return": total, **info["episode_metrics"]}


def evaluate(
    env: MetropoEnv, controllers: dict[str, Any], scenarios: list[str], seeds: list[int]
) -> list[dict[str, Any]]:
    """`controllers` maps name -> None (Godot baseline of that name) or a policy callable."""
    rows = []
    for scenario in scenarios:
        for name, policy in controllers.items():
            for seed in seeds:
                baseline = name if policy is None else None
                rows.append(
                    {
                        "scenario": scenario,
                        "controller": name,
                        "seed": seed,
                        **run_episode(env, scenario, seed, baseline, policy),
                    }
                )
    return rows


def summarise(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    out = []
    keys = sorted({(r["scenario"], r["controller"]) for r in rows})
    for scenario, name in keys:
        sel = [r for r in rows if r["scenario"] == scenario and r["controller"] == name]
        entry: dict[str, Any] = {"scenario": scenario, "controller": name, "episodes": len(sel)}
        for k in ["return", *METRICS]:
            v = np.array([r[k] for r in sel], dtype=float)
            entry[k] = round(float(v.mean()), 2)
            entry[k + "_std"] = round(float(v.std(ddof=1)) if len(v) > 1 else 0.0, 2)
        entry["collisions"] = int(sum(r["collisions"] for r in sel))
        out.append(entry)
    return out


def format_table(summary: list[dict[str, Any]]) -> str:
    head = f"{'scenario':<17}{'controller':<11}{'return':>10}{'travel_s':>10}{'thru_vph':>10}"
    lines = [head + f"{'queue':>8}{'unserved':>10}{'coll':>6}"]
    for s in summary:
        lines.append(
            f"{s['scenario']:<17}{s['controller']:<11}{s['return']:>10.1f}"
            f"{s['mean_travel_time_s']:>10.1f}{s['throughput_vph']:>10.1f}"
            f"{s['mean_total_queue']:>8.1f}{s['vehicles_unserved']:>10.1f}"
            f"{s['collisions']:>6d}"
        )
    return "\n".join(lines)


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--checkpoint", type=Path)
    p.add_argument("--seeds", type=int, default=10)
    p.add_argument("--seed-start", type=int, default=1000)
    p.add_argument("--scenarios", nargs="*", default=SCENARIOS)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--godot", type=str, default=None)
    a = p.parse_args()
    seeds = list(range(a.seed_start, a.seed_start + a.seeds))
    controllers: dict[str, Any] = {"fixed_time": None, "actuated": None}
    if a.checkpoint:
        import torch

        from metropo.train import load_checkpoint

        net = load_checkpoint(a.checkpoint)
        controllers["ppo"] = lambda obs: net.act(obs, greedy=True)[0]
        torch.set_num_threads(2)
    a.out.mkdir(parents=True, exist_ok=True)
    with MetropoEnv(godot_exe=a.godot) as env:
        rows = evaluate(env, controllers, a.scenarios, seeds)
    summary = summarise(rows)
    (a.out / "episodes.json").write_text(json.dumps(rows, indent=1))
    (a.out / "summary.json").write_text(json.dumps(summary, indent=1))
    with open(a.out / "episodes.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)
    table = format_table(summary)
    (a.out / "summary.txt").write_text(table + "\n")
    print(table)


if __name__ == "__main__":
    main()
