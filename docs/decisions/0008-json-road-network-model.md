# ADR-0008: JSON road network with plain typed model classes

- Status: Accepted (revisable)
- Date: 2026-12-20

## Context
Phase 2 needs an explicit description of approaches, lanes, connections and signal phases that the Godot scene, the future simulation core (Phase 3) and the future Python backend (Phase 5) can all use. It must not depend on rendering (ADR-0005) and must be easy to validate and test.

## Decision
- Store the network as **JSON** in `configs/networks/` (schema version 1).
- Load it into plain **typed `RefCounted` GDScript classes** (`RoadNetwork`, `NetLane`, ...) with no Node types. Loader, validator, geometry and conflict rules are separate scripts.
- Identify everything by **explicit string IDs**, never by scene-node names.
- Store only topology and lane geometry. **Derive** connection paths (quadratic Bezier) and **conflicts** (merge/cross from geometry) in code.
- Model signals as connection-level **groups** and ordered **phases** of groups, with no durations.
- Validation returns coded error strings; an invalid network is never drawn.

## Alternatives considered
- **Godot `Resource` (.tres) files**: editable in the Inspector, but Godot-specific and unreadable by Python.
- **Scene nodes as the model**: quick, but couples data to rendering and makes IDs depend on node names.
- **YAML or TOML**: friendlier to hand-edit, but Godot has no built-in parser, which would mean a dependency.
- **Store paths and conflict tables in the file**: more explicit, but redundant, easy to let drift, and tedious to author by hand.
- **Generate the file from code**: used once to create the sample, but the committed JSON is the source of truth.

## Advantages
Transport-neutral (Python can read the same file), no dependencies, testable without a scene, validation catches authoring mistakes before they reach rendering or simulation, and conflict rules keep working for other layouts.

## Disadvantages
JSON is verbose and has no comments; no authoring tool yet; the derived-geometry rule must be re-implemented identically in any other language; `res://../configs/` access does not survive game export; typed classes are more code than raw dictionaries.

## Consequences
Phase 3 builds vehicles on lane and connection data and reuses `NetGeometry`/`NetConflicts`. Phase 5 can read the same JSON in Python and must match the documented path rule (or Phase 5 may export derived paths into the file, which would be a schema change). Schema changes bump `schema_version`. If the project is ever exported, the data location needs revisiting.
