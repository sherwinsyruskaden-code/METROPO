import os
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "python"))

from metropo.client import find_godot  # noqa: E402


def pytest_configure(config):
    config.addinivalue_line("markers", "godot: needs a Godot executable (set METROPO_GODOT)")


def pytest_collection_modifyitems(config, items):
    if find_godot() is None:
        skip = pytest.mark.skip(reason="Godot not found (set METROPO_GODOT)")
        for item in items:
            if "godot" in item.keywords:
                item.add_marker(skip)


@pytest.fixture(scope="module")
def env():
    from metropo import MetropoEnv

    e = MetropoEnv(scenario="medium_balanced")
    yield e
    e.close()


def pytest_report_header(config):
    return f"METROPO_GODOT={os.environ.get('METROPO_GODOT', '(unset)')}"
