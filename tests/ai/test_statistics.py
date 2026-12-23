"""Statistics used for the final comparison, checked on cases with known answers."""

from __future__ import annotations

import numpy as np
import pytest

from metropo.statistics import crossed_bootstrap, holm, permutation_p, score, sign_flip_p


def test_score_is_the_removed_share_of_waiting() -> None:
    np.testing.assert_allclose(score(np.array([-100.0, -50.0, 0.0]), -100.0), [0.0, 0.5, 1.0])


def test_permutation_test_exact_values() -> None:
    low, high = np.array([1.0, 2.0, 3.0]), np.array([4.0, 5.0, 6.0])
    assert permutation_p(high, low) == pytest.approx(2 / 20)      # smallest value for 3 v 3
    assert permutation_p(np.arange(6.0) + 10, np.arange(6.0)) == pytest.approx(2 / 924)
    assert permutation_p(low, low) == 1.0


def test_sign_flip_exact_values() -> None:
    assert sign_flip_p(np.ones(10)) == pytest.approx(2 / 1024)
    assert sign_flip_p(np.array([1.0, -1.0])) == 1.0


def test_holm_matches_a_worked_example() -> None:
    assert holm([0.01, 0.04, 0.03, 0.005]) == pytest.approx([0.03, 0.06, 0.06, 0.02])


def test_interval_accounts_for_the_training_seed() -> None:
    """Runs that differ a lot must give a wide interval, however many episodes there are."""
    rng = np.random.default_rng(0)
    noise = rng.normal(0, 0.01, (3, 50))
    similar = crossed_bootstrap(1 + noise, noise, draws=1000)
    spread = crossed_bootstrap(1 + noise + np.array([[-1.0], [0.0], [1.0]]), noise, draws=1000)
    assert similar[0] == pytest.approx(1, abs=0.01) and similar[1] > 0.95
    assert spread[2] - spread[1] > 10 * (similar[2] - similar[1])


def test_interval_covers_the_truth_about_as_often_as_it_says() -> None:
    """Simulated experiments without a real difference: 0 is inside most of the time.
    With few runs the bootstrap is known to be somewhat too narrow, hence the loose bound."""
    rng = np.random.default_rng(1)
    inside = 0
    for i in range(100):
        a = rng.normal(0, 1, (6, 1)) + rng.normal(0, 1, (6, 10))
        b = rng.normal(0, 1, (6, 1)) + rng.normal(0, 1, (6, 10))
        _, lo, hi = crossed_bootstrap(a, b, draws=300, seed=i)
        inside += lo <= 0 <= hi
    assert inside >= 82
