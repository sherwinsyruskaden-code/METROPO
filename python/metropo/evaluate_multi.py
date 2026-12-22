"""Evaluate corridor controllers: Godot baselines and trained agents, paired over seeds.

    python -m metropo.evaluate_multi --env-config corridor3_spill \\
        --agents indep_s1=<run dir> mappo_s1=<run dir> ... --zero-shot ckpt.pt --out <dir>

`--agents name=dir` loads dir/last_<id>.pt for every intersection (decentralised actors; for
MAPPO the critic is not needed). A name ending in `_s<k>` belongs to the group without that
suffix (the training seeds of one algorithm); groups are compared pooled over their seeds.
`--zero-shot ckpt.pt` runs one single-agent checkpoint, unchanged, at every intersection.

Per-episode network values: return = sum over intersections; travel time, waiting time
(`mean_stopped_time_per_exited_s`), throughput and queue = mean over intersections;
vehicles_unserved, blocked_exit_s and collisions = sum. A vehicle crossing several
intersections is counted at each.
"""

from __future__ import annotations

import argparse
import csv
import json
import re
from pathlib import Path
from typing import Any

import numpy as np

from metropo.env import MultiAgentEnv
from metropo.evaluate import (
    CORRIDOR_SCENARIOS,
    METRICS,
    SCENARIOS,
    bootstrap_ci,
    summarise,
)

SUM_METRICS = {"vehicles_unserved"}
PAIRED_METRICS = [
    ("return", True),
    ("mean_travel_time_s", False),
    ("mean_stopped_time_per_exited_s", False),
    ("throughput_vph", True),
    ("vehicles_unserved", False),
    ("mean_total_queue", False),
]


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
    if any("blocked_exit_s" in info[i] for i in ids):
        row["blocked_exit_s"] = float(sum(info[i].get("blocked_exit_s", 0.0) for i in ids))
    return row


def group_of(name: str) -> str:
    return re.sub(r"_s\d+$", "", name)


def format_table(summary: list[dict[str, Any]], rows: list[dict[str, Any]]) -> str:
    head = (
        f"{'scenario':<18}{'controller':<14}{'return':>9}{'travel_s':>9}{'wait_s':>8}"
        f"{'thru_vph':>9}{'queue':>7}{'unserved':>9}{'blocked_s':>10}{'coll':>5}"
    )
    lines = [head]
    for s in summary:
        sel = [
            r for r in rows
            if r["scenario"] == s["scenario"] and r["controller"] == s["controller"]
        ]
        blocked = np.mean([r.get("blocked_exit_s", 0.0) for r in sel])
        lines.append(
            f"{s['scenario']:<18}{s['controller']:<14}{s['return']:>9.0f}"
            f"{s['mean_travel_time_s']:>9.1f}{s['mean_stopped_time_per_exited_s']:>8.1f}"
            f"{s['throughput_vph']:>9.0f}{s['mean_total_queue']:>7.1f}"
            f"{s['vehicles_unserved']:>9.0f}{blocked:>10.0f}{s['collisions']:>5d}"
        )
    return "\n".join(lines)


def format_paired(rows: list[dict[str, Any]]) -> str:
    lines = [
        f"{'scenario':<18}{'candidate':<10}{'vs':<14}{'metric':<32}"
        f"{'mean diff':>10}{'95% CI':>22}{'better':>8}"
    ]
    for r in rows:
        ci = f"[{r['ci95'][0]:.1f}, {r['ci95'][1]:.1f}]"
        lines.append(
            f"{r['scenario']:<18}{r['group']:<10}{r['reference']:<14}{r['metric']:<32}"
            f"{r['mean_diff']:>10.1f}{ci:>22}{r['share_better']:>8.0%}"
        )
    return "\n".join(lines)


def seed_variance(
    rows: list[dict[str, Any]], groups: dict[str, list[str]]
) -> list[dict[str, Any]]:
    """Per group and scenario: mean of each training seed's mean, and the spread between seeds."""
    out = []
    for group, names in groups.items():
        if len(names) < 2:
            continue
        for scenario in sorted({r["scenario"] for r in rows}):
            entry: dict[str, Any] = {
                "group": group, "scenario": scenario, "training_seeds": len(names)
            }
            for metric, _ in PAIRED_METRICS:
                per = [
                    np.mean([
                        r[metric] for r in rows
                        if r["scenario"] == scenario and r["controller"] == n
                    ])
                    for n in names
                ]
                entry[metric] = {
                    "mean": round(float(np.mean(per)), 2),
                    "std_between_training_seeds": round(float(np.std(per, ddof=1)), 2),
                    "per_seed": [round(float(x), 2) for x in per],
                }
            out.append(entry)
    return out


def load_known(paths: list[Path]) -> dict[tuple[str, str, int], dict[str, Any]]:
    """Recorded episodes by (scenario, controller, seed)."""
    return {
        (r["scenario"], r["controller"], r["seed"]): r
        for path in paths for r in json.loads(path.read_text())
    }


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--env-config", default="corridor3")
    p.add_argument("--agents", nargs="*", default=[], help="name=run_dir, name = group_s<k>")
    p.add_argument("--zero-shot", type=Path)
    p.add_argument("--seeds", type=int, default=10)
    p.add_argument("--seed-start", type=int, default=1000)
    p.add_argument("--scenarios", nargs="*", default=[*SCENARIOS, *CORRIDOR_SCENARIOS])
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--godot", type=str, default=None)
    p.add_argument("--reuse", nargs="*", type=Path, default=[],
                   help="episodes.json files whose matching episodes are not run again")
    a = p.parse_args()
    import torch

    from metropo.train import load_checkpoint

    torch.set_num_threads(2)
    with MultiAgentEnv(godot_exe=a.godot, config=a.env_config) as env:
        ids = env.agent_ids
        controllers: dict[str, Any] = {"fixed_time": None, "actuated": None}

        def policy(net: Any) -> Any:
            return lambda obs: net.act(obs, greedy=True)[0]

        if a.zero_shot:
            net = load_checkpoint(a.zero_shot)
            controllers["zero_shot"] = {i: policy(net) for i in ids}
        for spec in a.agents:
            name, path = spec.split("=", 1)
            controllers[name] = {
                i: policy(load_checkpoint(Path(path) / f"last_{i}.pt")) for i in ids
            }
        seeds = list(range(a.seed_start, a.seed_start + a.seeds))
        known = load_known(a.reuse)
        a.out.mkdir(parents=True, exist_ok=True)
        rows: list[dict[str, Any]] = []
        checked = False
        for scenario in a.scenarios:
            for name, pol in controllers.items():
                for seed in seeds:
                    base = name if pol is None else None
                    old = known.get((scenario, name, seed))
                    if old is not None and checked:
                        rows.append(old)
                        continue
                    new = {"scenario": scenario, "controller": name, "seed": seed,
                           **run_episode(env, scenario, seed, base, pol)}
                    if old is not None:  # re-run one reused episode as a guard
                        if new != old:
                            raise RuntimeError(f"reused episode does not reproduce: {old} {new}")
                        checked = True
                    rows.append(new)
                # saved as we go: an interrupted run continues with --reuse <out>/episodes.json
                (a.out / "episodes.json").write_text(json.dumps(rows, indent=1))
                print(f"done {scenario} {name}", flush=True)
    summary = summarise(rows)
    (a.out / "episodes.json").write_text(json.dumps(rows, indent=1))
    (a.out / "summary.json").write_text(json.dumps(summary, indent=1))
    with open(a.out / "episodes.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)
    table = format_table(summary, rows)
    (a.out / "summary.txt").write_text(table + "\n")
    print(table)

    groups: dict[str, list[str]] = {}
    for name in controllers:
        if name in ("fixed_time", "actuated", "zero_shot"):
            continue
        groups.setdefault(group_of(name), []).append(name)
    paired: list[dict[str, Any]] = []
    for group, names in groups.items():
        refs = ["actuated", "fixed_time"] + (["zero_shot"] if a.zero_shot else [])
        refs += [g for g in groups if g != group and g < group]  # each pair of groups once
        for ref in refs:
            ref_names = groups.get(ref, [ref])
            for metric, higher in PAIRED_METRICS:
                # training seeds are averaged first, then paired per evaluation seed
                for r in _group_vs_group(rows, names, ref_names, metric, higher):
                    paired.append({**r, "group": group, "reference": ref})
    (a.out / "paired.json").write_text(json.dumps(paired, indent=1))
    text = format_paired(paired)
    (a.out / "paired.txt").write_text(text + "\n")
    var = seed_variance(rows, groups)
    (a.out / "seed_variance.json").write_text(json.dumps(var, indent=1))
    print()
    print(text)


def _group_vs_group(
    rows: list[dict[str, Any]], cand: list[str], ref: list[str], metric: str, higher: bool
) -> list[dict[str, Any]]:
    """Mean over training seeds of each group, then paired per evaluation seed."""
    def per_seed(scenario: str, names: list[str]) -> dict[int, float]:
        vals: dict[int, list[float]] = {}
        for r in rows:
            if r["scenario"] == scenario and r["controller"] in names:
                vals.setdefault(r["seed"], []).append(r[metric])
        return {s: float(np.mean(v)) for s, v in vals.items()}

    out = []
    for scenario in sorted({r["scenario"] for r in rows}):
        c, r_ = per_seed(scenario, cand), per_seed(scenario, ref)
        d = np.array([c[s] - r_[s] for s in c if s in r_])
        if len(d) == 0:
            continue
        lo, hi = bootstrap_ci(d)
        out.append({
            "scenario": scenario, "metric": metric, "n": len(d),
            "mean_diff": round(float(d.mean()), 2), "ci95": [round(lo, 2), round(hi, 2)],
            "share_better": round(float(np.mean(d > 0 if higher else d < 0)), 3),
        })
    return out


if __name__ == "__main__":
    main()
