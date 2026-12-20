"""Measure environment throughput (decisions/s, simulated seconds per wall second)."""

import json
import sys
import time

import numpy as np

from metropo import MetropoEnv

scenario = sys.argv[1] if len(sys.argv) > 1 else "medium_balanced"
rounds = 3
with MetropoEnv(scenario=scenario) as env:
    t0 = time.perf_counter()
    for _ in range(200):
        env._client.request({"cmd": "hello"})
    rtt_ms = (time.perf_counter() - t0) / 200 * 1000
    rng = np.random.default_rng(0)
    decisions = 0
    t0 = time.perf_counter()
    for r in range(rounds):
        env.reset(seed=r + 1)
        done = False
        while not done:
            _, _, term, trunc, _ = env.step(env.action_space.sample(rng))
            decisions += 1
            done = term or trunc
    wall = time.perf_counter() - t0
sim_s = decisions * env.spec["decision_interval_s"]
print(
    json.dumps(
        {
            "scenario": scenario,
            "episodes": rounds,
            "decisions": decisions,
            "wall_s": round(wall, 2),
            "decisions_per_s": round(decisions / wall, 1),
            "sim_s_per_wall_s": round(sim_s / wall, 1),
            "hello_roundtrip_ms": round(rtt_ms, 2),
        },
        indent=2,
    )
)
