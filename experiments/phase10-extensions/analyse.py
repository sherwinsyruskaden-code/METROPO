"""Phase 10 tables from the two evaluations (run from the repository root).

Differences are paired over the 6 evaluation seeds after averaging each group's 3 training seeds.
"""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, "python")
from metropo.evaluate import bootstrap_ci  # noqa: E402

BASE = Path("experiments/phase10-extensions")
CONTROLLERS = ["fixed_time", "actuated", "zero_shot", "indep", "mappo", "mappo_lowlr"]
METRICS = [
    "return", "mean_travel_time_s", "mean_stopped_time_per_exited_s", "throughput_vph",
    "vehicles_unserved", "mean_total_queue", "max_total_queue", "blocked_exit_s",
]
PAIRS = [
    ("zero_shot", "actuated"), ("zero_shot", "fixed_time"), ("mappo_lowlr", "mappo"),
    ("mappo_lowlr", "zero_shot"), ("mappo_lowlr", "actuated"), ("mappo", "zero_shot"),
    ("indep", "zero_shot"), ("mappo", "indep"),
]
out: list[str] = []
for part in ("eval_heldout", "eval_trained"):
    rows = json.loads((BASE / part / "episodes.json").read_text())
    index = {(r["scenario"], r["controller"], r["seed"]): r for r in rows}
    scenarios = list(dict.fromkeys(r["scenario"] for r in rows))
    seeds = sorted({r["seed"] for r in rows})

    def series(scenario, controller, metric, index=index, seeds=seeds):
        single = controller in ("fixed_time", "actuated", "zero_shot")
        names = [controller] if single else [f"{controller}_s{k}" for k in (1, 2, 3)]
        return np.array([
            np.mean([index[scenario, n, s][metric] for n in names]) for s in seeds
        ])

    out.append(f"##### {part}: {len(rows)} episodes, seeds {seeds}, "
               f"collisions {sum(r['collisions'] for r in rows)}")
    for metric in METRICS:
        out.append(f"\n{metric:<32}" + "".join(f"{c:>13}" for c in CONTROLLERS))
        for sc in scenarios:
            vals = "".join(f"{series(sc, c, metric).mean():>13.1f}" for c in CONTROLLERS)
            out.append(f"{sc:<32}{vals}")
    for metric in ("return", "throughput_vph", "vehicles_unserved"):
        out.append(f"\npaired difference in {metric}: mean [95% CI], * = excludes 0")
        for a, b in PAIRS:
            cells = []
            for sc in scenarios:
                d = series(sc, a, metric) - series(sc, b, metric)
                lo, hi = bootstrap_ci(d)
                star = "*" if lo > 0 or hi < 0 else " "
                cells.append(f"{d.mean():.0f} [{lo:.0f},{hi:.0f}]{star}")
            out.append(f"{a + ' - ' + b:<26}" + "".join(f"{c:>25}" for c in cells))
    out.append("\nreturn per training run (between-run spread)")
    for g in CONTROLLERS[3:]:
        for k in (1, 2, 3):
            cells = [np.mean([index[sc, f"{g}_s{k}", s]["return"] for s in seeds])
                     for sc in scenarios]
            out.append(f"{g}_s{k:<20}" + "".join(f"{c:>13.0f}" for c in cells))
    out.append("")
text = "\n".join(out)
(BASE / "analysis.txt").write_text(text + "\n")
print(text)
