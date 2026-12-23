#!/usr/bin/env bash
# Phase 16 training (docs/architecture/VALIDATION_PROTOCOL.md): 6 runs, one at a time, about
# 40 min each. Interrupted? Run it again: finished runs are skipped, the current one continues
# after its last finished update. Needs METROPO_GODOT. OUT and PY may be set from outside.
set -e
export PYTHONPATH=python
OUT=${OUT:-experiments/phase16-validation}
PY=${PY:-.venv/Scripts/python}
for seed in 4 5 6; do
  for algo in ippo mappo; do
    "$PY" -m metropo.train_city --config configs/training/grid_$algo.json --seed $seed --out $OUT/${algo}_s$seed >> $OUT/${algo}_s$seed.log 2>&1
  done
done
