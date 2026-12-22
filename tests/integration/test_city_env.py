"""Connected 2x2 grid through the real protocol: four agents, one simulation."""

from __future__ import annotations

from collections.abc import Iterator

import numpy as np
import pytest

from metropo.city_rollout import EpisodeJob, WorkerPool
from metropo.client import ProtocolError, find_godot
from metropo.env import MultiAgentEnv

pytestmark = pytest.mark.skipif(find_godot() is None, reason="Godot not available")


@pytest.fixture(scope="module")
def env() -> Iterator[MultiAgentEnv]:
    with MultiAgentEnv(config="grid2x2") as e:
        yield e


def _rollout(env: MultiAgentEnv, seed: int, steps: int, act: dict[str, int]) -> list[np.ndarray]:
    obs, _ = env.reset(seed=seed, options={"scenario": "medium_balanced"})
    out = [np.stack(list(obs.values()))]
    for _ in range(steps):
        obs, rew, *_ = env.step(act)
        out.append(np.append(np.stack(list(obs.values())).ravel(), list(rew.values())))
    return out


def test_four_agents_with_local_observations(env: MultiAgentEnv) -> None:
    assert env.agent_ids == ["I0", "I1", "I2", "I3"]
    assert env.obs_size == 28 and env.n_actions == 6
    for i in env.agent_ids:  # an agent observes its own junction only
        names = [n for n in env.spec[i]["obs_names"] if "_LN_" in n or "_AP_" in n]
        assert names and all(f"_{i}_" in n for n in names)


def test_same_seed_and_actions_reproduce(env: MultiAgentEnv) -> None:
    act = {"I0": 0, "I1": 1, "I2": 0, "I3": 2}
    for a, b in zip(_rollout(env, 5, 20, act), _rollout(env, 5, 20, act), strict=True):
        np.testing.assert_array_equal(a, b)


def test_actions_of_one_agent_reach_its_neighbours(env: MultiAgentEnv) -> None:
    """Changing only I0's actions must eventually change what I1 observes (coupling)."""
    base = {i: 0 for i in env.agent_ids}
    a = _rollout(env, 5, 40, base)
    b = _rollout(env, 5, 40, {**base, "I0": 1})
    assert any(not np.array_equal(x.ravel()[28:56], y.ravel()[28:56])
               for x, y in zip(a, b, strict=True))


def test_missing_action_is_rejected(env: MultiAgentEnv) -> None:
    env.reset(seed=1)
    with pytest.raises(ProtocolError):
        env.step({"I0": 0, "I1": 0, "I2": 0})


def test_results_do_not_depend_on_the_number_of_workers() -> None:
    jobs = [EpisodeJob("light_balanced", s, controller="actuated") for s in (1, 2, 3)]
    got = []
    for workers in (1, 3):
        with WorkerPool("grid2x2", workers) as pool:
            got.append([(e.metrics, e.rewards.sum()) for e in pool.play(None, jobs)])
    assert got[0] == got[1]
