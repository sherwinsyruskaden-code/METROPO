# ADR-0005: Separate training from rendering

- Status: Accepted (revisable — see Consequences)
- Date: 2026-12-19

## Context
Rendering consumes GPU/CPU and is unnecessary for learning; RL needs many fast simulation steps. The laptop is shared with other apps.

## Decision
Design the simulator with a headless mode (no rendering, fixed time step, uncapped speed). Training and evaluation use headless mode; visual mode is for inspection and demos. Both share one simulation code path.

## Alternatives considered
- Train while rendering: simpler but slow and resource hungry.
- Separate Python reimplementation of the simulator for training: fast but two sources of truth that may diverge.
- Train on a reduced-fidelity mode of the same code: possible later if needed.

## Advantages
Faster, cheaper training; reproducible; allows scripted batch evaluation; lower RAM/VRAM use.

## Disadvantages
Requires simulation logic to be render-independent from the start; visual bugs may not show in headless runs.

## Consequences
Phase 1-3 must keep logic out of rendering nodes. Headless throughput will be measured in Phase 3 before RL design is finalised.
