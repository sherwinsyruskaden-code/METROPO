# How to run and reproduce METROPO

Tested on Windows 11, Godot 4.8-stable (standard build, not .NET), Python 3.11. Paths below are examples; adjust them.

## One-time setup
1. Install Godot 4.8 (official release from github.com/godotengine/godot, verify the published checksum). Note the path of the **console** executable, `Godot_v4.8-stable_win64_console.exe`.
2. In the repository root:
```powershell
python -m venv .venv
.venv\Scripts\python -m pip install -r python/requirements-lock.txt --extra-index-url https://download.pytorch.org/whl/cpu
$env:METROPO_GODOT = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
```

`python/requirements-lock.txt` holds the exact versions behind the Phase 16 results.

## Look at it (graphical)
Open `godot/` in Godot 4.8 and press F5 (or run the non-console exe with `--path godot`). The startup screen asks for network, signal controller, traffic and seed. The `Keys` button lists all controls. To skip the startup screen:
```powershell
& $env:METROPO_GODOT --path godot -- --network=grid2x2 --controller=actuated --density=heavy --seed=1
```
`--controller`: `manual`, `fixed_time`, `actuated`, `shared_ppo`, `ippo`, `mappo`; `--density`: `light`, `medium`, `heavy`, `rush_hour`, or `--rates=N,E,S,W` (vehicles per hour); `--time`: 0 day, 1 sunset, 2 night. The learned controllers need exported policies; the startup screen shows the exact command when they are missing.

The Phase 1-10 scene is still there: `& $env:METROPO_GODOT --path godot res://scenes/main/main.tscn` (keys `1 2 3`, `Tab`, `O`, `C`, `P`, `Space`, `[`, `]`).

## Run all tests
```powershell
powershell -NoProfile -File godot/tests/run_headless_checks.ps1     # Godot suites: network, engine, controllers, policies, application, every launch combination
cd python
..\.venv\Scripts\python -m pytest                                   # protocol, environment, PPO, evaluation (needs METROPO_GODOT)
..\.venv\Scripts\python -m ruff check . ../tests
```

## Reproduce the experiments
| What | Command | Output |
|---|---|---|
| Engine throughput | `godot --headless --path godot --script res://tools/headless_sim.gd -- --seconds=3600 --seed=1 --demand-scale=1.0` | `experiments/phase3-sim-throughput` |
| Baselines (fixed-time, actuated) | `godot --headless --path godot --script res://tools/run_baselines.gd -- --seeds=1,2,3 --out=experiments/phase4-baselines` | `experiments/phase4-baselines` |
| Environment throughput | `python measure_env.py medium_balanced` (in `python/`) | `experiments/phase5-env-check` |
| Train PPO (about 55-70 min) | `python -m metropo.train --config ..\configs\training\ppo_default.json --seed 1 --out ..\experiments\phase6-ppo\run4` | `progress.csv`, `*.pt` (git-ignored) |
| Evaluate | see `docs/architecture/EVALUATION.md` | `experiments/phase7-evaluation` |
| Corridor: independent PPO and its evaluation (about 40 + 40 min) | see `docs/architecture/MULTI_INTERSECTION.md` | `experiments/phase8-corridor` |
| Spill-back corridor: 3 independent + 3 MAPPO runs and evaluation (about 6 h + 1.8 h) | `docs/architecture/MAPPO.md` | `experiments/phase9-mappo` |
| Phase 10: gentler MAPPO and unseen demand (about 3 h + 2.5 h) | see `docs/architecture/PHASE10_EXTENSIONS.md` | `experiments/phase10-extensions` |
| Four agents on the 2 x 2 grid (about 4 h + 50 min) | see `docs/architecture/FOUR_AGENTS.md` | `experiments/phase15-four-agents` |
| **Phase 16, final validation**: six training runs on the corrected engine (about 4 h) | `bash experiments/phase16-validation/train_all.sh` | `experiments/phase16-validation/{ippo,mappo}_s{4,5,6}` |
| Phase 16: evaluation, 1870 episodes | `bash experiments/phase16-validation/evaluate_all.sh` | `experiments/phase16-validation/eval` |
| Phase 16: statistics and tables (no training or simulation needed) | `python experiments/phase16-validation/analyse.py` | `experiments/phase16-validation/results` |
| Phase 16: extra check with sampled actions, 154 episodes | `python experiments/phase16-validation/sampled_actions.py` | `results/sampled_actions.json` |
| Phase 16: figures | `python experiments/phase16-validation/figures.py` | `docs/report/figures` |
| README screenshots | `godot --path godot --script res://tests/app_shots.gd -- --out=<folder> --jpg` (opens a window) | see the script header |
| Policy in the app | `python -m metropo.export_policy --checkpoint <last.pt> --out ..\experiments\policies\ppo_policy.json`, then key `C` in the app | |

Phase 16 commands run from the repository root in Git Bash; both shell scripts continue where they stopped when run again. The four-agent runs start from the Phase 6 single-junction agent, and the evaluation also uses its training seeds 2 and 3 and the Phase 15 runs. Checkpoints (`*.pt`) are not stored in the repository, so in a fresh clone those runs must be trained first. The run folders already hold the committed records, so repeat a run in a new folder. **Caution:** only four-agent training (`metropo.train_city`) refuses to write into a folder with a record. `metropo.train`, `train_multi` and `train_mappo` replace the training curve and the checkpoints in the folder they are given, including `experiments/phase6-ppo/run4`, from which all four-agent runs start. No training is needed for the rest: the statistics and figures can be regenerated from the committed episode data alone.

Determinism: the simulation, environment and evaluation are seeded. Re-running a recorded baseline or PPO episode reproduces its numbers exactly on the same machine and software versions (tested). One interrupted MAPPO run was restarted with the same seed and its repeated updates matched exactly on this machine; a full training rerun was not compared bit-for-bit (PyTorch CPU kernels can differ across versions and thread counts). Four-agent training that is killed and resumed gives the same weights, bit for bit, as an uninterrupted run (tested on a short real run). Every Phase 16 run records its code version, engine hash and package versions in `provenance.json`.

## Resource notes
One Godot process per Python environment (about 100 MB), CPU-only PyTorch with 2 threads. No GPU, Docker, database or cloud service is used.

## What is verified automatically and what is not
- The Godot suite loads the real application and the Phase 1-10 scene without a window, sends key actions through the normal input path, switches controllers while traffic runs and compares every drawn vehicle with the engine. Tests that need an exported policy are skipped when the file is missing, as in a fresh clone.
- **Not covered by automated tests:** how the windowed application looks and feels. That was checked by running it and with the screenshot script.
