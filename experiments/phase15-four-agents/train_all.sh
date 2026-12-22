#!/usr/bin/env bash
# Phase 15 training: independent PPO and MAPPO, 3 seeds each, one run at a time (six Godot
# workers inside the run, about 45 min per run). Run from a checkout with METROPO_GODOT set.
# OUT = where the runs are written (default: this folder). Finished runs are skipped.
set -e
export PYTHONPATH=python
OUT=${OUT:-experiments/phase15-four-agents}
PY=${PY:-.venv/Scripts/python}
for seed in 1 2 3; do
  for algo in ippo mappo; do
    run=$OUT/${algo}_s${seed}
    [ -f $run/last_I3.pt ] && [ "$(wc -l < $run/progress.csv)" -ge 51 ] && continue
    "$PY" -m metropo.train_city --config configs/training/grid_$algo.json --seed $seed --out $run > $OUT/${algo}_s${seed}.log 2>&1
  done
done
