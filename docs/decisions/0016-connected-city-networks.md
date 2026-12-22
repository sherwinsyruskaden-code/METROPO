# ADR-0016: Connected city networks in one engine

- Status: Accepted
- Date: 2026-12-22

## Context
Phases 8-10 joined separate one-junction simulations with a fixed 25 s delay (ADR-0013). That cannot show or model a real road between junctions. A connected 2x2 grid and larger networks are required, while recorded Phase 0-10 results must stay reproducible.

## Decision
Generalise `TrafficSim` instead of writing a second engine. A route is an alternating list of lanes and connections of any length. A new `CityNetwork` reads a short description (junction positions and links, `configs/networks/city/*.json`) and generates every lane, connection and signal group. The road between two junctions is **one lane object**: the exit of one junction is the approach of the next, so queues and spill-back are physical. Each junction has its own `SignalState` and its own sub-network view, so existing controllers and the 28-float observation work per junction without change.

- **Box rule:** a vehicle may enter a junction only if the road beyond has storage for it, counting vehicles already committed.
- **Vehicle types** (length, width, acceleration) come from the simulation config and use a separate random stream.
- **Routing:** the entry movement follows the scenario's turn split; later turns are drawn from the movements allowed by the vehicle's lane, never revisiting a junction where avoidable.

## Alternatives
- Draw the delay-linked corridor as if it were connected: rejected, the picture would disagree with the simulation.
- A separate engine for grids: rejected, two car-following and safety implementations to keep correct.

## Consequences
With one junction and no vehicle types the engine must give identical state hashes to before (tested). No lane changing: a vehicle's lane limits its next turn. Junctions are four-arm and axis-aligned. The delay-linked corridor stays for Phases 8-10.
