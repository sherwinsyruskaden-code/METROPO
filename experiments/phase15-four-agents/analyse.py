"""Phase 15 analysis (run from the repo root after evaluate_city): writes eval/analysis.txt.

Written before any evaluation result existed, so the questions were not chosen to fit them:
1. How do the groups compare per demand group (trained on / held out)?
2. In how many scenarios does each paired interval exclude 0, and in which direction?
3. How far do the training seeds of one group differ?
4. Did training improve the training return?
5. Are the four actors of a run really different policies?
6. Which run goes into the app? Rule: best training return over the last 10 updates, never
   the evaluation result (that would be selection on the test set).
"""
import argparse
import csv
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, "python")
from metropo.city_rollout import EpisodeJob, NumpyActor, WorkerPool  # noqa: E402
from metropo.evaluate_city import HELDOUT_SCENARIOS, METRICS, TRAIN_SCENARIOS  # noqa: E402
from metropo.train import load_checkpoint  # noqa: E402

HERE = Path("experiments/phase15-four-agents")
GROUPS = ["ippo", "mappo"]
SEEDS = [1, 2, 3]
SHOWN = ["return", *[m for m in METRICS if m not in ("stops_per_exited", "collisions")]]


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--zero-shot", type=Path, default=Path("experiments/phase6-ppo/run4/last.pt"))
    a = p.parse_args()
    rows = json.loads((HERE / "eval/episodes.json").read_text())
    out: list[str] = []

    def runs(group: str) -> list[str]:
        return [f"{group}_s{s}" for s in SEEDS] if group in GROUPS else [group]

    def mean(names: list[str], scenarios: list[str], metric: str) -> float:
        return float(np.mean([r[metric] for r in rows
                              if r["controller"] in names and r["scenario"] in scenarios]))

    names = ["fixed_time", "actuated", "zero_shot", *GROUPS]
    for title, scenarios in [("trained-on demand", TRAIN_SCENARIOS),
                             ("held-out demand", HELDOUT_SCENARIOS)]:
        out.append(f"== {title}: mean over {len(scenarios)} scenarios x 6 seeds ==")
        out.append(f"{'metric':<32}" + "".join(f"{n:>12}" for n in names))
        for m in SHOWN:
            out.append(f"{m:<32}" + "".join(f"{mean(runs(n), scenarios, m):>12.1f}"
                                            for n in names))
        out.append("")
    out.append(f"episodes: {len(rows)}, collisions: {sum(r['collisions'] for r in rows)}\n")

    paired = json.loads((HERE / "eval/paired.json").read_text())
    lower_better = {"mean_travel_time_s", "mean_stopped_time_per_exited_s", "vehicles_unserved",
                    "mean_total_queue"}
    out.append("== scenarios (of 11) where the paired 95% interval excludes 0: better/worse ==")
    pairs = dict.fromkeys((r["group"], r["reference"]) for r in paired)
    metrics = list(dict.fromkeys(r["metric"] for r in paired))
    out.append(f"{'comparison':<24}" + "".join(f"{m[:14]:>16}" for m in metrics))
    for g, ref in pairs:
        cells = []
        for m in metrics:
            sel = [r for r in paired if (r["group"], r["reference"], r["metric"]) == (g, ref, m)]
            sign = -1 if m in lower_better else 1
            better = sum(min(sign * c for c in r["ci95"]) > 0 for r in sel)
            worse = sum(max(sign * c for c in r["ci95"]) < 0 for r in sel)
            cells.append(f"{better}/{worse}")
        out.append(f"{g + ' vs ' + ref:<24}" + "".join(f"{c:>16}" for c in cells))

    out.append("\n== return per training seed (mean over all 11 scenarios) ==")
    every = [*TRAIN_SCENARIOS, *HELDOUT_SCENARIOS]
    for g in GROUPS:
        v = [mean([n], every, "return") for n in runs(g)]
        out.append(f"{g:<8}" + "".join(f"{x:>10.0f}" for x in v)
                   + f"   std {np.std(v, ddof=1):.0f}")

    out.append("\n== training return, first 10 and last 10 of 50 updates (sampled actions) ==")
    last: dict[str, float] = {}
    for g in GROUPS:
        for n in runs(g):
            with open(HERE / n / "progress.csv", newline="") as f:
                curve = [float(r["mean_return"]) for r in csv.DictReader(f)]
            last[n] = float(np.mean(curve[-10:]))
            out.append(f"{n:<10}{np.mean(curve[:10]):>10.0f}{last[n]:>10.0f}"
                       f"  ({len(curve)} updates)")
    out.append("chosen for the app: " + ", ".join(
        f"{g}: {max(runs(g), key=lambda n: last[n])}" for g in GROUPS))

    # Same observations for every actor: one medium episode driven by the zero-shot policy.
    base = NumpyActor(load_checkpoint(a.zero_shot))
    with WorkerPool("grid2x2", 1) as pool:
        ids = pool.agent_ids
        ep = pool.play([base] * len(ids), [EpisodeJob("medium_balanced", 999)], greedy=True)[0]
    obs = ep.obs.reshape(-1, ep.obs.shape[-1])
    start = np.array([base.greedy(o) for o in obs])
    out.append(f"\n== share of {len(obs)} identical observations with a different greedy action ==")
    out.append("(from start = against the common warm start; between = mean over pairs of actors)")
    for g in GROUPS:
        for n in runs(g):
            acts = []
            for i in ids:
                actor = NumpyActor(load_checkpoint(HERE / n / f"last_{i}.pt"))
                acts.append(np.array([actor.greedy(o) for o in obs]))
            between = [np.mean(acts[i] != acts[j]) for i in range(len(ids)) for j in range(i)]
            out.append(f"{n:<10}from start " + " ".join(f"{np.mean(x != start):.0%}" for x in acts)
                       + f"   between {np.mean(between):.0%} (min {min(between):.0%})")
    text = "\n".join(out) + "\n"
    (HERE / "eval/analysis.txt").write_text(text)
    print(text)


if __name__ == "__main__":
    main()
