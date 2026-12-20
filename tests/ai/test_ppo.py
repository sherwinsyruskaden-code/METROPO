"""PPO building blocks (no simulator needed) plus a short end-to-end training smoke test."""

import json
from pathlib import Path

import numpy as np
import pytest
import torch

from metropo.ppo import ActorCritic, PPOConfig, compute_gae, ppo_update

ROOT = Path(__file__).resolve().parents[2]


def test_gae_matches_hand_calculation():
    rewards = np.array([1.0, 1.0, 1.0])
    values = np.array([0.5, 0.5, 0.5])
    adv, ret = compute_gae(rewards, values, last_value=2.0, gamma=0.5, lam=1.0)
    # lam=1 -> advantage = discounted return-to-go (with bootstrap) - value
    expected_ret = [1 + 0.5 * (1 + 0.5 * (1 + 0.5 * 2.0))] + [1 + 0.5 * (1 + 0.5 * 2.0)] * 0
    assert ret[0] == pytest.approx(expected_ret[0])
    assert ret[2] == pytest.approx(1 + 0.5 * 2.0)
    assert adv == pytest.approx(ret - values)


def test_gae_lambda_zero_is_td_error():
    adv, _ = compute_gae(np.array([1.0, 2.0]), np.array([0.0, 1.0]), 3.0, gamma=0.9, lam=0.0)
    assert adv[0] == pytest.approx(1.0 + 0.9 * 1.0 - 0.0)
    assert adv[1] == pytest.approx(2.0 + 0.9 * 3.0 - 1.0)


def test_network_shapes_and_act():
    torch.manual_seed(0)
    net = ActorCritic(28, 6)
    obs = np.random.default_rng(0).random(28).astype(np.float32)
    a, logp, v = net.act(obs)
    assert 0 <= a < 6 and logp < 0 and isinstance(v, float)
    assert net.act(obs, greedy=True)[0] == net.act(obs, greedy=True)[0]
    d = net.dist(torch.zeros(5, 28))
    assert d.probs.shape == (5, 6)
    # near-uniform initial policy (small output gain)
    assert float(d.entropy().mean()) > 0.99 * np.log(6)


def _toy_batch(net, n=240, seed=0):
    """Bandit: action 2 is always rewarded. PPO must raise its probability."""
    g = torch.Generator().manual_seed(seed)
    obs = torch.rand(n, 28, generator=g)
    with torch.no_grad():
        d = net.dist(obs)
        act = d.sample()
        logp = d.log_prob(act)
    ret = (act == 2).float()
    return {"obs": obs, "act": act, "logp": logp, "adv": ret - ret.mean(), "ret": ret}


def test_update_improves_policy_and_is_deterministic():
    def run():
        torch.manual_seed(1)
        net = ActorCritic(28, 6)
        opt = torch.optim.Adam(net.parameters(), lr=3e-3)
        rng = np.random.default_rng(1)
        probe = torch.rand(50, 28, generator=torch.Generator().manual_seed(9))
        before = float(net.dist(probe).probs[:, 2].mean())
        for i in range(15):
            ppo_update(net, opt, _toy_batch(net, seed=i), PPOConfig(minibatch_size=80), rng)
        return before, float(net.dist(probe).probs[:, 2].mean())

    b1, a1 = run()
    b2, a2 = run()
    assert a1 > b1 + 0.1
    assert (b1, a1) == (b2, a2)


def test_update_stats_are_finite():
    net = ActorCritic(28, 6)
    opt = torch.optim.Adam(net.parameters(), lr=3e-4)
    stats = ppo_update(net, opt, _toy_batch(net), PPOConfig(), np.random.default_rng(0))
    assert all(np.isfinite(v) for v in stats.values())
    assert 0.0 <= stats["clip_frac"] <= 1.0


@pytest.mark.godot
def test_training_smoke(tmp_path):
    from metropo.train import load_checkpoint, train

    cfg = json.loads((ROOT / "configs/training/ppo_default.json").read_text())
    cfg.update(updates=1, episodes_per_update=1, train_scenarios=["light_balanced"])
    out = train(cfg, tmp_path)
    assert out.exists() and (tmp_path / "progress.csv").exists()
    net = load_checkpoint(out)
    assert net.obs_size == 28 and net.n_actions == 6


def test_bootstrap_and_paired_comparison_are_reproducible():
    from metropo.evaluate import bootstrap_ci, paired_comparison

    x = np.array([1.0, 2.0, 3.0, 4.0, 5.0])
    assert bootstrap_ci(x) == bootstrap_ci(x)
    lo, hi = bootstrap_ci(x)
    assert lo <= 3.0 <= hi
    rows = [
        {"scenario": "s", "controller": c, "seed": i, "return": base + i}
        for c, base in (("ref", -10.0), ("cand", -5.0))
        for i in range(8)
    ]
    out = paired_comparison(rows, ["cand"], "ref", "return", True)[0]
    assert out["mean_diff"] == 5.0 and out["share_better"] == 1.0 and out["n"] == 8
    worse = paired_comparison(rows, ["cand"], "ref", "return", False)[0]
    assert worse["share_better"] == 0.0
