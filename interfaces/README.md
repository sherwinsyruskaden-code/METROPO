# Simulation Interface — Requirements (not yet implemented)

Defined in Phase 0; the concrete specification is written in Phase 5 (earlier drafts allowed if Phase 2/3 need them), owned by the Lead Architect.

## Responsibilities
Carry control actions from the AI backend to the simulation, and state/metrics back, in a deterministic, synchronous manner.

## Required operations
- `hello/version`: handshake and protocol version check.
- `configure`: scenario, demand profile, seed, headless flag, step length.
- `reset(seed)` → initial observation inputs.
- `step(actions, n_ticks)` → observation inputs, per-step metrics, done flag, info (e.g. collisions).
- `close`.

## Requirements
1. Synchronous lock-step: simulation does not advance between `step` calls.
2. Deterministic: identical config + seed + actions → identical responses.
3. Versioned, self-describing messages; unknown versions fail loudly.
4. Timeouts and clear error reporting on both sides.
5. Local only (loopback or process pipes); no external network exposure.
6. Human-readable format initially (e.g. JSON) unless profiling shows it is a bottleneck.
7. Supports multiple intersections per message (needed from Phase 8).
8. No Godot types leak into Python and vice versa.

Open question for Phase 5: transport choice (TCP loopback vs. pipes). Decide by prototype + measurement.
