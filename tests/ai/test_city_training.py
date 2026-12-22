"""Pure-Python parts of the four-agent trainer (no simulator)."""

from __future__ import annotations

import numpy as np
import torch

from metropo.city_rollout import Episode, EpisodeJob, NumpyActor
from metropo.mappo import CentralCritic
from metropo.ppo import ActorCritic, PPOConfig, ppo_update
from metropo.train_city import ippo_batches, make_jobs, mappo_batch

CFG = {"reward_scale": 0.1, "gamma": 0.99, "gae_lambda": 0.95, "team_reward_weight": 0.5}


def _episode(rng: np.random.Generator, t: int = 20, agents: int = 4) -> Episode:
    return Episode(
        EpisodeJob("x", 1), rng.random((t + 1, agents, 5)), rng.integers(0, 3, (t, agents)),
        np.full((t, agents), -1.0), -rng.random((t, agents)), {}, {},
    )


def test_numpy_actor_matches_torch() -> None:
    torch.manual_seed(0)
    net = ActorCritic(5, 3, [16, 16])
    obs = np.random.default_rng(0).random(5).astype(np.float32)
    want = net.dist(torch.as_tensor(obs)).logits.detach().numpy()
    np.testing.assert_allclose(NumpyActor(net).log_probs(obs), want, atol=1e-6)


def test_sampling_follows_the_policy_and_the_seed() -> None:
    torch.manual_seed(0)
    net = ActorCritic(5, 3, [8])
    with torch.no_grad():
        net.actor[-1].bias.copy_(torch.tensor([1.0, 0.0, -1.0]))
    actor, obs = NumpyActor(net), np.zeros(5)
    rng = np.random.default_rng(1)
    draws = np.array([actor.sample(obs, rng)[0] for _ in range(4000)])
    freq = np.bincount(draws, minlength=3) / len(draws)
    np.testing.assert_allclose(freq, np.exp(actor.log_probs(obs)), atol=0.03)
    a = [actor.sample(obs, np.random.default_rng(5)) for _ in range(2)]
    assert a[0] == a[1]


def test_independent_agents_see_only_their_own_data() -> None:
    rng = np.random.default_rng(0)
    nets = [ActorCritic(5, 3, [8]) for _ in range(4)]
    ep = _episode(rng)
    before = ippo_batches([ep], nets, CFG)
    ep.obs[:, 1] = 0.5
    ep.rewards[:, 1] = -9.0
    after = ippo_batches([ep], nets, CFG)
    for k in (0, 2, 3):
        for key in before[k]:
            assert torch.equal(before[k][key], after[k][key])
    assert not torch.equal(before[1]["ret"], after[1]["ret"])


def test_updating_one_agent_leaves_the_others_unchanged() -> None:
    nets = [ActorCritic(5, 3, [8]) for _ in range(4)]
    frozen = [p.clone() for n in nets[1:] for p in n.parameters()]
    batch = ippo_batches([_episode(np.random.default_rng(0))], nets, CFG)[0]
    opt = torch.optim.Adam(nets[0].parameters(), lr=1e-2)
    ppo_update(nets[0], opt, batch, PPOConfig(epochs=2), np.random.default_rng(0))
    now = [p for n in nets[1:] for p in n.parameters()]
    assert all(torch.equal(a, b) for a, b in zip(frozen, now, strict=True))


def test_mappo_batch_uses_the_joint_observation() -> None:
    ep = _episode(np.random.default_rng(0))
    b = mappo_batch([ep, ep], CentralCritic(20, 4, [8]), CFG)
    assert b["joint"].shape == (40, 20) and b["ret"].shape == (40, 4)
    assert b["obs_2"].shape == (40, 5)
    np.testing.assert_allclose(b["joint"][:, 10:15], b["obs_2"])


def test_jobs_are_reproducible_and_cover_the_scenarios() -> None:
    names = ["a", "b", "c", "d"]
    one = make_jobs(np.random.default_rng(3), names, 6)
    assert one == make_jobs(np.random.default_rng(3), names, 6)
    assert {j.scenario for j in one[:4]} == set(names)
