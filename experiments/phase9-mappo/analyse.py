"""Extra Phase 9 analysis from eval/episodes.csv (run from the repo root).

Adds what paired.txt does not contain: zero-shot vs the baselines, maximum queue, and a
reward-exploitation check (does a low travel time come with fewer vehicles served?).
"""
import csv
import sys
from collections import defaultdict

import numpy as np

sys.path.insert(0, "python")
from metropo.evaluate import bootstrap_ci  # noqa: E402

rows = list(csv.DictReader(open("experiments/phase9-mappo/eval/episodes.csv")))
M = ["return", "mean_travel_time_s", "throughput_vph", "vehicles_unserved", "max_total_queue"]
data = defaultdict(dict)  # (scenario, controller) -> seed -> row
for r in rows:
    data[(r["scenario"], r["controller"])][int(r["seed"])] = r
scen = sorted({k[0] for k in data})


def series(s, c, m):
    d = data[(s, c)]
    return np.array([float(d[k][m]) for k in sorted(d)])


def group(s, g, m):  # mean over the 3 training seeds, per evaluation seed
    return np.mean([series(s, f"{g}_s{i}", m) for i in (1, 2, 3)], axis=0)


def get(s, c, m):
    return group(s, c, m) if c in ("indep", "mappo") else series(s, c, m)


out = []
for a, b in [("zero_shot", "actuated"), ("zero_shot", "fixed_time"), ("actuated", "fixed_time")]:
    out.append(f"\n== {a} minus {b} (paired over 6 evaluation seeds, mean [95% CI]) ==")
    for s in scen:
        cells = []
        for m in M:
            d = get(s, a, m) - get(s, b, m)
            lo, hi = bootstrap_ci(d)
            cells.append(f"{m[:12]} {d.mean():8.1f} [{lo:7.1f},{hi:7.1f}]")
        out.append(f"{s:18s} " + " | ".join(cells))

out.append("\n== max queue (vehicles, mean over eval seeds; groups = mean of 3 training seeds) ==")
for s in scen:
    out.append(f"{s:18s} " + "  ".join(
        f"{c}={get(s, c, 'max_total_queue').mean():5.1f}"
        for c in ("fixed_time", "actuated", "zero_shot", "indep", "mappo")))

out.append("\n== exploitation check: travel time vs vehicles served, per training run ==")
out.append("(low travel time with low throughput = serving fewer vehicles)")
for g in ("indep", "mappo"):
    for i in (1, 2, 3):
        c = f"{g}_s{i}"
        t = np.mean([series(s, c, "mean_travel_time_s").mean() for s in scen])
        th = np.mean([series(s, c, "throughput_vph").mean() for s in scen])
        un = np.mean([series(s, c, "vehicles_unserved").mean() for s in scen])
        out.append(f"{c:9s} travel {t:5.1f} s  throughput {th:6.0f} vph  unserved {un:5.0f}")
for c in ("fixed_time", "actuated", "zero_shot"):
    t = np.mean([series(s, c, "mean_travel_time_s").mean() for s in scen])
    th = np.mean([series(s, c, "throughput_vph").mean() for s in scen])
    un = np.mean([series(s, c, "vehicles_unserved").mean() for s in scen])
    out.append(f"{c:9s} travel {t:5.1f} s  throughput {th:6.0f} vph  unserved {un:5.0f}")
coll = sum(int(r["collisions"]) for r in rows)
out.append(f"\ncollisions in all {len(rows)} episodes: {coll}")
text = "\n".join(out)
open("experiments/phase9-mappo/eval/analysis.txt", "w").write(text + "\n")
print(text)
