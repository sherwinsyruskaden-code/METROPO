class_name NetConflicts
extends RefCounted
## Decides whether two movements can safely be green at the same time.
## Rules (geometry-based, not a hand-written table):
##   - same incoming lane            -> no conflict (movements diverge)
##   - same outgoing lane            -> "merge" conflict
##   - paths intersect in the plane  -> "cross" conflict
##   - paths pass closer than a vehicle fits (CLEARANCE_M) -> "near" conflict
## Returns "" when there is no conflict.

## Centre lines closer than this cannot both carry a vehicle at the same time
## (vehicle width 1.8 m plus a 0.2 m margin).
const CLEARANCE_M: float = 2.0


static func reason(a: NetConnection, b: NetConnection) -> String:
	if a.id == b.id or a.from_lane_id == b.from_lane_id:
		return ""
	if a.to_lane_id == b.to_lane_id:
		return "merge"
	if NetGeometry.polylines_intersect(a.path, b.path):
		return "cross"
	if NetGeometry.polyline_distance(a.path, b.path) < CLEARANCE_M:
		return "near"
	return ""
