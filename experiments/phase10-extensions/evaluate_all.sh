#!/usr/bin/env bash
# Phase 10 evaluation, one Godot instance at a time, about 2.5 h. Run from the repository root
# with METROPO_GODOT set. Safe to restart: finished episodes are reused.
set -e
export PYTHONPATH=python
P9=experiments/phase9-mappo
OUT=experiments/phase10-extensions
AGENTS=""
for s in 1 2 3; do AGENTS="$AGENTS indep_s$s=$P9/indep_s$s"; done
for s in 1 2 3; do AGENTS="$AGENTS mappo_s$s=$P9/mappo_s$s"; done
for s in 1 2 3; do AGENTS="$AGENTS mappo_lowlr_s$s=$OUT/mappo_lowlr_s$s"; done
run() { # name, known episodes, extra args
  local name=$1 known=$2; shift 2
  [ -f $OUT/$name/episodes.json ] && known="$known $OUT/$name/episodes.json"
  .venv/Scripts/python -m metropo.evaluate_multi --env-config corridor3_spill --agents $AGENTS \
    --zero-shot experiments/phase6-ppo/run4/last.pt --seeds 6 --reuse $known \
    --out $OUT/$name "$@" > $OUT/$name.log 2>&1
}
run eval_heldout "" --scenarios pulse_surge ns_corridor_heavy left_turn_heavy east_lopsided
run eval_trained "$P9/eval/episodes.json"
