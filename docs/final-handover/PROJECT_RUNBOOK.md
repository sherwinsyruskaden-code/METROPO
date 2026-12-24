# Project runbook

How to install, start, train, evaluate and test METROPO on Windows 11. Commands are for PowerShell and start in the repository folder unless stated otherwise. The command behind each published number is in [REPRODUCE](../REPRODUCE.md).

## 1. Requirements
| | |
|---|---|
| Windows 11 | the only system it was tested on |
| [Godot 4.8](https://godotengine.org/download), **standard** build, not .NET | no installer needed; keep both `.exe` files |
| Python 3.11 | only for training, evaluation and Python tests |
| Git | includes Git Bash, needed for the `.sh` scripts |
| Hardware | a graphics card with Vulkan for the 3D view; 16 GB memory was enough for training |

## 2. Install
```powershell
git clone https://github.com/sherwinsyruskaden-code/METROPO.git
cd METROPO
python -m venv .venv
.venv\Scripts\python -m pip install -r python/requirements-lock.txt --extra-index-url https://download.pytorch.org/whl/cpu
```
In every new PowerShell window:
```powershell
$env:METROPO_GODOT = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
$env:PYTHONPATH = "python"
```
`PYTHONPATH` as written here works from the repository folder only.

A fresh copy must be imported by Godot once. The test script does this; by hand:
```powershell
& $env:METROPO_GODOT --headless --path godot --import
```

## 3. Start the 3D application
Import `godot/project.godot` in Godot and press **F5**, or:
```powershell
& $env:METROPO_GODOT --path godot
```
Without the start screen:
```powershell
& $env:METROPO_GODOT --path godot -- --network=grid2x2 --controller=actuated --density=heavy --seed=1
```
| Option | Values |
|---|---|
| `--network` | `single`, `corridor3`, `grid2x2`, `custom` |
| `--controller` | `manual`, `fixed_time`, `actuated`, `shared_ppo`, `ippo`, `mappo` |
| `--density` | `light`, `medium`, `heavy`, `rush_hour` |
| `--time` | 0 day, 1 sunset, 2 night |

Most used keys: `1` to `4` views, `F` free flight, `K` pause, `C` next controller, `Tab` next junction, `F1` all keys.

**Python is not needed for this.** Learned controllers need policy files (section 5), otherwise the start screen shows them as unavailable with the command to create them.

## 4. Train
Only one training at a time.
```powershell
# one junction, about an hour
.venv\Scripts\python -m metropo.train --config configs/training/ppo_default.json --seed 1 --out experiments/phase6-ppo/run4

# four agents, about 40 minutes each; both start from the run above
.venv\Scripts\python -m metropo.train_city --config configs/training/grid_ippo.json --seed 1 --out experiments/my-ippo
.venv\Scripts\python -m metropo.train_city --config configs/training/grid_mappo.json --seed 1 --out experiments/my-mappo
```
- `--updates 2` makes a short trial.
- The path `experiments/phase6-ppo/run4` matters: the four-agent settings load their start from it.
- **Do not run the first command where `run4/last.pt` already exists.** It would replace the original agent, which is not in Git. The command is meant for a fresh copy; otherwise use another `--out`.
- `train_city` continues an interrupted run when the same command is given again. It refuses to overwrite the committed records; use a new folder. The other training programs do **not** have this protection.
- Corridor versions: `metropo.train_multi` (independent PPO) and `metropo.train_mappo`.

## 5. Use trained agents in the application
```powershell
.venv\Scripts\python -m metropo.export_policy --checkpoint experiments/phase6-ppo/run4/last.pt --out experiments/policies/ppo_policy.json
.venv\Scripts\python -m metropo.export_policy --run experiments/my-ippo --out-dir experiments/policies/grid2x2_ippo
.venv\Scripts\python -m metropo.export_policy --run experiments/my-mappo --out-dir experiments/policies/grid2x2_mappo
```
The names of the output files are fixed in `configs/app/app.json`.

## 6. Evaluate
```powershell
# quick trial: one scenario, one traffic seed
.venv\Scripts\python -m metropo.evaluate_city --shared shared=experiments/phase6-ppo/run4/last.pt --scenarios medium_balanced --seeds 1 --out experiments/my-eval

# own agents against the baselines, all 11 scenarios
.venv\Scripts\python -m metropo.evaluate_city --shared shared=experiments/phase6-ppo/run4/last.pt --agents ippo_s1=experiments/my-ippo mappo_s1=experiments/my-mappo --out experiments/my-eval-full
```
Fixed-time and actuated control are always included. Agent names must look like `group_s1`; the group is averaged over its numbers.

Tables and figures of the final report from committed data, without simulation:
```powershell
.venv\Scripts\python experiments/phase16-validation/analyse.py
.venv\Scripts\python experiments/phase16-validation/figures.py
```

## 7. Test
| Command | Checks | Takes about |
|---|---|---|
| `powershell -NoProfile -File godot/tests/run_headless_checks.ps1` | engine, networks, controllers, policies, application; every script loads | 2 to 3 min |
| `cd python; ..\.venv\Scripts\python -m pytest` | protocol, environments, PPO, MAPPO, statistics, repeatability | 4 min |
| `cd python; ..\.venv\Scripts\python -m ruff check . ../tests` | code style | seconds |

The Godot suite looks for Godot in `METROPO_GODOT`, then in `%USERPROFILE%\Tools\Godot\4.8`; or pass `-Godot <path>`. In a fresh copy, two Python tests are skipped because they need trained checkpoints.

## 8. Where things are
| What | Where | In Git? |
|---|---|---|
| Final results | `experiments/phase16-validation/eval`, `results` | yes |
| Figures | `docs/report/figures` | yes |
| Training curves and settings | `experiments/*/<run>/progress.csv` and `config.json` | yes |
| Checkpoints (`*.pt`) | beside the training curves | **no** |
| Exported policies | `experiments/policies` | **no** (about 2 MB) |
| Scenarios, networks, training settings | `configs/` | yes |

**Back up checkpoints and policies yourself.** They exist only on the development laptop, and recreating all of them takes about 21 hours of training.

## 9. When something goes wrong
| Symptom | Cause and remedy |
|---|---|
| `Godot not found: set METROPO_GODOT` | Set the variable in *this* window, to the file ending in `_console.exe` |
| `No module named metropo` | `$env:PYTHONPATH = "python"` and start in the repository folder |
| `No module named torch` | Install with the command in section 2 and use `.venv\Scripts\python` |
| "Identifier not declared" errors in a fresh copy | Import once (section 2) |
| A learned controller is greyed out | Its policy file is missing: section 5 |
| Four-agent training cannot find `run4/last.pt` | Train the single junction first: section 4 |
| Training refuses to start because the folder holds a record | Choose another `--out` |
| `.sh` script does not start in PowerShell | Use Git Bash |
| Speed label turns red | The computer cannot keep up at 4x or 8x; results stay correct, only slower |
| Low frame rate | Graphics "Balanced" on the start screen |
| Evaluation numbers differ slightly from the report | Other versions of Godot, PyTorch or processor; use the pinned versions |
