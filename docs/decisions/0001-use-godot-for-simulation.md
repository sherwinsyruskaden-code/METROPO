# ADR-0001: Use Godot 4 for simulation and visualisation

- Status: Accepted (revisable — see Consequences)
- Date: 2026-12-19

## Context
METROPO needs a custom 3D simulator with good visuals on a laptop GPU, free and local. SUMO was rejected by the owner in favour of a custom build.

## Decision
Use Godot 4 as the simulation and 3D visualisation engine, with GDScript (C# only if profiling later justifies it).

## Alternatives considered
- SUMO (+ separate viewer): mature traffic models, weak custom 3D visuals, rejected by the owner's direction.
- Unity / Unreal: powerful but heavier, licensing or footprint concerns.
- Pure Python (e.g. pygame/Panda3D): simple AI integration but weaker 3D tooling.
- Bevy/custom engine: too much non-project work.

## Advantages
Free, MIT licensed, small install, good Windows and 3D support, fast iteration, headless run mode available, scene system suits road/intersection assets.

## Disadvantages
GDScript is slower than compiled code for heavy per-vehicle logic; smaller ecosystem than Unity; we write vehicle dynamics ourselves; Godot-to-Python bridge must be built.

## Consequences
Simulation logic must be kept independent of rendering so it can be profiled and, if needed, ported (e.g. to C#, GDExtension, or Python) without redesign. Revisit if headless throughput is inadequate (measure in Phase 3).
