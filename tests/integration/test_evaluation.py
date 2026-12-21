"""Evaluation determinism and reproduction of recorded results (needs Godot)."""

import csv
from pathlib import Path

import pytest

from metropo.evaluate import CORRIDOR_SCENARIOS, HELDOUT_SCENARIOS, SCENARIOS, run_episode

pytestmark = pytest.mark.godot

ROOT = Path(__file__).resolve().parents[2]
RECORDED = ROOT / "experiments" / "phase6-ppo" / "eval_run4" / "episodes.csv"
CHECKPOINT = ROOT / "experiments" / "phase6-ppo" / "run4" / "last.pt"


def recorded(scenario, controller, seed):
    with open(RECORDED, newline="") as f:
        for r in csv.DictReader(f):
            if (r["scenario"], r["controller"], r["seed"]) == (scenario, controller, str(seed)):
                return r
    raise KeyError((scenario, controller, seed))


def test_scenarios_list_matches_files():
    files = sorted(p.stem for p in (ROOT / "configs" / "scenarios").glob("*.json"))
    assert sorted([*SCENARIOS, *CORRIDOR_SCENARIOS, *HELDOUT_SCENARIOS]) == files


def test_baseline_episode_is_deterministic(env):
    a = run_episode(env, "light_balanced", 1000, "actuated")
    b = run_episode(env, "light_balanced", 1000, "actuated")
    assert a == b


@pytest.mark.parametrize("controller", ["actuated", "fixed_time"])
def test_recorded_baseline_numbers_reproduce_exactly(env, controller):
    rec = recorded("rush_profile", controller, 1000)
    now = run_episode(env, "rush_profile", 1000, controller)
    assert now["throughput_vph"] == pytest.approx(float(rec["throughput_vph"]))
    assert now["mean_travel_time_s"] == pytest.approx(float(rec["mean_travel_time_s"]))
    assert now["return"] == pytest.approx(float(rec["return"]), rel=1e-6)


@pytest.mark.skipif(not CHECKPOINT.exists(), reason="trained checkpoint not available locally")
def test_recorded_ppo_numbers_reproduce(env):
    from metropo.train import load_checkpoint

    net = load_checkpoint(CHECKPOINT)
    rec = recorded("rush_profile", "ppo", 1000)
    now = run_episode(env, "rush_profile", 1000, None, lambda o: net.act(o, greedy=True)[0])
    assert now["return"] == pytest.approx(float(rec["return"]), rel=1e-6)
    assert now["throughput_vph"] == pytest.approx(float(rec["throughput_vph"]))
