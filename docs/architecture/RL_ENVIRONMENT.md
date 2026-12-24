# RL Environment (Phase 5)

Protocol: [`interfaces/README.md`](../../interfaces/README.md). Decision: [ADR-0011](../decisions/0011-godot-python-transport.md).

## Layers
`TrafficSim` (Godot, node-free) -> `RlEnvironment` + `RlSignalController` (Godot, `scripts/rl/`) -> `tools/rl_server.gd` (transport) -> `python/metropo/client.py` -> `python/metropo/env.py` (`MetropoEnv`).

## Decision step
The agent chooses, every **5 s** of simulated time, an action in `Discrete(6)`. Default mode is **relative**: action `k` selects the `k`-th phase after the current one in the cycle NS-through, N, S, EW-through, E, W (`keep`, `next`, `next+2`, ...). An `absolute` mode (action = phase index) exists, but the first PPO run in that mode did not learn within 40 updates (random exploration switches phase constantly and the policy can starve approaches), so relative is the default (see TRAINING.md). Rules enforced by `RlSignalController` (the same state machine as the baselines): choosing the current phase extends it; choosing another phase waits until the **minimum green (6 s)**, then runs the **3 s all-red clearance**, then switches. Agents therefore cannot flicker the signal and cannot cause conflicting greens (junction claims guarantee safety, ADR-0009). Nothing forces a switch, so a starving policy is possible and is discouraged only by the reward.

## Observation (28 floats in [0, 1])
| Block | Size | Meaning |
|---|---|---|
| `halted_<lane>` | 8 | halted vehicles (speed < 0.5 m/s) on each inbound lane / 20, capped at 1 |
| `near_<lane>` | 8 | vehicles within 50 m of the stop line / 20, capped |
| `pending_<approach>` | 4 | arrivals blocked at the network edge / 20, capped |
| `phase_<id>` | 6 | one-hot of the green phase in cycle order (all zero while clearing) |
| `all_red` | 1 | 1 during the clearance |
| `green_elapsed` | 1 | seconds in the current green / 60, capped |

Only quantities a loop detector and the signal controller could know. Names are in the `hello` spec.

## Reward
`reward = - (vehicle-seconds halted during the decision, including blocked arrivals) / (5 s * 10)` - `switch_penalty` (0 by default). It is 0 when nobody waits and about -1 when ten vehicles wait throughout the interval. Counting blocked arrivals prevents "improving" the reward by keeping cars outside the network. Parameters: `configs/rl/default.json`.

## Episodes
1800 s = 360 decisions, then `truncated = True` (time limit; `terminated` is never set). `reset(seed, options={"scenario": ..., "controller": ...})` picks one of the five scenarios and optionally lets a Godot baseline (`fixed_time`, `actuated`) drive instead of the agent, with identical reward and metrics; the final step's `info["episode_metrics"]` is the evaluation summary; the seed fixes demand and driver variation, so identical seed and actions reproduce identical trajectories (tested).

## Running
```powershell
python -m venv .venv
.venv\Scripts\python -m pip install numpy pytest ruff
$env:METROPO_GODOT = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
cd python
..\.venv\Scripts\python -m pytest
..\.venv\Scripts\python measure_env.py medium_balanced
```
```python
from metropo import MetropoEnv
with MetropoEnv(scenario="medium_balanced") as env:
    obs, info = env.reset(seed=1)
    obs, reward, terminated, truncated, info = env.step(0)
```

## Limitations
This page describes the single-junction environment; several junctions are covered in [MULTI_INTERSECTION.md](MULTI_INTERSECTION.md) and [FOUR_AGENTS.md](FOUR_AGENTS.md). Discrete phase selection, fixed decision interval. No action masking (min-green holds are silent). Observation scaling constants are hand-chosen.
