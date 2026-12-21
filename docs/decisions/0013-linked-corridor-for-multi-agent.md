# ADR-0013: Multi-intersection model = linked corridor of single-intersection simulations

- Status: Accepted (revisable)
- Date: 2026-12-21

## Context
Phase 8 needs several intersections with one agent each. The traffic engine (ADR-0009) simulates one intersection: one network, one signal state, vehicles live on one lane/connection/lane route. A true road network (shared segments, routing across nodes, spill-back between junctions) would mean rewriting the engine's core and every test built on it.

## Decision
Model a **corridor**: N independent `TrafficSim` instances in a west-east row, advanced in lock-step by `CorridorEnvironment` (n = 1 is exactly the old environment, and a test checks this).
- Coupling: a vehicle leaving intersection k through its east (west) exit re-enters intersection k+1 (k-1) at its west (east) approach after a fixed `link_delay_s` (25 s, about 350 m at 14 m/s). It is injected through `TrafficSim.inject_arrival` and enters when there is room, exactly like demand vehicles; its route at the next intersection is drawn from that approach's scenario turn split.
- Link-fed approaches have no demand of their own. All other approaches follow the scenario, with seeds `seed + k`.
- One agent per intersection, local observation (28 floats, unchanged) and local reward. The protocol already keys everything by intersection id (ADR-0011), so only the server grew (`--config=corridor3`).
- Independent PPO: separate network, optimiser and rollout buffer per agent (`train_multi.py`); no shared parameters.

## Alternatives considered
- **Full road network in the engine**: realistic, but weeks of work for Phase 8, and it would put the verified single-intersection engine at risk.
- **Independent intersections with no coupling**: trivial, but then the agents are not interacting and the experiment says nothing about multi-agent effects.

## Limitations (stated up front)
Queues do not spill back across a link (a full approach blocks only its own entry; blocked arrivals count as halted, as before); link travel is a fixed delay with no platoon dispersion; vehicles cross the corridor only west-east or east-west and leave through any exit of the last intersection; per-intersection metrics count a through vehicle once per intersection. Results are about this model, not about real road networks.

## Consequences
Phase 9 (MAPPO) can use the same environment with a centralised critic over all observations. If a real network is needed later, `CorridorEnvironment` is the piece to replace; the protocol and Python side stay.
