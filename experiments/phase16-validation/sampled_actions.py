"""Exploratory, NOT part of the protocol: added after the results were known.

Training samples actions from the policy; the evaluation takes the most likely action. This
repeats part of the evaluation (first two traffic seeds, new runs and their starting point)
with sampled actions, to see whether that choice explains the results.

    python experiments/phase16-validation/sampled_actions.py       (repo root, needs METROPO_GODOT)

Writes results/sampled_actions.json.
"""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, "python")
from metropo.city_rollout import EpisodeJob, NumpyActor, WorkerPool, play  # noqa: E402
from metropo.train import load_checkpoint  # noqa: E402

HERE = Path("experiments/phase16-validation")
SEEDS = [2000, 2001]
RUNS = [f"{a}_s{s}" for a in ("ippo", "mappo") for s in (4, 5, 6)]


def main() -> None:
    rows = json.loads((HERE / "eval/episodes.json").read_text())
    known = {(r["controller"], r["scenario"], r["seed"]): r["return"] for r in rows}
    scenarios = list(dict.fromkeys(r["scenario"] for r in rows))
    out = HERE / "results/sampled_actions.json"
    with WorkerPool("grid2x2", 6) as pool:
        start = NumpyActor(load_checkpoint(Path("experiments/phase6-ppo/run4/last.pt")))
        actors = {"zero_shot_s1": [start] * 4}
        for run in RUNS:
            actors[run] = [NumpyActor(load_checkpoint(HERE / run / f"last_{i}.pt"))
                           for i in pool.agent_ids]
        jobs = {}
        for name, group in actors.items():
            for k, sc in enumerate(scenarios):
                for seed in SEEDS:
                    job = EpisodeJob(sc, seed, sampling_seed=seed * 100 + k)
                    jobs[name, sc, seed] = pool.submit(
                        lambda env, g=group, j=job: play(env, g, j, greedy=False))
        sampled = {key: float(f.result().rewards.sum()) for key, f in jobs.items()}

    def score(returns: dict, name: str) -> float:
        parts = []
        for sc in scenarios:
            fixed = np.mean([known["fixed_time", sc, s] for s in SEEDS])
            parts.append(1 - np.mean([returns[name, sc, s] for s in SEEDS]) / fixed)
        return float(np.mean(parts))

    result = {n: {"greedy": score(known, n), "sampled": score(sampled, n)} for n in actors}
    out.write_text(json.dumps({"seeds": SEEDS, "score": result}, indent=2) + "\n")
    for n, r in result.items():
        print(f"{n:14} greedy {r['greedy']:+.3f}  sampled {r['sampled']:+.3f}")


if __name__ == "__main__":
    main()
