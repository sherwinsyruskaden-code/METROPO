class_name NetConflicts
extends RefCounted
## Decides whether two movements can safely be green at the same time.
## Rules (geometry-based, not a hand-written table):
##   - same incoming lane            -> no conflict (movements diverge)
##   - same outgoing lane            -> "merge" conflict
##   - paths intersect in the plane  -> "cross" conflict
## Returns "" when there is no conflict.


static func reason(a: NetConnection, b: NetConnection) -> String:
	if a.id == b.id or a.from_lane_id == b.from_lane_id:
		return ""
	if a.to_lane_id == b.to_lane_id:
		return "merge"
	if NetGeometry.polylines_intersect(a.path, b.path):
		return "cross"
	return ""
