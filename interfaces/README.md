# Godot <-> Python Interface (protocol version 1)

Decision record: [ADR-0011](../docs/decisions/0011-godot-python-transport.md). RL design: [RL_ENVIRONMENT.md](../docs/architecture/RL_ENVIRONMENT.md).

## Transport
- Python starts Godot headless: `godot --headless --path godot --script res://tools/rl_server.gd -- --port=<p>`.
- Godot listens on **127.0.0.1:<p>** only (loopback, never an external interface) and accepts exactly one client.
- Messages are **one JSON object per line** (UTF-8, `\n` terminated), strictly request/response and lock-step: the simulation advances only while a `step` request is handled.
- Measured round trip for a trivial message: about 1.5 ms (see experiments/phase5-env-check).
- Godot ignores a second connection, quits when the client disconnects, after `close`, or after 120 s without a request.

## Messages
Every request has `"cmd"`. Every response has `"ok"`; failures are `{"ok": false, "error": "<text>"}` and never crash the server.

| Request | Response (besides `ok`) |
|---|---|
| `{"cmd":"hello"}` | `protocol` (int, must equal 1), `intersections` (list of ids), `spec` (see below) |
| `{"cmd":"reset","seed":int,"scenario":"medium_balanced","controller":"actuated"}` (`scenario`, `controller` optional) | `obs`, `info` |
| `{"cmd":"step","actions":{"I0":2}}` | `obs`, `reward`, `terminated`, `truncated`, `info` |
| `{"cmd":"close"}` | `{"ok":true}` then Godot exits |

`obs`, `reward` and `actions` are objects keyed by intersection id, so several intersections fit in one message (Phase 8+). With one intersection the id is `"I0"`. Several intersections (ids `I0`, `I1`, ... west to east) come from a corridor config: start the server with `--config=corridor3` (a file in `configs/rl/`); every `step` must then carry one action per id, and all intersections share the episode clock, so `truncated` is one flag for all. The protocol version is unchanged (additive, ADR-0013).

**Connected city networks (Phase 15, additive, ADR-0016/0019):** when the server's config names a `city_network` (for example `--config=grid2x2`), all intersections live in one engine joined by real roads. The messages stay the same: ids are the junction ids of the network file (`I0` north-west, `I1` north-east, `I2` south-west, `I3` south-east for the grid), each observation has the same 28 local values, and every `step` carries one action per id. `info` has one entry per id and additionally `info["network"]` with the metrics of the whole city (vehicles count once however many junctions they cross).

`spec` (per intersection id): `obs_size`, `obs_names`, `n_actions`, `action_names`, `action_mode` (`relative`: action k selects the k-th phase after the current one in the configured phase cycle, 0 = keep; `absolute`: action k selects phase k), `decision_interval_s`, `episode_s`, `min_green_s`, `intergreen_s`. Python reads shapes from here and never hard-codes them.

`controller` (optional): `fixed_time` or `actuated` makes Godot's own baseline controller drive the signals (actions are ignored) with the same reward and metrics, for fair evaluation.

`info` contains scalar metrics (time, exited, halted, pending, collisions, phase, ...); on the final step also `episode_metrics` (the same summary the baseline runner reports). `truncated` is true at the episode time limit; `terminated` is never true yet (no failure states).

## Rules
1. Determinism: identical `reset` seed/scenario plus identical actions give identical responses.
2. Unknown `protocol` values must make the client fail loudly.
3. No Godot types cross the boundary; only JSON numbers, strings, booleans, arrays and objects.
4. Changes to this file come first, then both sides (Godot `tools/rl_server.gd`, Python `python/metropo/client.py`).
