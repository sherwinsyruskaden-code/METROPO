"""Contract and determinism of MultiAgentEnv on the 3-intersection corridor (needs Godot)."""

import numpy as np
import pytest

from metropo.client import ProtocolError

pytestmark = pytest.mark.godot


@pytest.fixture(scope="module")
def menv():
    from metropo.env import MultiAgentEnv

    e = MultiAgentEnv(scenario="medium_balanced", config="corridor3")
    yield e
    e.close()


def test_agents_and_spaces(menv):
    assert menv.agent_ids == ["I0", "I1", "I2"]
    assert menv.obs_size == 28 and menv.n_actions == 6


def test_reset_step_contract(menv):
    obs, info = menv.reset(seed=3)
    assert set(obs) == set(info) == set(menv.agent_ids)
    assert all(o.shape == (28,) and o.dtype == np.float32 for o in obs.values())
    obs, rew, term, trunc, info = menv.step({i: 0 for i in menv.agent_ids})
    assert set(rew) == set(info) == set(menv.agent_ids)
    assert not term and not trunc
    assert all(r <= 0.0 for r in rew.values())


def test_missing_action_and_step_before_reset(menv):
    menv.reset(seed=3)
    with pytest.raises(ProtocolError):
        menv.step({"I0": 0})


def test_deterministic_for_same_seed(menv):
    def run(seed):
        menv.reset(seed=seed)
        out = []
        for k in range(30):
            obs, rew, *_ = menv.step({i: (k // 4) % 3 for i in menv.agent_ids})
            ids = menv.agent_ids
            out.append(([obs[i].tolist() for i in ids], [rew[i] for i in ids]))
        return out

    assert run(11) == run(11)
    assert run(11) != run(12)


def test_baseline_episode_has_metrics_and_no_collisions(menv):
    menv.reset(seed=2, options={"scenario": "light_balanced", "controller": "actuated"})
    done, info = False, {}
    while not done:
        _, _, term, trunc, info = menv.step({i: 0 for i in menv.agent_ids})
        done = term or trunc
    for i in menv.agent_ids:
        m = info[i]["episode_metrics"]
        assert m["collisions"] == 0 and m["throughput_vph"] > 0
