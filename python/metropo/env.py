"""Single-intersection traffic-signal environment (Gymnasium-style API).

reset(seed, options) -> (obs, info); step(action) -> (obs, reward, terminated, truncated, info).
The simulation runs in Godot; this class only translates. Gymnasium itself is not
required (ADR-0011): the method signatures and return tuples are the same, so a thin
wrapper can adopt it later.
"""

from __future__ import annotations

from typing import Any

import numpy as np

from metropo.client import GodotClient
from metropo.spaces import Box, Discrete


class MetropoEnv:
    def __init__(self, scenario: str | None = None, godot_exe: str | None = None) -> None:
        self._client = GodotClient(godot_exe)
        self.scenario = scenario
        ids = self._client.hello["intersections"]
        if len(ids) != 1:
            raise NotImplementedError("MetropoEnv is single-intersection; multi-agent is Phase 8")
        self.intersection_id: str = ids[0]
        spec = self._client.hello["spec"][self.intersection_id]
        self.spec: dict[str, Any] = spec
        self.observation_space = Box(0.0, 1.0, (int(spec["obs_size"]),))
        self.action_space = Discrete(int(spec["n_actions"]))
        self.obs_names: list[str] = list(spec["obs_names"])
        self.action_names: list[str] = list(spec["action_names"])
        self._needs_reset = True
        self._seed_rng = np.random.default_rng(0)

    def _obs(self, raw: list[float]) -> np.ndarray:
        return np.asarray(raw, dtype=np.float32)

    def reset(
        self, seed: int | None = None, options: dict[str, Any] | None = None
    ) -> tuple[np.ndarray, dict[str, Any]]:
        if seed is None:
            seed = int(self._seed_rng.integers(1, 2**31 - 1))
        scenario = (options or {}).get("scenario", self.scenario)
        message: dict[str, Any] = {"cmd": "reset", "seed": int(seed)}
        if scenario:
            message["scenario"] = scenario
        controller = (options or {}).get("controller")
        if controller:
            message["controller"] = controller
        reply = self._client.request(message)
        self._needs_reset = False
        return self._obs(reply["obs"][self.intersection_id]), reply["info"][self.intersection_id]

    def step(self, action: int) -> tuple[np.ndarray, float, bool, bool, dict[str, Any]]:
        if self._needs_reset:
            raise RuntimeError("call reset() before step()")
        if not self.action_space.contains(action):
            raise ValueError(f"action {action!r} not in Discrete({self.action_space.n})")
        i = self.intersection_id
        reply = self._client.request({"cmd": "step", "actions": {i: int(action)}})
        truncated = bool(reply["truncated"])
        terminated = bool(reply["terminated"])
        self._needs_reset = truncated or terminated
        return (
            self._obs(reply["obs"][i]),
            float(reply["reward"][i]),
            terminated,
            truncated,
            reply["info"][i],
        )

    def close(self) -> None:
        self._client.close()

    def __enter__(self) -> MetropoEnv:
        return self

    def __exit__(self, *exc: object) -> None:
        self.close()
