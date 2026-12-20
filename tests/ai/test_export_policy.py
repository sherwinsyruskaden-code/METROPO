import json
from pathlib import Path

import numpy as np
import torch

from metropo.export_policy import default_phase_cycle, export_actor, forward_numpy
from metropo.ppo import ActorCritic

ROOT = Path(__file__).resolve().parents[2]


def test_export_matches_torch_forward():
    torch.manual_seed(3)
    net = ActorCritic(28, 6)
    policy = export_actor(net, default_phase_cycle())
    rng = np.random.default_rng(0)
    for _ in range(10):
        obs = rng.random(28).astype(np.float32)
        with torch.no_grad():
            expected = net.actor(torch.as_tensor(obs)).numpy()
        assert np.allclose(forward_numpy(policy, obs), expected, atol=1e-5)
    assert len(policy["layers"]) == 3 and policy["n_actions"] == 6


def test_phase_cycle_matches_rl_config_and_network():
    cycle = default_phase_cycle()
    net = json.loads((ROOT / "configs/networks/four_way_intersection.json").read_text())
    assert sorted(cycle) == sorted(p["id"] for p in net["signal_phases"])


def test_committed_fixture_is_consistent():
    fx = json.loads((ROOT / "godot/tests/fixtures/policy_tiny.json").read_text())
    got = forward_numpy(fx, np.array(fx["test_obs"]))
    assert np.allclose(got, fx["expected_logits"], atol=1e-9)
