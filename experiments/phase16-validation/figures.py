"""Draws the report figures as SVG from results/analysis.json and the progress files.

    python experiments/phase16-validation/figures.py        (repo root, after analyse.py)

Standard library and NumPy only. Every number drawn is read from the experiment records.
"""
import argparse
import csv
import json
from html import escape
from pathlib import Path

import numpy as np

HERE = Path("experiments/phase16-validation")
INK, MUTED, GRID, PAPER = "#191919", "#666666", "#e4e4e4", "#ffffff"
# Colour belongs to the controller and never changes. Baselines are neutral.
COLOR = {"fixed_time": "#b4b4b4", "actuated": "#6e6e6e", "shared_ppo": "#257de0",
         "ippo": "#f47230", "mappo": "#00b894"}
NAME = {"fixed_time": "Fixed-time", "actuated": "Actuated", "shared_ppo": "Shared PPO",
        "ippo": "Independent PPO", "mappo": "MAPPO"}
MAIN = list(NAME)
SCENARIO = {
    "light_balanced": "Light", "medium_balanced": "Medium", "heavy_balanced": "Heavy",
    "ns_dominant": "North-south dominant", "rush_profile": "Rush hour",
    "grid2x2/hotspot_nw": "Hotspot north-west", "grid2x2/tidal_ew": "East-west tide",
    "pulse_surge": "Pulse surge *", "left_turn_heavy": "Many left turns *",
    "grid2x2/hotspot_se": "Hotspot south-east *", "grid2x2/diagonal_cross": "Diagonal crossing *",
}


class Svg:
    def __init__(self, w: int, h: int, title: str, subtitle: str) -> None:
        self.w, self.h = w, h
        self.parts = [
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" '
            f'height="{h}" font-family="Segoe UI, Helvetica, Arial, sans-serif" role="img" '
            f'aria-label="{escape(title)}">',
            f'<rect width="{w}" height="{h}" fill="{PAPER}"/>']
        self.text(24, 32, title, 17, INK, weight=600)
        for i, line in enumerate(subtitle.split("\n")):
            self.text(24, 53 + 17 * i, line, 12.5, MUTED)

    def text(self, x: float, y: float, s: str, size: float = 12, fill: str = INK,
             anchor: str = "start", weight: int = 400) -> None:
        self.parts.append(f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" fill="{fill}" '
                          f'text-anchor="{anchor}" font-weight="{weight}">{escape(s)}</text>')

    def line(self, x1: float, y1: float, x2: float, y2: float, color: str = GRID,
             width: float = 1, dash: str = "") -> None:
        d = f' stroke-dasharray="{dash}"' if dash else ""
        self.parts.append(f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" '
                          f'stroke="{color}" stroke-width="{width}"{d}/>')

    def dot(self, x: float, y: float, color: str, r: float = 5, hollow: bool = False) -> None:
        fill, stroke = (PAPER, color) if hollow else (color, PAPER)
        self.parts.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{fill}" '
                          f'stroke="{stroke}" stroke-width="2"/>')

    def bar(self, x: float, y: float, w: float, h: float, color: str) -> None:
        r = min(4.0, w)
        self.parts.append(f'<path d="M{x:.1f},{y:.1f}h{w - r:.1f}q{r},0 {r},{r}v{h - 2 * r:.1f}'
                          f'q0,{r} -{r},{r}h-{w - r:.1f}z" fill="{color}"/>')

    def path(self, xs: np.ndarray, ys: np.ndarray, color: str, width: float = 2,
             opacity: float = 1) -> None:
        d = "M" + "L".join(f"{x:.1f},{y:.1f}" for x, y in zip(xs, ys, strict=True))
        self.parts.append(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" '
                          f'stroke-linejoin="round" stroke-linecap="round" opacity="{opacity}"/>')

    def save(self, path: Path) -> None:
        path.write_text("\n".join([*self.parts, "</svg>"]) + "\n", encoding="utf-8")


def x_axis(s: Svg, lo: float, hi: float, step: float, x0: float, x1: float, top: float,
           bottom: float, fmt: str, title: str):
    def at(v: float) -> float:
        return x0 + (v - lo) / (hi - lo) * (x1 - x0)
    for v in np.arange(np.ceil(lo / step - 1e-9) * step, hi + 1e-9, step):
        s.line(at(v), top, at(v), bottom)
        s.text(at(v), bottom + 17, format(round(v, 6) + 0.0, fmt).replace("+0.0", "0"), 11.5, MUTED,
               "middle")
    s.text((x0 + x1) / 2, bottom + 38, title, 12, MUTED, "middle")
    return at


def legend(s: Svg, x: float, y: float, groups: list[str]) -> None:
    for g in groups:
        s.dot(x, y - 4, COLOR[g])
        s.text(x + 11, y, NAME[g], 12.5)
        x += 34 + 7.2 * len(NAME[g])


def nice(values: list[float]) -> tuple[float, float]:
    pad = 0.05
    return (np.floor((min(values) - pad) * 10) / 10, np.ceil((max(values) + pad) * 10) / 10)


def fig_runs(r: dict, out: Path) -> None:
    rows = [("fixed_time", "Fixed-time", COLOR["fixed_time"], False),
            ("actuated", "Actuated", COLOR["actuated"], False),
            ("shared_ppo", "Shared PPO (1 junction, reused)", COLOR["shared_ppo"], False),
            ("ippo", "Independent PPO, new runs", COLOR["ippo"], False),
            ("mappo", "MAPPO, new runs", COLOR["mappo"], False),
            ("ippo_old", "Independent PPO, Phase 15 runs", COLOR["ippo"], True),
            ("mappo_old", "MAPPO, Phase 15 runs", COLOR["mappo"], True)]
    s = Svg(860, 400, "Overall score of every training run",
            "Share of fixed-time's waiting that is removed, mean of 11 traffic scenarios. "
            "One dot per training run,\ntick = mean of the group. Hollow dots: trained before "
            "the engine fix.")
    values = [v for g, *_ in rows for v in r["score"][g]["per_run"]]
    lo, hi = nice(values)
    at = x_axis(s, lo, hi, 0.1, 270, 800, 90, 340, ".1f", "Score (higher is better)")
    for i, (g, label, color, hollow) in enumerate(rows):
        y = 108 + i * 35
        s.text(256, y + 4, label, 12.5, INK, "end")
        runs = r["score"][g]["per_run"]
        if len(runs) > 1:
            m = at(float(np.mean(runs)))
            s.line(m, y - 12, m, y + 12, INK, 2)
        for v in runs:
            s.dot(at(v), y, color, 6 if not hollow else 5, hollow)
        s.text(812, y + 4, f"{round(np.mean(runs), 2) + 0.0:.2f}", 12.5, INK)
    s.save(out / "score_per_run.svg")


def fig_scenarios(r: dict, out: Path) -> None:
    groups = ["actuated", "shared_ppo", "ippo", "mappo"]
    s = Svg(860, 560, "Score per traffic scenario",
            "Fixed-time = 0. Means over training runs and 10 traffic seeds. * = never used in "
            "training.")
    values = [r["score"][g]["per_scenario"][k] for g in groups for k in SCENARIO]
    lo, hi = nice([*values, 0.0])
    legend(s, 230, 82, groups)
    at = x_axis(s, lo, hi, 0.2, 220, 830, 98, 502, ".1f", "Score (higher is better)")
    s.line(at(0), 98, at(0), 502, MUTED, 1.5, "6 4")
    for i, (k, label) in enumerate(SCENARIO.items()):
        y = 116 + i * 36.5
        v = {g: r["score"][g]["per_scenario"][k] for g in groups}
        s.text(206, y + 4, label, 12.5, INK, "end")
        s.line(at(min(v.values())), y, at(max(v.values())), y, "#c8c8c8", 2)
        for j, g in enumerate(groups):      # small vertical offsets keep equal values visible
            s.dot(at(v[g]), y - 6 + 4 * j, COLOR[g], 5)
    s.save(out / "score_per_scenario.svg")


def fig_metrics(r: dict, out: Path) -> None:
    panels = [("mean_travel_time_s", "Average travel time (s)", "lower is better"),
              ("mean_stopped_time_per_exited_s", "Average waiting time (s)", "lower is better"),
              ("throughput_vph", "Throughput (vehicles/h)", "higher is better"),
              ("mean_total_queue", "Average queue (vehicles)", "lower is better"),
              ("vehicles_unserved", "Unserved vehicles", "lower is better")]
    s = Svg(860, 470, "Traffic measures", "Means over 11 scenarios, 10 traffic seeds and all "
            "training runs of a controller. Bars start at zero.")
    for i, (m, title, note) in enumerate(panels):
        x, y = 24 + (i % 3) * 280, 88 + (i // 3) * 190
        s.text(x, y, title, 13, INK, weight=600)
        s.text(x, y + 16, note, 11.5, MUTED)
        values = {g: r["metrics"][g][m]["mean"] for g in MAIN}
        top = max(values.values())
        for j, g in enumerate(MAIN):
            yy = y + 28 + j * 25
            s.text(x + 102, yy + 13, NAME[g], 11.5, INK, "end")
            w = 105 * values[g] / top
            s.bar(x + 108, yy, w, 18, COLOR[g])
            s.text(x + 114 + w, yy + 13, f"{values[g]:.0f}", 11.5)
    s.save(out / "traffic_measures.svg")


def fig_tests(r: dict, out: Path) -> None:
    wanted = [("H1", "mappo", "ippo", "MAPPO - Independent PPO (new runs)"),
              ("H1, all runs", "mappo_all", "ippo_all", "MAPPO - Independent PPO (6 runs each)"),
              ("H2", "ippo", "start", "Independent PPO - its starting point"),
              ("H2", "mappo", "start", "MAPPO - its starting point"),
              ("H3", "ippo", "shared_ppo", "Independent PPO - Shared PPO (3 seeds)"),
              ("H3", "mappo", "shared_ppo", "MAPPO - Shared PPO (3 seeds)")]
    items = []
    for h, a, b, label in wanted:
        c = next(x for x in r["comparisons"] if (x["hypothesis"], x["a"], x["b"]) == (h, a, b))
        items.append((label, c["all"]["difference"], *c["all"]["ci95"]))
    s = Svg(860, 370, "Tests of the three hypotheses",
            "Difference in score with 95% bootstrap interval over training runs and traffic "
            "seeds. Right of zero: the\nfirst controller is better.")
    lo, hi = nice([v for i in items for v in i[1:]] + [0.0])
    at = x_axis(s, lo, hi, 0.1, 320, 740, 90, 310, "+.1f", "Difference in score")
    s.line(at(0), 90, at(0), 310, MUTED, 1.5, "6 4")
    for i, (label, d, a, b) in enumerate(items):
        y = 110 + i * 36
        s.text(306, y + 4, label, 12.5, INK, "end")
        s.line(at(a), y, at(b), y, INK, 2)
        s.dot(at(d), y, INK, 6)
        s.text(752, y + 4, f"{d:+.3f}", 12.5)
    s.save(out / "hypothesis_tests.svg")


def fig_training(out: Path, runs: Path) -> None:
    data = {}
    for g in ("ippo", "mappo"):
        for p in sorted(runs.glob(f"{g}_s?/progress.csv")):
            with open(p, newline="") as f:
                data[p.parent.name] = [float(x["mean_return"]) for x in csv.DictReader(f)]
    if not data:
        return
    s = Svg(860, 380, "Training return",
            "Return per update (thin) and its 10-update moving average (thick), one line per "
            "training run. Every update\nuses 6 of the 7 scenarios, so single updates are noisy.")
    every = [v for c in data.values() for v in c]
    lo, hi = np.floor(min(every) / 1000) * 1000, 0.0
    for i, g in enumerate(("ippo", "mappo")):
        x0, x1, top, bottom = 78 + i * 400, 440 + i * 400, 110, 320

        def ax(u: np.ndarray, x0: float = x0, x1: float = x1) -> np.ndarray:
            return x0 + (u - 1) / 49 * (x1 - x0)

        def ay(v: np.ndarray, top: float = top, bottom: float = bottom) -> np.ndarray:
            return bottom - (np.asarray(v) - lo) / (hi - lo) * (bottom - top)
        s.text(x0, 100, NAME[g], 13, INK, weight=600)
        for v in np.arange(lo, hi + 1, 1000):
            s.line(x0, float(ay(v)), x1, float(ay(v)))
            if i == 0:
                s.text(x0 - 8, float(ay(v)) + 4, f"{v:,.0f}", 11.5, MUTED, "end")
        for u in (1, 10, 20, 30, 40, 50):
            s.text(float(ax(np.array(u))), bottom + 17, str(u), 11.5, MUTED, "middle")
        s.text((x0 + x1) / 2, bottom + 38, "Update (6 episodes each)", 12, MUTED, "middle")
        for name, c in data.items():
            if name.startswith(g):
                u = np.arange(1, len(c) + 1)
                s.path(ax(u), ay(np.array(c)), COLOR[g], 1, 0.3)
                if len(c) >= 10:
                    s.path(ax(u[9:]), ay(np.convolve(c, np.ones(10) / 10, "valid")), COLOR[g])
    s.save(out / "training_return.svg")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--results", type=Path, default=HERE / "results/analysis.json")
    p.add_argument("--runs", type=Path, default=HERE)
    p.add_argument("--out", type=Path, default=Path("docs/report/figures"))
    a = p.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    r = json.loads(a.results.read_text())
    fig_runs(r, a.out)
    fig_scenarios(r, a.out)
    fig_metrics(r, a.out)
    fig_tests(r, a.out)
    fig_training(a.out, a.runs)


if __name__ == "__main__":
    main()
