"""Statistics for comparing trained controllers (docs/architecture/VALIDATION_PROTOCOL.md).

Two sources of randomness are kept apart: the training run (another training seed gives
another policy) and the evaluation episode (another traffic seed). A claim about an algorithm
needs the first; many episodes of one run only tell how good that run is.
"""

from __future__ import annotations

from itertools import combinations

import numpy as np


def score(returns: np.ndarray, reference_return: np.ndarray | float) -> np.ndarray:
    """Share of the reference controller's waiting that is removed (1 = no waiting left).

    Returns are negative waiting sums, so return / reference is the share that remains.
    """
    return 1.0 - returns / reference_return


def crossed_bootstrap(
    a: np.ndarray, b: np.ndarray, draws: int = 10_000, seed: int = 0
) -> tuple[float, float, float]:
    """Difference of means a - b and its 95% interval.

    `a`, `b`: (training runs, evaluation seeds); the evaluation seeds are the same traffic for
    both. Training runs are resampled per group, evaluation seeds jointly.
    """
    rng = np.random.default_rng(seed)
    n_seeds = a.shape[1]
    if b.shape[1] != n_seeds:
        raise ValueError("both groups need the same evaluation seeds")
    diffs = np.empty(draws)
    for i in range(draws):
        cols = rng.integers(0, n_seeds, n_seeds)
        ra = rng.integers(0, len(a), len(a))
        rb = rng.integers(0, len(b), len(b))
        diffs[i] = a[ra][:, cols].mean() - b[rb][:, cols].mean()
    lo, hi = np.percentile(diffs, [2.5, 97.5])
    return float(a.mean() - b.mean()), float(lo), float(hi)


def permutation_p(a: np.ndarray, b: np.ndarray) -> float:
    """Exact two-sided permutation test on one mean per training run."""
    pooled = np.concatenate([a, b])
    observed = abs(a.mean() - b.mean())
    hits = total = 0
    for idx in combinations(range(len(pooled)), len(a)):
        chosen = np.zeros(len(pooled), dtype=bool)
        chosen[list(idx)] = True
        hits += abs(pooled[chosen].mean() - pooled[~chosen].mean()) >= observed - 1e-12
        total += 1
    return hits / total


def sign_flip_p(d: np.ndarray) -> float:
    """Exact two-sided sign-flip test: is the mean of paired differences 0? (n <= 16)"""
    n = len(d)
    if n > 16:
        raise ValueError("exact test is meant for small samples")
    signs = 1 - 2 * ((np.arange(2**n)[:, None] >> np.arange(n)) & 1)
    return float(np.mean(np.abs(signs @ d) >= abs(d.sum()) - 1e-9))


def holm(p: list[float]) -> list[float]:
    """Holm-adjusted p-values (family-wise error over several tests)."""
    order = np.argsort(p)
    out = np.empty(len(p))
    worst = 0.0
    for rank, i in enumerate(order):
        worst = max(worst, min(1.0, (len(p) - rank) * p[i]))
        out[i] = worst
    return [float(x) for x in out]
