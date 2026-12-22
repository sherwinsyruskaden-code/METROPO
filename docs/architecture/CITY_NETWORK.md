# City networks (Phase 14)

Decision: [ADR-0016](../decisions/0016-connected-city-networks.md). Files: `configs/networks/city/*.json`; loader `godot/scripts/city/city_network.gd`.

| Id | Junctions | Entry roads |
|---|---|---|
| `single` | 1 | 4 |
| `corridor3` | 3 in a row | 8 |
| `grid2x2` | 4 (I0 north-west, I1 north-east, I2 south-west, I3 south-east) | 8 |
| `custom` | yours; ships as a 3 x 2 example | 10 |

## Make your own
Edit `custom.json` or add a file; every file in the folder appears on the startup screen.
```json
{
  "schema_version": 1, "id": "my_city", "title": "My city", "description": "Shown on the startup screen.",
  "lane_width_m": 3.5, "junction_half_m": 12.0, "arm_length_m": 90.0,
  "junctions": [{"id": "I0", "position": [0, 0]}, {"id": "I1", "position": [170, 0]}],
  "links": [{"from": "I0", "side": "E", "to": "I1"}]
}
```
`side` is the side of `from` where the road leaves. Positions are metres (x east, y south). Junctions have four arms; linked junctions must share a row or column and leave at least 60 m of road between them; at most 16 junctions. A side without a link becomes an entry road. Mistakes are listed on the startup screen.

## How it works
- A road between two junctions is **one** lane object per lane: exit of one junction, approach of the next. A queue on it is physical and can fill the road.
- Each junction has its own signal state, controller and local view with the same phase ids, so controllers and trained agents work at any junction.
- A vehicle's route is drawn when it enters: a turn at every junction it reaches, from the turn shares of its entry road.
- Conflicts: a vehicle claims its movement before entering; conflicting movements cannot be claimed together. It also needs free room behind the junction (box rule), so spill-back stops traffic at the line instead of blocking the junction.
- Demand is given per side (`AP_N`) or per entry road (`I0_AP_N`), in vehicles per hour with an optional time profile.

`tests/test_city.gd` covers geometry, invalid files, collisions under heavy demand, spill-back, reproducibility and bit-identical results for the earlier one-junction engine.

## Trained agents
Agents exist only for the networks they were trained on (`policies` in `configs/app/app.json`). The corridor agents come from Phases 9-10, where the corridor was three separate simulations with a fixed delay. They run on `corridor3` **without retraining**; their recorded scores do not apply to this road network.
