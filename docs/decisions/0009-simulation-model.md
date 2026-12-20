# ADR-0009: Fixed-step IDM simulation with claim-based junction admission

- Status: Accepted (revisable)
- Date: 2026-12-20

## Context
Phase 3 needs a deterministic, fast, headless traffic engine for one signalised intersection that later phases (controllers, RL) can step millions of times. It must not depend on rendering (ADR-0005) and must avoid collisions without a hand-written conflict table.

## Decision
- **Fixed time step** (0.1 s, from `configs/simulation/default.json`); no variable step anywhere. The visual runner only accumulates frame time and calls `step()` repeatedly.
- **Car following: Intelligent Driver Model (IDM)**. Smooth, collision-free by construction in normal use, few parameters, widely published. Per-vehicle desired speed varies by a seeded random factor.
- **1-D lane model**: each vehicle has a position `s` along a lane or connection segment. World pose is derived from the segment polyline only when drawn.
- **Claim-based junction admission**: a vehicle must hold a *claim* on its connection before crossing the stop line. A claim requires a green signal group and no active claim on any conflicting connection (`NetConflicts`: merge, cross, or near = closer than 2 m). Only the front vehicle of a lane may claim. Without a claim the stop line acts as a stationary obstacle for IDM. Claims are released when the vehicle clears the connection.
- **Demand**: seeded non-homogeneous Poisson arrivals (thinning) per approach with a piecewise-constant multiplier profile; arrivals wait in a pending queue when the entry is blocked.
- **Safety nets, not behaviour**: collisions are detected by gap and footprint (two circles per vehicle) and *counted*; a forced claim on stop-line overrun is counted. Tests require both to be zero.
- **Signals** are driven externally (`set_phase`); no timing in the engine. Controllers arrive in Phase 4.
- **Node-free core** (`RefCounted`), enforced by a test scanning for rendering/Node tokens.

## Alternatives considered
- **Wrapping an external simulator (SUMO)**: powerful, but contradicts the custom-Godot decision (ADR-0001) and adds a heavy dependency and IPC.
- **Physics bodies in Godot**: non-deterministic, expensive, tied to rendering.
- **Cell-automaton (Nagel-Schreckenberg)**: cheaper but too coarse for continuous speeds and turning.
- **Static conflict table**: brittle; geometry-derived conflicts stay correct for other layouts.

## Advantages
Deterministic (state hash test), headless, about 488x real time at default demand, easy to test invariants every step.

## Disadvantages
Static geometric conflicts are conservative (protected phases only; opposing lefts are never green together). No lane changing, pedestrians, yellow behaviour or permissive turns yet. Per-vehicle cost grows with vehicle count (see experiments/phase3-sim-throughput).

## Consequences
Phase 2's conflict rule gained the "near" case after the soak test found opposing left-turn paths 1.2 m apart (narrower than a car). The sample network now has six phases: two through phases and one protected phase per approach.
