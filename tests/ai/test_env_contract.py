"""Reset/step contract, shapes and determinism of MetropoEnv (needs Godot)."""

import numpy as np
import pytest

from metropo.client import ProtocolError

pytestmark = pytest.mark.godot


def rollout(env, seed, actions):
    obs, _ = env.reset(seed=seed)
    trace = [obs]
    rewards = []
    for a in actions:
        obs, r, term, trunc, _ = env.step(a)
        trace.append(obs)
        rewards.append(r)
        if term or trunc:
            break
    return np.stack(trace), np.array(rewards)


def test_spaces_match_spec(env):
    assert env.observation_space.shape == (env.spec["obs_size"],) == (len(env.obs_names),)
    assert env.action_space.n == len(env.action_names) == 6


def test_reset_observation(env):
    obs, info = env.reset(seed=1)
    assert obs.dtype == np.float32 and env.observation_space.contains(obs)
    assert info["time_s"] == 0.0 and info["scenario"] == "medium_balanced"
    # exactly one phase flagged as active right after reset
    phase_cols = [i for i, n in enumerate(env.obs_names) if n.startswith("phase_")]
    assert obs[phase_cols].sum() == 1.0


def test_step_contract(env):
    env.reset(seed=1)
    obs, reward, terminated, truncated, info = env.step(0)
    assert env.observation_space.contains(obs)
    assert isinstance(reward, float) and reward <= 0.0
    assert terminated is False and truncated is False
    assert info["time_s"] == pytest.approx(env.spec["decision_interval_s"])
    assert info["collisions"] == 0


def test_determinism(env):
    rng = np.random.default_rng(5)
    actions = [int(rng.integers(6)) for _ in range(60)]
    o1, r1 = rollout(env, 7, actions)
    o2, r2 = rollout(env, 7, actions)
    assert np.array_equal(o1, o2) and np.array_equal(r1, r2)
    o3, _ = rollout(env, 8, actions)
    assert not np.array_equal(o1, o3)


def test_invalid_usage(env):
    env.reset(seed=1)
    with pytest.raises(ValueError):
        env.step(99)
    with pytest.raises(ValueError):
        env.step(-1)


def test_episode_truncates_and_requires_reset(env):
    env.reset(seed=2)
    n = int(env.spec["episode_s"] / env.spec["decision_interval_s"])
    for i in range(n):
        _, _, term, trunc, info = env.step(i % 6 if i % 7 == 0 else 0)
        assert not term
        assert trunc == (i == n - 1)
    assert info["collisions"] == 0
    with pytest.raises(RuntimeError):
        env.step(0)
    env.reset(seed=2)
    env.step(0)


def test_min_green_prevents_flicker(env):
    """Alternating actions every 5 s cannot switch faster than min green + clearance allow."""
    env.reset(seed=3)
    phases = []
    for i in range(40):
        _, _, _, _, info = env.step(i % 2)
        phases.append((info["phase"], info["clearing"]))
    switches = sum(1 for a, b in zip(phases, phases[1:], strict=False) if a != b)
    # 40 decisions of 5 s = 200 s; a switch needs >= 6 s green + 3 s clearance
    assert switches <= 2 * (200 / 9) + 2


def test_reward_prefers_serving_traffic(env):
    """Holding one phase forever starves the others and must score worse than cycling."""

    def total(policy):
        env.reset(seed=4)
        return sum(env.step(policy(i))[1] for i in range(120))

    assert total(lambda i: 1 if i % 3 == 0 else 0) > total(lambda i: 0)


def test_relative_actions_follow_the_phase_cycle(env):
    assert env.action_names[:2] == ["keep", "next"] and env.spec["action_mode"] == "relative"
    env.reset(seed=1)
    seen = []
    for i in range(16):
        _, _, _, _, info = env.step(1 if i % 4 == 1 else 0)
        if not info["clearing"] and (not seen or seen[-1] != info["phase"]):
            seen.append(info["phase"])
    assert seen[:3] == ["PH_NS_THROUGH", "PH_N_PROTECTED", "PH_S_PROTECTED"]


def test_scenario_option(env):
    _, info = env.reset(seed=1, options={"scenario": "light_balanced"})
    assert info["scenario"] == "light_balanced"
    with pytest.raises(ProtocolError):
        env.reset(seed=1, options={"scenario": "does_not_exist"})
    _, info = env.reset(seed=1)
    assert info["scenario"] == "medium_balanced"


def run_episode(env, seed, options=None, action=0):
    env.reset(seed=seed, options=options)
    total, info, done = 0.0, {}, False
    while not done:
        _, r, term, trunc, info = env.step(action)
        total += r
        done = term or trunc
    return total, info


def test_episode_metrics_on_final_step(env):
    _, info = run_episode(env, 1)
    m = info["episode_metrics"]
    assert m["collisions"] == 0 and m["vehicles_exited"] > 0
    assert m["throughput_vph"] > 0 and info["controller"] == "rl"


def test_baseline_controllers_inside_env(env):
    ret_a, info_a = run_episode(env, 1, {"controller": "actuated"})
    ret_f, info_f = run_episode(env, 1, {"controller": "fixed_time"})
    ret_hold, _ = run_episode(env, 1)  # agent that holds phase 0 forever
    assert info_a["controller"] == "actuated" and info_f["controller"] == "fixed_time"
    assert info_a["episode_metrics"]["collisions"] == 0
    assert ret_a > ret_hold and ret_f > ret_hold
    again, _ = run_episode(env, 1, {"controller": "actuated"})
    assert again == ret_a
    with pytest.raises(ProtocolError):
        env.reset(seed=1, options={"controller": "magic"})
    env.reset(seed=1)  # leaves the env in plain RL mode
