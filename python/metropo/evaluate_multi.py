"""Evaluate corridor controllers: Godot baselines and PPO agents, paired over seeds.

    python -m metropo.evaluate_multi --agents name=dir ... --zero-shot ckpt.pt --out <dir>

`--agents name=dir` loads dir/last_<id>.pt for every intersection (independent agents).
`--zero-shot ckpt.pt` runs one single-agent checkpoint at every intersection, unchanged.
Per-episode network values: return = sum over intersections, travel time / throughput /
queue = mean over intersections, vehicles_unserved = sum. (A vehicle crossing several
intersections is counted at each; per-intersection travel time starts when it enters that
intersection's approach.)
"""

from __future__ import annotations

import argparse
import csv
import json
from pathlib import Path
from typing import Any

import numpy as np

from metropo.env import MultiAgentEnv
from metropo.evaluate import (
    METRICS,
    SCENARIOS,
    format_paired,
    format_table,
    paired_comparison,
    summarise,
)

SUM_METRICS = {"vehicles_unserved"}


def run_episode(
    env: MultiAgentEnv, scenario: str, seed: int, baseline: str | None, policies: Any
) -> dict[str, Any]:
    options: dict[str, Any] = {"scenario": scenario}
    if baseline:
        options["controller"] = baseline
    obs, _ = env.reset(seed=seed, options=options)
    total, done, info = 0.0, False, {}
    ids = env.agent_ids
    while not done:
        actions = {i: (policies[i](obs[i]) if policies else 0) for i in ids}
        obs, r, term, trunc, info = env.step(actions)
        total += sum(r.values())
        done = term or trunc
    row: dict[str, Any] = {"return": total}
    for k in METRICS:
        vals = [info[i]["episode_metrics"][k] for i in ids]
        row[k] = float(np.sum(vals) if k in SUM_METRICS else np.mean(vals))
    row["collisions"] = int(sum(info[i]["episode_metrics"]["collisions"] for i in ids))
    return row


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--agents", nargs="*", default=[], help="name=run_dir")
    p.add_argument("--zero-shot", type=Path)
    p.add_argument("--seeds", type=int, default=10)
    p.add_argument("--seed-start", type=int, default=1000)
    p.add_argument("--scenarios", nargs="*", default=SCENARIOS)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--godot", type=str, default=None)
    a = p.parse_args()
    import torch

    from metropo.train import load_checkpoint

    torch.set_num_threads(2)
    with MultiAgentEnv(godot_exe=a.godot) as env:
        ids = env.agent_ids
        controllers: dict[str, Any] = {"fixed_time": None, "actuated": None}

        def policy(net: Any) -> Any:
            return lambda obs: net.act(obs, greedy=True)[0]

        if a.zero_shot:
            net = load_checkpoint(a.zero_shot)
            controllers["ppo_zero_shot"] = {i: policy(net) for i in ids}
        for spec in a.agents:
            name, path = spec.split("=", 1)
            controllers[name] = {
                i: policy(load_checkpoint(Path(path) / f"last_{i}.pt")) for i in ids
            }
        seeds = list(range(a.seed_start, a.seed_start + a.seeds))
        rows = []
        for scenario in a.scenarios:
            for name, pol in controllers.items():
                for seed in seeds:
                    base = name if pol is None else None
                    rows.append({"scenario": scenario, "controller": name, "seed": seed,
                                 **run_episode(env, scenario, seed, base, pol)})
    a.out.mkdir(parents=True, exist_ok=True)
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
    ppo = [n for n in controllers if n.startswith("ppo")]
    paired: list[dict[str, Any]] = []
    for cand in ppo:
        for ref in ("actuated", "fixed_time"):
            for m, hib in (
                ("return", True),
                ("mean_travel_time_s", False),
                ("vehicles_unserved", False),
            ):
                paired += paired_comparison(rows, [cand], ref, m, hib)
        if "ppo_zero_shot" in controllers and cand != "ppo_zero_shot":
            paired += paired_comparison(rows, [cand], "ppo_zero_shot", "return", True)
    if ppo:
        (a.out / "paired.json").write_text(json.dumps(paired, indent=1))
        text = format_paired(paired)
        (a.out / "paired.txt").write_text(text + "\n")
        print()
        print(text)


if __name__ == "__main__":
    main()
