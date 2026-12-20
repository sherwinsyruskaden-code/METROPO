# ADR-0011: Loopback TCP, JSON lines, and a dependency-light Python package

- Status: Accepted (revisable)
- Date: 2026-12-20

## Context
Phase 5 connects the Godot simulation (ADR-0001) to a Python RL backend (ADR-0002). The interface requirements left transport open: TCP loopback vs process pipes.

## Decision
- **Transport: TCP on 127.0.0.1**, Python spawns Godot headless and connects; Godot accepts one client then stops listening. **Messages: one JSON object per line**, strict request/response (lock-step). Specified in `interfaces/README.md`, protocol version 1.
- **Python package `python/metropo`** depends only on **numpy**. Dev tools: **pytest** and **ruff** (lint + format; chosen as one fast tool). PyTorch is added in Phase 6, not before.
- **No Gymnasium dependency yet**: `MetropoEnv` follows its API (`reset -> (obs, info)`, `step -> (obs, reward, terminated, truncated, info)`) with tiny local `Box`/`Discrete` spaces.
- Observation, reward and action semantics live in Godot (`RlEnvironment`); Python reads shapes from the `hello` spec.
- Messages are keyed by intersection id so multi-intersection control (Phase 8+) needs no protocol change.

## Alternatives considered
- **stdin/stdout pipes**: prototype hung because Godot's piped stdout and `OS.read_string_from_stdin` are buffered and chunked, and the banner pollutes stdout. TCP has explicit message flush and cannot be polluted by engine logs.
- **Shared memory / binary protocol**: faster, but measured JSON overhead is negligible (below).
- **GDExtension or embedding Python in Godot**: tight coupling and build complexity, violates the "meet only through the interface" rule.
- **Gymnasium now**: standard, but adds a dependency for two small classes; can be wrapped later.

## Measurements
Trivial-request round trip about 1.9 ms. Random-policy episodes (5 s decisions): about 76 decisions/s (about 380x real time) on medium demand and 45 decisions/s (about 225x) on heavy demand, including all protocol overhead. Hardware: Ryzen 7 7840HS, other apps open. Raw: `experiments/phase5-env-check/`.

## Disadvantages
A loopback port is opened briefly (bound to 127.0.0.1 only; chosen free port; one client). The tiny race between choosing and binding the port is acceptable locally.

## Consequences
Training can run one Godot process headless; rendering is never involved (ADR-0005). Parallel environments (not planned) would mean several Godot processes, which the resource limits discourage.
