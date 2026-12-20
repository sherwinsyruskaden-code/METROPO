"""Minimal space descriptions (same meaning as Gymnasium's, without the dependency)."""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np


@dataclass(frozen=True)
class Discrete:
    n: int

    def contains(self, x: int) -> bool:
        return isinstance(x, int | np.integer) and 0 <= int(x) < self.n

    def sample(self, rng: np.random.Generator) -> int:
        return int(rng.integers(self.n))


@dataclass(frozen=True)
class Box:
    low: float
    high: float
    shape: tuple[int, ...]

    def contains(self, x: np.ndarray) -> bool:
        return x.shape == self.shape and bool(np.all(x >= self.low) and np.all(x <= self.high))
