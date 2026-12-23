"""Pure-Python parts of the four-agent trainer (no simulator)."""

from __future__ import annotations

import csv
import json
from pathlib import Path

import numpy as np
import pytest
import torch

from metropo import train_city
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


class _FakePool:
    """Stands in for the Godot workers: episodes depend only on the job and the actors."""

    agent_ids, obs_size, n_actions = ["I0", "I1", "I2", "I3"], 5, 3
    fail_at: int | None = None
    calls = 0

    def __init__(self, *_: object) -> None:
        pass

    def __enter__(self) -> _FakePool:
        return self

    def __exit__(self, *_: object) -> None:
        pass

    def play(self, actors: list[NumpyActor], jobs: list[EpisodeJob]) -> list[Episode]:
        _FakePool.calls += 1
        if _FakePool.fail_at == _FakePool.calls:
            raise KeyboardInterrupt
        out = []
        for j in jobs:
            obs = np.random.default_rng(j.seed).random((21, 4, 5))
            rng = np.random.default_rng(j.sampling_seed)
            picks = [[actors[k].sample(o[k], rng) for k in range(4)] for o in obs[:-1]]
            act = np.array([[p[0] for p in row] for row in picks])
            metrics = dict.fromkeys(["mean_travel_time_s", "throughput_vph",
                                     "vehicles_unserved", "collisions"], 0)
            logp = np.array([[p[1] for p in row] for row in picks])
            out.append(Episode(j, obs, act, logp, -np.abs(act - 1.0) - obs[:-1, :, 0], metrics, {}))
        return out


def _config(algorithm: str) -> dict:
    return {**CFG, "algorithm": algorithm, "seed": 1, "env_config": "x", "hidden_sizes": [8],
            "critic_hidden": [8], "train_scenarios": ["a", "b"], "updates": 4,
            "episodes_per_update": 2, "learning_rate": 1e-2, "critic_learning_rate": 1e-2,
            "clip_ratio": 0.2, "entropy_coef": 0.01, "value_coef": 0.5, "max_grad_norm": 0.5,
            "epochs": 2, "minibatch_size": 16, "critic_warmup_updates": 1}


def _result(run: Path) -> tuple[list[list[str]], list[torch.Tensor]]:
    with open(run / "progress.csv", newline="") as f:
        rows = [r[:1] + r[2:] for r in csv.reader(f)]   # without the wall-clock column
    state = torch.load(run / "state.pt", weights_only=True)
    return rows, [t for net in state["nets"] for t in net.values()]


@pytest.mark.parametrize("algorithm", ["ippo", "mappo"])
def test_interrupted_run_continues_to_the_same_result(
    algorithm: str, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(train_city, "WorkerPool", _FakePool)
    cfg = _config(algorithm)
    _FakePool.fail_at, _FakePool.calls = None, 0
    train_city.train(cfg, tmp_path / "whole", 1)
    _FakePool.fail_at, _FakePool.calls = 3, 0
    with pytest.raises(KeyboardInterrupt):
        train_city.train(cfg, tmp_path / "cut", 1)
    # a crash between the progress row and the state file leaves one row too many
    with open(tmp_path / "cut" / "progress.csv", "a") as f:
        f.write("3,0,0\n")
    _FakePool.fail_at = None
    train_city.train(cfg, tmp_path / "cut", 1)
    rows, weights = _result(tmp_path / "whole")
    rows_cut, weights_cut = _result(tmp_path / "cut")
    assert len(rows) == 5 and rows == rows_cut
    assert all(torch.equal(a, b) for a, b in zip(weights, weights_cut, strict=True))
    calls = _FakePool.calls
    train_city.train(cfg, tmp_path / "cut", 1)       # finished: nothing happens
    assert _FakePool.calls == calls


def test_a_run_cannot_be_continued_with_other_settings_or_engine(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(train_city, "WorkerPool", _FakePool)
    _FakePool.fail_at = None
    cfg, run = _config("ippo"), tmp_path / "run"
    train_city.train(cfg, run, 1)
    with pytest.raises(ValueError, match="another config"):
        train_city.train({**cfg, "learning_rate": 1.0}, run, 1)
    known = json.loads((run / "provenance.json").read_text())
    (run / "provenance.json").write_text(json.dumps({**known, "engine_sha256": "x"}))
    with pytest.raises(ValueError, match="engine changed"):
        train_city.train(cfg, run, 1)
    (run / "state.pt").unlink()
    with pytest.raises(FileExistsError):             # never overwrite an older run
        train_city.train(cfg, run, 1)
