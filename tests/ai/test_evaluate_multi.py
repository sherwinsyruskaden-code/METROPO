"""Reusing recorded episodes (pure Python, no Godot)."""

import json

from metropo.evaluate_multi import load_known


def test_load_known_indexes_and_later_files_win(tmp_path):
    row = {"scenario": "s", "controller": "c", "seed": 1, "return": -1.0}
    (tmp_path / "a.json").write_text(json.dumps([row, {**row, "seed": 2}]))
    (tmp_path / "b.json").write_text(json.dumps([{**row, "return": -5.0}]))
    known = load_known([tmp_path / "a.json", tmp_path / "b.json"])
    assert set(known) == {("s", "c", 1), ("s", "c", 2)}
    assert known["s", "c", 1]["return"] == -5.0
    assert load_known([]) == {}
