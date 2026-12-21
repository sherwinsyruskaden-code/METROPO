#!/usr/bin/env bash
# Trains independent PPO and MAPPO on the spill-back corridor, 3 seeds each, one at a time.
# Run from the repository root with METROPO_GODOT set. About 1 h per run on the dev laptop.
set -e
export PYTHONPATH=python
OUT=experiments/phase9-mappo
for seed in 1 2 3; do
  for algo in indep mappo; do
    if [ "$algo" = indep ]; then
      mod=metropo.train_multi; cfg=configs/training/ppo_corridor_spill.json
    else
      mod=metropo.train_mappo; cfg=configs/training/mappo_corridor_spill.json
    fi
    run=$OUT/${algo}_s${seed}
    [ -f $run/last_I2.pt ] && [ "$(wc -l < $run/progress.csv)" -ge 101 ] && continue
    .venv/Scripts/python -m $mod --config $cfg --seed $seed --out $run > $OUT/${algo}_s${seed}.log 2>&1
  done
done
echo ALL_DONE > $OUT/train_all.done
