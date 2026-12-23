"""Phase 16 analysis, exactly as fixed in docs/architecture/VALIDATION_PROTOCOL.md.

    python experiments/phase16-validation/analyse.py        (repo root, after evaluate_all.sh)

Reads eval/episodes.json and writes results/analysis.json (all numbers), results/tables.md
(the tables of the report) and nothing else. Written before the evaluation existed.
"""
import argparse
import csv
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, "python")
from metropo.evaluate_city import HELDOUT_SCENARIOS, TRAIN_SCENARIOS  # noqa: E402
from metropo.statistics import (  # noqa: E402
    crossed_bootstrap,
    holm,
    permutation_p,
    score,
    sign_flip_p,
)

HERE = Path("experiments/phase16-validation")
SCENARIOS = [*TRAIN_SCENARIOS, *HELDOUT_SCENARIOS]
GROUPS = {
    "fixed_time": ["fixed_time"], "actuated": ["actuated"],
    "shared_ppo": ["zero_shot_s1", "zero_shot_s2", "zero_shot_s3"],
    "ippo": ["ippo_s4", "ippo_s5", "ippo_s6"], "mappo": ["mappo_s4", "mappo_s5", "mappo_s6"],
    "ippo_old": ["ippo_old_s1", "ippo_old_s2", "ippo_old_s3"],
    "mappo_old": ["mappo_old_s1", "mappo_old_s2", "mappo_old_s3"],
}
GROUPS["start"] = ["zero_shot_s1"]
GROUPS["ippo_all"] = GROUPS["ippo"] + GROUPS["ippo_old"]
GROUPS["mappo_all"] = GROUPS["mappo"] + GROUPS["mappo_old"]
TITLES = {
    "fixed_time": "Fixed-time", "actuated": "Actuated", "shared_ppo": "Shared PPO",
    "ippo": "Independent PPO", "mappo": "MAPPO", "ippo_old": "Independent PPO, old engine",
    "mappo_old": "MAPPO, old engine", "start": "Shared PPO, seed 1 (starting point)",
    "ippo_all": "Independent PPO, all 6 runs", "mappo_all": "MAPPO, all 6 runs",
}
METRICS = {
    "mean_travel_time_s": "Average travel time (s)",
    "mean_stopped_time_per_exited_s": "Average waiting time (s)",
    "throughput_vph": "Throughput (vehicles/h)",
    "mean_total_queue": "Average queue (vehicles)",
    "vehicles_unserved": "Unserved vehicles",
    "return": "Return",
}
COMPARISONS = [  # hypothesis, a, b
    ("H1", "mappo", "ippo"), ("H1, all runs", "mappo_all", "ippo_all"),
    ("H1, old engine", "mappo_old", "ippo_old"),
    ("H2", "ippo", "start"), ("H2", "mappo", "start"),
    ("H3", "ippo", "shared_ppo"), ("H3", "mappo", "shared_ppo"),
    ("context", "shared_ppo", "actuated"), ("context", "ippo", "actuated"),
    ("context", "mappo", "actuated"),
]
MAIN = ["fixed_time", "actuated", "shared_ppo", "ippo", "mappo"]


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--episodes", type=Path, default=HERE / "eval/episodes.json")
    p.add_argument("--out", type=Path, default=HERE / "results")
    a = p.parse_args()
    rows = json.loads(a.episodes.read_text())
    seeds = sorted({r["seed"] for r in rows})
    cell = {(r["scenario"], r["controller"], r["seed"]): r for r in rows}

    def cube(metric: str, controllers: list[str]) -> np.ndarray:
        """(training runs, scenarios, evaluation seeds)"""
        return np.array([[[cell[s, c, k][metric] for k in seeds] for s in SCENARIOS]
                         for c in controllers], dtype=float)

    reference = cube("return", ["fixed_time"])[0].mean(axis=1)[:, None]
    scores = {g: score(cube("return", names), reference) for g, names in GROUPS.items()}
    result: dict = {
        "episodes": len(rows), "evaluation_seeds": seeds,
        "collisions": {g: int(cube("collisions", n).sum()) for g, n in GROUPS.items()},
        "score": {g: {"mean": float(s.mean()), "per_run": s.mean(axis=(1, 2)).tolist(),
                      "per_scenario": dict(zip(SCENARIOS, s.mean(axis=(0, 2)).tolist(),
                                               strict=True)),
                      "trained_on": float(s[:, :7].mean()), "held_out": float(s[:, 7:].mean())}
                  for g, s in scores.items()},
        "metrics": {}, "comparisons": [], "per_scenario": [],
    }
    for g, names in GROUPS.items():
        result["metrics"][g] = {}
        for m in METRICS:
            x = cube(m, names)
            result["metrics"][g][m] = {
                "mean": float(x.mean()), "trained_on": float(x[:, :7].mean()),
                "held_out": float(x[:, 7:].mean()), "per_run": x.mean(axis=(1, 2)).tolist(),
                "per_scenario": dict(zip(SCENARIOS, x.mean(axis=(0, 2)).tolist(), strict=True))}
    for label, ga, gb in COMPARISONS:
        entry = {"hypothesis": label, "a": ga, "b": gb}
        for part, sel in [("all", slice(None)), ("trained_on", slice(0, 7)),
                          ("held_out", slice(7, None))]:
            x, y = scores[ga][:, sel].mean(axis=1), scores[gb][:, sel].mean(axis=1)
            d, lo, hi = crossed_bootstrap(x, y)
            entry[part] = {"difference": d, "ci95": [lo, hi]}
        x, y = scores[ga].mean(axis=(1, 2)), scores[gb].mean(axis=(1, 2))
        entry["permutation_p"] = permutation_p(x, y) if min(len(x), len(y)) >= 3 else None
        entry["runs"] = [len(x), len(y)]
        for m in list(METRICS)[:5]:
            d, lo, hi = crossed_bootstrap(cube(m, GROUPS[ga]).mean(axis=1),
                                          cube(m, GROUPS[gb]).mean(axis=1))
            entry[m] = {"difference": d, "ci95": [lo, hi]}
        result["comparisons"].append(entry)
        d = scores[ga].mean(axis=0) - scores[gb].mean(axis=0)      # scenarios x seeds
        adjusted = holm([sign_flip_p(row) for row in d])
        rng = np.random.default_rng(0)
        draws = d[:, rng.integers(0, len(seeds), (10_000, len(seeds)))].mean(axis=2)
        for i, s in enumerate(SCENARIOS):
            lo, hi = np.percentile(draws[i], [2.5, 97.5])
            result["per_scenario"].append({
                "a": ga, "b": gb, "scenario": s, "difference": float(d[i].mean()),
                "ci95": [float(lo), float(hi)], "p_holm": adjusted[i]})

    a.out.mkdir(parents=True, exist_ok=True)
    (a.out / "analysis.json").write_text(json.dumps(result, indent=1))
    (a.out / "tables.md").write_text(tables(result), encoding="utf-8")
    print(tables(result))


def tables(r: dict) -> str:
    def row(*cells: object) -> str:
        return "| " + " | ".join(str(c) for c in cells) + " |"

    def head(*cells: str) -> list[str]:
        return [row(*cells), "|" + "---|" * len(cells)]

    out = [f"Generated by `analyse.py` from {r['episodes']} episodes.", "",
           "### Mean over the 7 trained-on / 4 held-out scenarios", ""]
    out += head("Measure", *[TITLES[g] for g in MAIN])
    out.append(row("Score", *[f"{r['score'][g]['trained_on']:.3f} / {r['score'][g]['held_out']:.3f}"
                              for g in MAIN]))
    for m, title in METRICS.items():
        nd = 0 if m in ("throughput_vph", "vehicles_unserved", "return") else 1
        out.append(row(title, *[
            f"{r['metrics'][g][m]['trained_on']:.{nd}f} / {r['metrics'][g][m]['held_out']:.{nd}f}"
            for g in MAIN]))
    out.append(row("Collisions (total)", *[r["collisions"][g] for g in MAIN]))
    out += ["", "### Score of every training run (mean of all 11 scenarios)", ""]
    out += head("Controller", "Runs", "Mean", "Standard deviation between runs")
    for g in [*MAIN, "ippo_old", "mappo_old"]:
        v = np.array(r["score"][g]["per_run"])
        sd = f"{v.std(ddof=1):.3f}" if len(v) > 1 else "-"
        out.append(row(TITLES[g], ", ".join(f"{x:.3f}" for x in v), f"{v.mean():.3f}", sd))
    out += ["", "### Hypotheses: difference in score", ""]
    out += head("Test", "Comparison", "Runs", "Difference [95% interval]", "Held-out only",
                "Permutation p")
    for c in r["comparisons"]:
        def ci(e: dict) -> str:
            return f"{e['difference']:+.3f} [{e['ci95'][0]:+.3f}, {e['ci95'][1]:+.3f}]"
        pv = "-" if c["permutation_p"] is None else f"{c['permutation_p']:.3f}"
        out.append(row(c["hypothesis"], f"{TITLES[c['a']]} - {TITLES[c['b']]}",
                       f"{c['runs'][0]} v {c['runs'][1]}", ci(c["all"]), ci(c["held_out"]), pv))
    out += ["", "### The same comparisons on the traffic measures (difference [95% interval])", ""]
    names = list(METRICS)[:5]
    out += head("Comparison", *[METRICS[m] for m in names])
    for c in r["comparisons"]:
        out.append(row(f"{TITLES[c['a']]} - {TITLES[c['b']]}", *[
            f"{c[m]['difference']:+.1f} [{c[m]['ci95'][0]:+.1f}, {c[m]['ci95'][1]:+.1f}]"
            for m in names]))
    out += ["", "### Score per scenario", ""]
    out += head("Scenario", *[TITLES[g] for g in MAIN])
    for s in SCENARIOS:
        name = s.split("/")[-1] + (" (held out)" if s in HELDOUT_SCENARIOS else "")
        out.append(row(name, *[f"{abs(v) if abs(v) < 5e-4 else v:.3f}" for v in
                               (r["score"][g]["per_scenario"][s] for g in MAIN)]))
    out += ["", "### Scenarios with a Holm-adjusted p < 0.05 (better / worse, of 11)", ""]
    out += head("Comparison", "Better", "Worse", "Worse in")
    for _, ga, gb in COMPARISONS:
        sel = [x for x in r["per_scenario"] if (x["a"], x["b"]) == (ga, gb) and x["p_holm"] < 0.05]
        worse = [x["scenario"].split("/")[-1] for x in sel if x["difference"] < 0]
        out.append(row(f"{TITLES[ga]} v {TITLES[gb]}", len(sel) - len(worse), len(worse),
                       ", ".join(worse) or "-"))
    curves = []
    for run in sorted(HERE.glob("*_s?/progress.csv")):
        with open(run, newline="") as f:
            c = [float(x["mean_return"]) for x in csv.DictReader(f)]
        if len(c) >= 20:
            curves.append(row(run.parent.name, f"{np.mean(c[:10]):.0f}", f"{np.mean(c[-10:]):.0f}"))
    if curves:
        out += ["", "### Training return (sampled actions, random scenarios)", ""]
        out += head("Run", "First 10 updates", "Last 10 updates") + curves
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    main()
