# ADR-0006: Defer multi-agent learning

- Status: Accepted (revisable — see Consequences)
- Date: 2026-12-19

## Context
Multi-agent RL adds non-stationarity, credit assignment and coordination issues on top of an unproven simulator and environment.

## Decision
Implement and evaluate a single-agent PPO controller first (Phase 6-7). Introduce independent PPO agents (Phase 8) and MAPPO (Phase 9) only after that is understood and evaluated. GNNs/forecasting are optional (Phase 10).

## Alternatives considered
- Build multi-agent from the start: faster to the headline goal but hard to debug.
- Skip independent PPO and go straight to MAPPO: loses a useful intermediate baseline.

## Advantages
Isolates bugs, builds understanding, gives baselines for later comparison, limits compute.

## Disadvantages
Slower route to the coordination goal; single-intersection results may not transfer directly.

## Consequences
Interfaces must still allow multiple intersections (interfaces/README.md item 7) so Phase 8 needs no redesign. This decision is revisited if the single-agent phase finishes early.
