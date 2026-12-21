"""Phase 8 results must stay reproducible after later engine changes (needs Godot).

Re-runs recorded episodes of experiments/phase8-corridor/eval (no spill-back) and demands
identical numbers; the PPO row is checked only if its (git-ignored) checkpoints exist.
"""

import json
from pathlib import Path

import pytest

from metropo.env import MultiAgentEnv
from metropo.evaluate_multi import run_episode

pytestmark = pytest.mark.godot
ROOT = Path(__file__).resolve().parents[2]
RECORD = ROOT / "experiments" / "phase8-corridor" / "eval" / "episodes.json"
CKPT = ROOT / "experiments" / "phase8-corridor" / "run1"


@pytest.fixture(scope="module")
def env():
    e = MultiAgentEnv(config="corridor3")
    yield e
    e.close()


def recorded(controller, scenario="medium_balanced", seed=1000):
    rows = json.loads(RECORD.read_text())
    return next(
        r for r in rows
        if r["controller"] == controller and r["scenario"] == scenario and r["seed"] == seed
    )


def assert_same_recorded_metrics(new, old):
    # blocked_exit_s was added after Phase 8; without spill-back it must be exactly 0.
    assert new["blocked_exit_s"] == 0
    assert {k: new[k] for k in old if k in new} == {k: old[k] for k in old if k in new}
    assert set(old) - set(new) <= {"controller", "scenario", "seed"}


@pytest.mark.parametrize("controller", ["fixed_time", "actuated"])
def test_baseline_rows_reproduce(env, controller):
    old = recorded(controller)
    new = run_episode(env, "medium_balanced", 1000, controller, None)
    assert_same_recorded_metrics(new, old)


@pytest.mark.skipif(not (CKPT / "last_I2.pt").exists(), reason="Phase 8 checkpoints not present")
def test_independent_ppo_row_reproduces(env):
    from metropo.train import load_checkpoint

    pol = {
        i: (lambda net: (lambda obs: net.act(obs, greedy=True)[0]))(
            load_checkpoint(CKPT / f"last_{i}.pt")
        )
        for i in env.agent_ids
    }
    old = recorded("ppo_independent")
    new = run_episode(env, "medium_balanced", 1000, None, pol)
    assert_same_recorded_metrics(new, old)
