"""Parallel episode collection on the connected city (ADR-0019).

One process, several headless Godot workers, one thread per worker. Every episode is fully
described by an `EpisodeJob` before it starts (scenario, simulation seed, action-sampling
seed), so the collected data does not depend on the number of workers.
"""

from __future__ import annotations

from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from queue import Queue
from typing import Any

import numpy as np
import torch
from torch import nn

from metropo.env import MultiAgentEnv
from metropo.ppo import ActorCritic


class NumpyActor:
    """Read-only copy of an actor network; safe and fast to call from several threads."""

    def __init__(self, net: ActorCritic) -> None:
        layers = [m for m in net.actor if isinstance(m, nn.Linear)]
        self.layers = [
            (m.weight.detach().double().numpy().copy(), m.bias.detach().double().numpy().copy())
            for m in layers
        ]

    def log_probs(self, obs: np.ndarray) -> np.ndarray:
        x = np.asarray(obs, dtype=np.float64)
        for i, (w, b) in enumerate(self.layers):
            x = w @ x + b
            if i < len(self.layers) - 1:
                x = np.tanh(x)
        x = x - x.max()
        return x - np.log(np.exp(x).sum())

    def sample(self, obs: np.ndarray, rng: np.random.Generator) -> tuple[int, float]:
        logp = self.log_probs(obs)
        a = min(int(np.searchsorted(np.cumsum(np.exp(logp)), rng.random())), len(logp) - 1)
        return a, float(logp[a])

    def greedy(self, obs: np.ndarray) -> int:
        return int(np.argmax(self.log_probs(obs)))


@dataclass(frozen=True)
class EpisodeJob:
    scenario: str
    seed: int
    sampling_seed: int = 0
    controller: str | None = None  # Godot baseline; the actors are ignored


@dataclass
class Episode:
    """obs (T+1, agents, obs_size), actions/logp/rewards (T, agents), network metrics."""

    job: EpisodeJob
    obs: np.ndarray
    actions: np.ndarray
    logp: np.ndarray
    rewards: np.ndarray
    metrics: dict[str, Any]
    agent_info: dict[str, dict[str, Any]]


def play(
    env: MultiAgentEnv, actors: list[NumpyActor] | None, job: EpisodeJob, greedy: bool = False
) -> Episode:
    rng = np.random.default_rng(job.sampling_seed)
    options: dict[str, Any] = {"scenario": job.scenario}
    if job.controller:
        options["controller"] = job.controller
    obs, _ = env.reset(seed=job.seed, options=options)
    ids = env.agent_ids
    all_obs = [np.stack([obs[i] for i in ids])]
    acts, logps, rews = [], [], []
    done, info = False, {}
    while not done:
        chosen = [(0, 0.0)] * len(ids)
        if actors is not None and not job.controller:
            chosen = [
                (actors[k].greedy(obs[i]), 0.0) if greedy else actors[k].sample(obs[i], rng)
                for k, i in enumerate(ids)
            ]
        obs, r, term, trunc, info = env.step({i: chosen[k][0] for k, i in enumerate(ids)})
        all_obs.append(np.stack([obs[i] for i in ids]))
        acts.append([c[0] for c in chosen])
        logps.append([c[1] for c in chosen])
        rews.append([r[i] for i in ids])
        done = term or trunc
    return Episode(
        job, np.array(all_obs), np.array(acts), np.array(logps), np.array(rews),
        info["network"]["episode_metrics"], {i: info[i] for i in ids},
    )


class WorkerPool:
    """Several Godot servers with the same config; `map` keeps the order of the jobs."""

    def __init__(self, config: str, workers: int, godot_exe: str | None = None) -> None:
        self._envs: Queue[MultiAgentEnv] = Queue()
        self._all: list[MultiAgentEnv] = []
        try:
            for _ in range(workers):
                env = MultiAgentEnv(godot_exe=godot_exe, config=config)
                self._all.append(env)
                self._envs.put(env)
        except BaseException:
            self.close()
            raise
        self._threads = ThreadPoolExecutor(workers)
        first = self._all[0]
        self.agent_ids, self.obs_size = first.agent_ids, first.obs_size
        self.n_actions = first.n_actions

    def submit(self, fn: Callable[[MultiAgentEnv], Any]) -> Any:
        def run() -> Any:
            env = self._envs.get()
            try:
                return fn(env)
            finally:
                self._envs.put(env)

        return self._threads.submit(run)

    def play(
        self, actors: list[NumpyActor] | None, jobs: list[EpisodeJob], greedy: bool = False
    ) -> list[Episode]:
        futures = [self.submit(lambda env, j=j: play(env, actors, j, greedy)) for j in jobs]
        return [f.result() for f in futures]

    def close(self) -> None:
        for env in self._all:
            env.close()

    def __enter__(self) -> WorkerPool:
        return self

    def __exit__(self, *exc: object) -> None:
        self.close()


def torch_values(critic: Callable[[torch.Tensor], torch.Tensor], x: np.ndarray) -> np.ndarray:
    with torch.no_grad():
        return critic(torch.as_tensor(x, dtype=torch.float32)).numpy()
