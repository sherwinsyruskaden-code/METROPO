# Road Network Model (Phase 2)

The road network is explicit data: approaches, lanes, lane connections (turning movements) and static signal groups/phases. It is independent of rendering and of any simulation. The Godot scene *consumes* it; later phases (traffic simulation, RL environment, Python) will read the same data.

**Not in this phase:** vehicles, movement along lanes, signal timing or cycling, controllers, demand, queues, Python or RL.

## Files
| Path | Role |
|---|---|
| `configs/networks/four_way_intersection.json` | The network the game loads (single source of truth). |
| `godot/tests/fixtures/four_way_basic.json` | Frozen copy used by the tests, so editing the config cannot silently change test inputs. |
| `godot/scripts/network/` | Domain model (`RoadNetwork`, `NetApproach`, `NetLane`, `NetConnection`, `NetSignalGroup`, `NetSignalPhase`), `NetworkLoader`, `NetworkValidator`, `NetGeometry`, `NetConflicts`. Typed `RefCounted` classes; **no node types**. |
| `godot/scripts/environment/four_way_intersection.gd` | Builds the junction from the network. |
| `godot/scripts/environment/network_overlay.gd` | Draws lanes and movements (toggle with `O`). |

Decision record: [ADR-0008](../decisions/0008-json-road-network-model.md).

## Conventions
- Units: metres. Origin: junction centre. **North = -Z, East = +X**, Y up. **Right-hand traffic.**
- Points are `[x, z]` pairs (in GDScript a `Vector2` with `x` = X, `y` = Z).
- Seen from above with north up, a positive turn angle is a right turn (clockwise); negative is left.
- IDs: `[A-Za-z][A-Za-z0-9_]*`, unique within each kind. Convention used by the sample: `AP_N`, `LN_N_in0`, `CN_N_in0_left`, `SG_N_thru`, `PH_N_PROTECTED`. IDs are stable names, never inferred from scene-node names.

## Data model
```
network   { schema_version, id, description, coordinate_system, approaches[], lanes[], connections[], signal_groups[], signal_phases[] }
approach  { id, name, outward_dir: [x, z] }              unit vector from the centre out along the arm
lane      { id, approach, direction: "in"|"out", index, width_m, length_m, points: [[x,z],...] }
connection{ id, from_lane, to_lane, movement: "straight"|"left"|"right" }
signal_group { id, connections: [connection ids] }
signal_phase { id, name, green_groups: [group ids] }      order in the file = intended sequence
```
- A lane's `points` are its centre line **in the direction of travel**. `in` lanes end at the junction edge, `out` lanes start there. `index` 0 is the lane nearest the road centre line. `length_m` is declared and must match the geometry.
- A connection joins the end of an `in` lane to the start of an `out` lane on a different approach (no U-turns yet).
- Connection **paths are not stored**; they are derived by one rule: a quadratic Bezier (12 segments) from the in-lane end to the out-lane start, with the control point where the two lane tangents meet (straight movements become straight lines). Any other reader must apply the same rule.
- Signal groups partition the connections (each connection in exactly one group). Phases list groups that are green together. There are **no durations**.

### The sample network (`four_way_basic`)
Four arms, each 2 inbound + 2 outbound lanes of 3.5 m, 60 m long, junction edge at 7 m. Inner inbound lane: left + straight. Outer inbound lane: straight + right. That gives 16 lanes, 16 connections, 8 signal groups (`thru` = straight+right, `left` per approach) and 6 phases: N-S through, E-W through, and one protected phase per approach (`PH_N/S/E/W_PROTECTED`: that approach's through and left groups).

## Validation rules
`NetworkValidator.validate(net)` returns `"CODE: message"` strings; empty means valid.

| Area | Codes |
|---|---|
| Reading | `E_PARSE` (bad JSON, missing/mistyped field), `E_SCHEMA_VERSION` |
| IDs | `E_BAD_ID`, `E_DUP_ID` |
| Approaches | `E_APPROACH_DIR` (not unit), `E_APPROACH_LANES` (needs in and out lanes) |
| Lanes | `E_LANE_APPROACH`, `E_LANE_DIRECTION`, `E_LANE_DIM` (width 2.5-5 m, length > 0), `E_LANE_GEOM` (>= 2 points, length matches), `E_LANE_INDEX` (duplicate), `E_LANE_ALIGN` (parallel to arm axis), `E_LANE_FLOW` (in = towards junction, out = away) |
| Connections | `E_CONN_LANE` (unknown lane), `E_CONN_FROM_DIR`, `E_CONN_TO_DIR`, `E_CONN_SAME_APPROACH`, `E_MOVEMENT_TYPE`, `E_CONN_MOVEMENT` (declared movement must match the geometric turn: straight within 20 degrees, turns 45-135), `E_CONN_DUP`, `E_LANE_DEAD_END`, `E_LANE_UNREACHABLE` |
| Signals | `E_GROUP_EMPTY`, `E_GROUP_CONN`, `E_CONN_NO_GROUP`, `E_CONN_MULTI_GROUP`, `E_NO_PHASES`, `E_PHASE_EMPTY`, `E_PHASE_GROUP`, `E_PHASE_DUP_GROUP`, `E_PHASE_CONFLICT`, `E_GROUP_NEVER_GREEN` |

**Conflict rule** (`NetConflicts`): two movements conflict if they end in the same out lane (*merge*) their paths intersect (*cross*), or their paths pass closer than 2 m (*near*, e.g. opposing left turns, whose paths do not cross but are narrower than a car apart). Movements leaving the same in lane diverge and do not conflict. A phase is invalid if any two movements in its green groups conflict. Conflicts are computed from geometry, not a hand-written table, so they remain correct for other layouts. With the sample data this gives the expected results: opposing left turns conflict (near); a left turn against the opposing through movement, and perpendicular through movements, conflict. Permissive/yielding movements are not modelled.

## How the scene consumes it
`FourWayIntersection` loads the JSON (`res://../configs/...`, i.e. the repo-level `configs/` folder), validates it, and builds nothing (logging every error) if it is invalid. It then creates one `RoadSegment` per approach (named `ArmEast`, ...) from the lanes' count, width and length, rotated to `outward_dir`, plus the junction surface and corner blocks, and a `NetworkOverlay` showing lane centre lines and movement paths (green straight, orange left, blue right).

**Renderer assumptions** (reported by `FourWayIntersection.renderer_problems()`, not data-model rules): straight, axis-aligned arms; equal numbers of equally wide lanes in each direction laid out symmetrically about the arm axis; junction centred on the origin. Networks outside these limits validate but are refused by the renderer.

## Tests (headless, Godot 4.8)
Run everything: `powershell -File godot/tests/run_headless_checks.ps1`. Individually:
- `godot --headless --path godot --script res://tests/test_network_model.gd` (67 checks: valid fixture, geometry, conflicts, 36 invalid variants and parse failures).
- `godot --headless --path godot --script res://tests/test_network_scene.gd` (41 checks: scene matches network lane by lane, overlay, `O` key, invalid network builds nothing).
- `godot --headless --path godot --script res://tests/validate_project.gd` (37 Phase 1 regression checks).

## Rendering cost of the overlay (measured)
`tests/perf_baseline.gd`, 1600x900, VSync on, RTX 4060 Laptop, other apps open, 400 frames per view: about 166 FPS in all three views; 138-158 draw calls and about 3.8-3.9k triangles (Phase 1: 132-152 and about 2.9k); GPU render time 0.31-0.81 ms (Phase 1: 0.26-0.43 ms); 127 nodes. VSync-off numbers were not re-measured. Raw data: `experiments/phase2-render-check/`.

## Limitations
- One hand-written sample network; no editor and no importer.
- Connection geometry is a simple curve, not tuned for vehicle dynamics.
- Conflicts are static geometry only (no yielding, no pedestrians, no timing gaps).
- The data file is read from outside `godot/` through `res://../`, which works when running from the repository but would not survive exporting the game.
- Lane guide lines and the existing painted markings overlap visually; the overlay is for inspection and can be hidden.
