#!/usr/bin/env bash
# Phase 16 evaluation (docs/architecture/VALIDATION_PROTOCOL.md): 17 controllers x 11
# scenarios x 10 seeds = 1870 episodes. Interrupted? Run it again: finished episodes are kept.
# zero_shot_s<k> = single-agent PPO training seed k at every junction; *_old = Phase 15 runs.
set -e
export PYTHONPATH=python
E=${EXPERIMENTS:-experiments}
PY=${PY:-.venv/Scripts/python}
agents=()
for s in 1 2 3; do agents+=("ippo_old_s$s=$E/phase15-four-agents/ippo_s$s" "mappo_old_s$s=$E/phase15-four-agents/mappo_s$s"); done
for s in 4 5 6; do agents+=("ippo_s$s=$E/phase16-validation/ippo_s$s" "mappo_s$s=$E/phase16-validation/mappo_s$s"); done
shared=("zero_shot_s1=$E/phase6-ppo/run4/last.pt" "zero_shot_s2=$E/phase6-ppo/run4_seed2/last.pt" "zero_shot_s3=$E/phase6-ppo/run4_seed3/last.pt")
"$PY" -m metropo.evaluate_city --shared "${shared[@]}" --agents "${agents[@]}" --seed-start 2000 --seeds 10 --out $E/phase16-validation/eval
