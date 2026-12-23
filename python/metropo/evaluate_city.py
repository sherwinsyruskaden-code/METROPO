"""Evaluate controllers on a connected city: baselines, zero-shot and trained agents.

    python -m metropo.evaluate_city --agents ippo_s1=<dir> mappo_s1=<dir> \\
        --zero-shot experiments/phase6-ppo/run4/last.pt --seeds 6 --out <dir>

Metrics are network-level (door to door): a vehicle counts once however many junctions it
crosses. `return` is the sum of all agents' own rewards. Actors act greedily on local
observations. Evaluation seeds start at 1000 and never occur by design in training jobs'
small-seed range. Finished episodes in <out>/episodes.json are kept when the run restarts.
Statistics: training seeds of a group are averaged first, then paired per evaluation seed.
"""

from __future__ import annotations

import argparse
import csv
import json
from concurrent.futures import as_completed
from pathlib import Path
from typing import Any

import numpy as np

from metropo.city_rollout import EpisodeJob, NumpyActor, WorkerPool, play
from metropo.evaluate_multi import _group_vs_group, format_paired, group_of

TRAIN_SCENARIOS = ["light_balanced", "medium_balanced", "heavy_balanced", "ns_dominant",
                   "rush_profile", "grid2x2/hotspot_nw", "grid2x2/tidal_ew"]
HELDOUT_SCENARIOS = ["pulse_surge", "left_turn_heavy", "grid2x2/hotspot_se",
                     "grid2x2/diagonal_cross"]
METRICS = ["throughput_vph", "mean_travel_time_s", "mean_stopped_time_per_exited_s",
           "mean_total_queue", "max_total_queue", "vehicles_unserved", "stops_per_exited",
           "collisions"]
PAIRED = [("return", True), ("mean_travel_time_s", False),
          ("mean_stopped_time_per_exited_s", False), ("throughput_vph", True),
          ("vehicles_unserved", False), ("mean_total_queue", False)]


def table(rows: list[dict[str, Any]]) -> str:
    lines = [f"{'scenario':<24}{'controller':<13}{'return':>8}{'travel_s':>9}{'wait_s':>8}"
             f"{'thru_vph':>9}{'queue':>7}{'unserved':>9}{'coll':>5}"]
    keys = dict.fromkeys((r["scenario"], r["controller"]) for r in rows)
    for sc, name in keys:
        sel = [r for r in rows if r["scenario"] == sc and r["controller"] == name]
        m = {k: float(np.mean([r[k] for r in sel])) for k in ["return", *METRICS]}
        coll = sum(r["collisions"] for r in sel)
        lines.append(
            f"{sc:<24}{name:<13}{m['return']:>8.0f}{m['mean_travel_time_s']:>9.1f}"
            f"{m['mean_stopped_time_per_exited_s']:>8.1f}{m['throughput_vph']:>9.0f}"
            f"{m['mean_total_queue']:>7.1f}{m['vehicles_unserved']:>9.0f}{coll:>5d}")
    return "\n".join(lines)


def main() -> None:
    import torch

    from metropo.train import load_checkpoint

    p = argparse.ArgumentParser()
    p.add_argument("--env-config", default="grid2x2")
    p.add_argument("--agents", nargs="*", default=[], help="name=run_dir, name = group_s<k>")
    p.add_argument("--zero-shot", type=Path)
    p.add_argument("--shared", nargs="*", default=[],
                   help="name=checkpoint: one policy reused at every junction")
    p.add_argument("--seeds", type=int, default=6)
    p.add_argument("--seed-start", type=int, default=1000)
    p.add_argument("--scenarios", nargs="*", default=[*TRAIN_SCENARIOS, *HELDOUT_SCENARIOS])
    p.add_argument("--workers", type=int, default=6)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--godot", type=str, default=None)
    a = p.parse_args()
    torch.set_num_threads(1)
    a.out.mkdir(parents=True, exist_ok=True)
    saved = a.out / "episodes.json"
    rows: dict[tuple[str, str, int], dict[str, Any]] = {}
    if saved.exists():
        rows = {(r["scenario"], r["controller"], r["seed"]): r
                for r in json.loads(saved.read_text())}
    with WorkerPool(a.env_config, a.workers, a.godot) as pool:
        actors: dict[str, list[NumpyActor] | None] = {"fixed_time": None, "actuated": None}
        if a.zero_shot:
            actors["zero_shot"] = [NumpyActor(load_checkpoint(a.zero_shot))] * len(pool.agent_ids)
        for spec in a.shared:
            name, path = spec.split("=", 1)
            actors[name] = [NumpyActor(load_checkpoint(Path(path)))] * len(pool.agent_ids)
        for spec in a.agents:
            name, path = spec.split("=", 1)
            actors[name] = [NumpyActor(load_checkpoint(Path(path) / f"last_{i}.pt"))
                            for i in pool.agent_ids]
        wanted = [(sc, name, seed) for sc in a.scenarios for name in actors
                  for seed in range(a.seed_start, a.seed_start + a.seeds)]
        pending = {}
        for key in wanted:
            if key in rows:
                continue
            sc, name, seed = key
            job = EpisodeJob(sc, seed, controller=name if actors[name] is None else None)
            future = pool.submit(lambda env, n=name, j=job: play(env, actors[n], j, greedy=True))
            pending[future] = key
        for done, future in enumerate(as_completed(pending), 1):
            sc, name, seed = pending[future]
            ep = future.result()
            rows[(sc, name, seed)] = {
                "scenario": sc, "controller": name, "seed": seed,
                "return": float(ep.rewards.sum()),
                **{k: ep.metrics[k] for k in METRICS},
                "halted_per_junction": [v["mean_halted_vehicles"] for v in ep.agent_info.values()],
            }
            if done % 12 == 0 or done == len(pending):
                saved.write_text(json.dumps([rows[k] for k in wanted if k in rows], indent=1))
                print(f"{done}/{len(pending)} episodes", flush=True)
    result = [rows[k] for k in wanted]
    with open(a.out / "episodes.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(result[0].keys()))
        w.writeheader()
        w.writerows(result)
    (a.out / "summary.txt").write_text(table(result) + "\n")
    print(table(result))
    groups: dict[str, list[str]] = {}
    for name in actors:
        groups.setdefault(group_of(name), []).append(name)
    paired = []
    learned = [g for g in groups if g not in ("fixed_time", "actuated")]
    for group in learned:
        refs = ["fixed_time", "actuated"] + (["zero_shot"] if "zero_shot" in groups else [])
        refs += [g for g in learned if g < group]
        for ref in dict.fromkeys(r for r in refs if r != group):
            for metric, higher in PAIRED:
                for r in _group_vs_group(result, groups[group], groups[ref], metric, higher):
                    paired.append({**r, "group": group, "reference": ref})
    (a.out / "paired.json").write_text(json.dumps(paired, indent=1))
    (a.out / "paired.txt").write_text(format_paired(paired) + "\n")


if __name__ == "__main__":
    main()
