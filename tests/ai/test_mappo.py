"""MAPPO building blocks without the simulator."""

import numpy as np
import torch

from metropo.mappo import CentralCritic, mappo_update, mix_rewards
from metropo.ppo import ActorCritic, PPOConfig


def toy_batch(n=120, agents=2, obs=5, actions=3, seed=0):
    g = torch.Generator().manual_seed(seed)
    batch = {
        "joint": torch.rand(n, obs * agents, generator=g),
        "ret": torch.randn(n, agents, generator=g),
    }
    for k in range(agents):
        batch[f"obs_{k}"] = batch["joint"][:, k * obs : (k + 1) * obs]
        batch[f"act_{k}"] = torch.randint(0, actions, (n,), generator=g)
        batch[f"logp_{k}"] = torch.full((n,), float(np.log(1 / actions)))
        batch[f"adv_{k}"] = torch.randn(n, generator=g)
    return batch


def setup(seed=0):
    torch.manual_seed(seed)
    actors = [ActorCritic(5, 3, [8]) for _ in range(2)]
    critic = CentralCritic(10, 2, [16])
    a_opt = torch.optim.Adam([p for a in actors for p in a.actor.parameters()], lr=1e-2)
    c_opt = torch.optim.Adam(critic.parameters(), lr=1e-2)
    return actors, critic, a_opt, c_opt


def test_mix_rewards_extremes():
    r = np.array([[1.0, 3.0], [2.0, 4.0]])
    assert np.allclose(mix_rewards(r, 0.0), r)
    assert np.allclose(mix_rewards(r, 1.0), [[2.0, 2.0], [3.0, 3.0]])
    assert np.allclose(mix_rewards(r, 0.5), [[1.5, 2.5], [2.5, 3.5]])


def test_critic_output_is_one_value_per_agent_on_joint_input():
    assert CentralCritic(10, 2)(torch.zeros(7, 10)).shape == (7, 2)


def test_critic_learns_and_actors_move_only_when_enabled():
    cfg = PPOConfig(epochs=30, minibatch_size=60)
    actors, critic, a_opt, c_opt = setup()
    batch = toy_batch()
    before = [p.clone() for p in actors[0].actor.parameters()]
    loss0 = 0.5 * (critic(batch["joint"]) - batch["ret"]).pow(2).mean().item()
    mappo_update(actors, critic, a_opt, c_opt, batch, cfg, np.random.default_rng(0), False)
    loss1 = 0.5 * (critic(batch["joint"]) - batch["ret"]).pow(2).mean().item()
    assert loss1 < loss0
    now = list(actors[0].actor.parameters())
    assert all(torch.equal(b, p) for b, p in zip(before, now, strict=True))
    mappo_update(actors, critic, a_opt, c_opt, batch, cfg, np.random.default_rng(0), True)
    now = list(actors[0].actor.parameters())
    assert not all(torch.equal(b, p) for b, p in zip(before, now, strict=True))


def test_actor_ignores_other_agents_observations():
    """Decentralised execution: an actor's output depends on its own observation only."""
    actors, *_ = setup()
    obs = torch.rand(4, 5)
    assert torch.equal(actors[0].dist(obs).logits, actors[0].dist(obs.clone()).logits)
    assert actors[0].actor[0].in_features == 5


def test_update_is_deterministic():
    def run():
        actors, critic, a_opt, c_opt = setup(3)
        mappo_update(actors, critic, a_opt, c_opt, toy_batch(), PPOConfig(epochs=3),
                     np.random.default_rng(1))
        return torch.cat([p.flatten() for p in actors[1].actor.parameters()])

    assert torch.equal(run(), run())


def test_clipping_limits_policy_movement():
    """With positive advantages, ratios above 1+clip give no more gradient."""
    actors, critic, a_opt, c_opt = setup()
    batch = toy_batch()
    for k in range(2):
        batch[f"adv_{k}"] = torch.ones_like(batch[f"adv_{k}"]) + torch.randn(120) * 0.01
    st = mappo_update(actors, critic, a_opt, c_opt, batch, PPOConfig(epochs=40, minibatch_size=60),
                      np.random.default_rng(0))
    assert st["clip_frac"] > 0.0
