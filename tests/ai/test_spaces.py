import numpy as np

from metropo.spaces import Box, Discrete


def test_discrete_contains_and_sample():
    d = Discrete(6)
    assert d.contains(0) and d.contains(5) and not d.contains(6) and not d.contains(-1)
    assert not d.contains(1.5)
    rng = np.random.default_rng(0)
    assert all(d.contains(d.sample(rng)) for _ in range(50))


def test_box_contains():
    b = Box(0.0, 1.0, (3,))
    assert b.contains(np.array([0.0, 0.5, 1.0], dtype=np.float32))
    assert not b.contains(np.array([0.0, 1.5, 1.0], dtype=np.float32))
    assert not b.contains(np.zeros(4, dtype=np.float32))
