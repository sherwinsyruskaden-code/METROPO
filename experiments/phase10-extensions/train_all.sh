#!/usr/bin/env bash
# Phase 10 ablation: MAPPO with actor lr 1e-4, 3 seeds, one at a time (about 1 h each).
# Run from the repository root with METROPO_GODOT set.
set -e
export PYTHONPATH=python
OUT=experiments/phase10-extensions
for seed in 1 2 3; do
  run=$OUT/mappo_lowlr_s${seed}
  [ -f $run/last_I2.pt ] && [ "$(wc -l < $run/progress.csv)" -ge 101 ] && continue
  .venv/Scripts/python -m metropo.train_mappo --config configs/training/mappo_corridor_spill_lowlr.json --seed $seed --out $run > $OUT/mappo_lowlr_s${seed}.log 2>&1
done
echo ALL_DONE > $OUT/train_all.done
