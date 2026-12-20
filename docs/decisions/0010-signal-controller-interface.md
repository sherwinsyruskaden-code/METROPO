# ADR-0010: Controller interface that owns the phase state machine

- Status: Accepted (revisable)
- Date: 2026-12-20

## Context
Phase 4 needs fixed-time and actuated controllers now, and Phases 5-9 will add RL agents that choose signals through the same simulation. All must be comparable on identical scenarios and seeds.

## Decision
- Controllers are plain `RefCounted` classes with `update(sim)` called before each `sim.step()`; they act only through `sim.set_phase()` and read-only simulation queries.
- The base class owns the green / all-red-clearance / green state machine. Subclasses supply only `_decide(sim)` (next phase). Min/max green, gaps and cycle plans live in subclasses and `configs/controllers/`.
- The all-red clearance replaces yellow; collision safety is guaranteed by junction claims (ADR-0009), not by timing.
- Scenarios are separate JSON files that replace only the demand block; one `Evaluation.run_episode` function runs any (controller, scenario, seed).
- Metrics include unserved vehicles, so results cannot improve by starving traffic.

## Alternatives considered
- **Controllers set phase times in the sim**: couples timing to the engine; harder to swap for an RL agent.
- **Separate controller per phase set**: duplicated clearance logic.
- **SUMO-style signal programs**: more general but needs a program language we do not need yet.

## Advantages
Same code path for baselines, tests and (later) RL environments; deterministic; testable without rendering.

## Disadvantages
No real yellow behaviour; the phase set is whatever the network defines; actuated detector model is idealised (perfect presence detection).

## Consequences
An RL agent can later be a third `SignalController` (or drive the same `set_phase` through the environment interface) with min-green and clearance enforced by the base class.
