class_name NetworkValidator
extends RefCounted
## Checks a RoadNetwork against the structural rules. Returns a list of
## "CODE: message" strings; an empty list means the network is valid.
## Rules are about the data model only (not about what the renderer can draw).
##
## Codes: E_PARSE E_SCHEMA_VERSION E_BAD_ID E_DUP_ID E_APPROACH_DIR E_APPROACH_LANES
## E_LANE_APPROACH E_LANE_DIRECTION E_LANE_DIM E_LANE_GEOM E_LANE_ALIGN E_LANE_FLOW
## E_LANE_INDEX E_MOVEMENT_TYPE E_CONN_LANE E_CONN_FROM_DIR E_CONN_TO_DIR E_CONN_SAME_APPROACH
## E_CONN_MOVEMENT E_CONN_DUP E_LANE_DEAD_END E_LANE_UNREACHABLE E_GROUP_EMPTY E_GROUP_CONN
## E_CONN_MULTI_GROUP E_CONN_NO_GROUP E_NO_PHASES E_PHASE_EMPTY E_PHASE_GROUP E_PHASE_DUP_GROUP
## E_PHASE_CONFLICT E_GROUP_NEVER_GREEN

const MIN_LANE_WIDTH_M: float = 2.5
const MAX_LANE_WIDTH_M: float = 5.0
const LENGTH_TOLERANCE_M: float = 0.05
const AXIS_TOLERANCE: float = 0.01
const STRAIGHT_MAX_DEG: float = 20.0
const TURN_MIN_DEG: float = 45.0
const TURN_MAX_DEG: float = 135.0


static func validate(net: RoadNetwork) -> Array[String]:
	var errs: Array[String] = []
	errs.append_array(net.parse_errors)
	if net.schema_version != NetworkLoader.SUPPORTED_SCHEMA_VERSION:
		errs.append("E_SCHEMA_VERSION: unsupported schema_version %d (expected %d)" % [
				net.schema_version, NetworkLoader.SUPPORTED_SCHEMA_VERSION])
	_check_ids(net, errs)
	_check_approaches(net, errs)
	_check_lanes(net, errs)
	_check_connections(net, errs)
	_check_signals(net, errs)
	return errs


static func _check_ids(net: RoadNetwork, errs: Array[String]) -> void:
	var pattern: RegEx = RegEx.create_from_string("^[A-Za-z][A-Za-z0-9_]*$")
	var kinds: Dictionary = {
		"approach": net.approaches.map(func(x: NetApproach) -> String: return x.id),
		"lane": net.lanes.map(func(x: NetLane) -> String: return x.id),
		"connection": net.connections.map(func(x: NetConnection) -> String: return x.id),
		"signal group": net.signal_groups.map(func(x: NetSignalGroup) -> String: return x.id),
		"signal phase": net.signal_phases.map(func(x: NetSignalPhase) -> String: return x.id),
	}
	for kind: String in kinds:
		var seen: Dictionary = {}
		for id: String in kinds[kind]:
			if pattern.search(id) == null:
				errs.append("E_BAD_ID: %s id '%s' must match [A-Za-z][A-Za-z0-9_]*" % [kind, id])
			if seen.has(id):
				errs.append("E_DUP_ID: duplicate %s id '%s'" % [kind, id])
			seen[id] = true


static func _check_approaches(net: RoadNetwork, errs: Array[String]) -> void:
	for a: NetApproach in net.approaches:
		if absf(a.outward_dir.length() - 1.0) > AXIS_TOLERANCE:
			errs.append("E_APPROACH_DIR: approach '%s' outward_dir must be a unit vector" % a.id)
		if net.lanes_of(a.id, NetLane.DIR_IN).is_empty() or net.lanes_of(a.id, NetLane.DIR_OUT).is_empty():
			errs.append("E_APPROACH_LANES: approach '%s' needs at least one 'in' and one 'out' lane" % a.id)


static func _check_lanes(net: RoadNetwork, errs: Array[String]) -> void:
	var index_seen: Dictionary = {}
	for l: NetLane in net.lanes:
		var approach: NetApproach = net.get_approach(l.approach_id)
		if approach == null:
			errs.append("E_LANE_APPROACH: lane '%s' references unknown approach '%s'" % [l.id, l.approach_id])
		if l.direction != NetLane.DIR_IN and l.direction != NetLane.DIR_OUT:
			errs.append("E_LANE_DIRECTION: lane '%s' direction must be 'in' or 'out', got '%s'" % [l.id, l.direction])
		if l.width_m < MIN_LANE_WIDTH_M or l.width_m > MAX_LANE_WIDTH_M:
			errs.append("E_LANE_DIM: lane '%s' width_m %.2f outside [%.1f, %.1f]" % [l.id, l.width_m, MIN_LANE_WIDTH_M, MAX_LANE_WIDTH_M])
		if l.length_m <= 0.0:
			errs.append("E_LANE_DIM: lane '%s' length_m must be > 0" % l.id)
		if l.points.size() < 2:
			errs.append("E_LANE_GEOM: lane '%s' needs at least 2 points" % l.id)
			continue
		var measured: float = NetGeometry.polyline_length(l.points)
		if absf(measured - l.length_m) > LENGTH_TOLERANCE_M:
			errs.append("E_LANE_GEOM: lane '%s' length_m %.2f does not match its geometry (%.2f)" % [l.id, l.length_m, measured])
		var key: String = "%s/%s/%d" % [l.approach_id, l.direction, l.index]
		if index_seen.has(key):
			errs.append("E_LANE_INDEX: approach '%s' has two '%s' lanes with index %d" % [l.approach_id, l.direction, l.index])
		index_seen[key] = true
		if approach == null:
			continue
		var heading: Vector2 = NetGeometry.start_heading(l.points)
		if absf(heading.cross(approach.outward_dir)) > AXIS_TOLERANCE:
			errs.append("E_LANE_ALIGN: lane '%s' is not parallel to the axis of approach '%s'" % [l.id, approach.id])
			continue
		var flow: float = heading.dot(approach.outward_dir)
		if l.direction == NetLane.DIR_IN and flow > 0.0:
			errs.append("E_LANE_FLOW: 'in' lane '%s' must travel towards the junction" % l.id)
		elif l.direction == NetLane.DIR_OUT and flow < 0.0:
			errs.append("E_LANE_FLOW: 'out' lane '%s' must travel away from the junction" % l.id)


static func _check_connections(net: RoadNetwork, errs: Array[String]) -> void:
	var pairs: Dictionary = {}
	var used_from: Dictionary = {}
	var used_to: Dictionary = {}
	for c: NetConnection in net.connections:
		var from_lane: NetLane = net.get_lane(c.from_lane_id)
		var to_lane: NetLane = net.get_lane(c.to_lane_id)
		if from_lane == null:
			errs.append("E_CONN_LANE: connection '%s' references unknown from_lane '%s'" % [c.id, c.from_lane_id])
		if to_lane == null:
			errs.append("E_CONN_LANE: connection '%s' references unknown to_lane '%s'" % [c.id, c.to_lane_id])
		var movement_ok: bool = NetConnection.MOVEMENTS.has(c.movement)
		if not movement_ok:
			errs.append("E_MOVEMENT_TYPE: connection '%s' movement must be one of %s, got '%s'" % [c.id, NetConnection.MOVEMENTS, c.movement])
		var pair: String = c.from_lane_id + ">" + c.to_lane_id
		if pairs.has(pair):
			errs.append("E_CONN_DUP: connection '%s' duplicates lane pair %s" % [c.id, pair])
		pairs[pair] = true
		if from_lane == null or to_lane == null:
			continue
		used_from[from_lane.id] = true
		used_to[to_lane.id] = true
		if from_lane.direction != NetLane.DIR_IN:
			errs.append("E_CONN_FROM_DIR: connection '%s' must start on an 'in' lane" % c.id)
		if to_lane.direction != NetLane.DIR_OUT:
			errs.append("E_CONN_TO_DIR: connection '%s' must end on an 'out' lane" % c.id)
		if from_lane.approach_id == to_lane.approach_id:
			errs.append("E_CONN_SAME_APPROACH: connection '%s' returns to its own approach (U-turns are not supported)" % c.id)
		if movement_ok and from_lane.points.size() >= 2 and to_lane.points.size() >= 2:
			var turn: float = NetGeometry.signed_turn_deg(
					NetGeometry.end_heading(from_lane.points), NetGeometry.start_heading(to_lane.points))
			var plausible: bool = false
			match c.movement:
				NetConnection.STRAIGHT:
					plausible = absf(turn) <= STRAIGHT_MAX_DEG
				NetConnection.RIGHT:
					plausible = turn >= TURN_MIN_DEG and turn <= TURN_MAX_DEG
				NetConnection.LEFT:
					plausible = turn <= -TURN_MIN_DEG and turn >= -TURN_MAX_DEG
			if not plausible:
				errs.append("E_CONN_MOVEMENT: connection '%s' is declared '%s' but its geometry turns %.0f degrees" % [c.id, c.movement, turn])
	for l: NetLane in net.lanes:
		if l.direction == NetLane.DIR_IN and not used_from.has(l.id):
			errs.append("E_LANE_DEAD_END: 'in' lane '%s' has no outgoing connection" % l.id)
		elif l.direction == NetLane.DIR_OUT and not used_to.has(l.id):
			errs.append("E_LANE_UNREACHABLE: 'out' lane '%s' has no incoming connection" % l.id)


static func _check_signals(net: RoadNetwork, errs: Array[String]) -> void:
	var group_count_of_conn: Dictionary = {}
	for g: NetSignalGroup in net.signal_groups:
		if g.connection_ids.is_empty():
			errs.append("E_GROUP_EMPTY: signal group '%s' has no connections" % g.id)
		for cid: String in g.connection_ids:
			if net.get_connection(cid) == null:
				errs.append("E_GROUP_CONN: signal group '%s' references unknown connection '%s'" % [g.id, cid])
			group_count_of_conn[cid] = int(group_count_of_conn.get(cid, 0)) + 1
	for c: NetConnection in net.connections:
		var n: int = int(group_count_of_conn.get(c.id, 0))
		if n == 0:
			errs.append("E_CONN_NO_GROUP: connection '%s' belongs to no signal group" % c.id)
		elif n > 1:
			errs.append("E_CONN_MULTI_GROUP: connection '%s' belongs to %d signal groups" % [c.id, n])

	if net.signal_phases.is_empty():
		errs.append("E_NO_PHASES: at least one signal phase is required")
	var ever_green: Dictionary = {}
	for p: NetSignalPhase in net.signal_phases:
		if p.green_group_ids.is_empty():
			errs.append("E_PHASE_EMPTY: phase '%s' has no green groups" % p.id)
		var seen: Dictionary = {}
		var phase_conns: Array[NetConnection] = []
		for gid: String in p.green_group_ids:
			var g: NetSignalGroup = net.get_group(gid)
			if g == null:
				errs.append("E_PHASE_GROUP: phase '%s' references unknown signal group '%s'" % [p.id, gid])
				continue
			if seen.has(gid):
				errs.append("E_PHASE_DUP_GROUP: phase '%s' lists group '%s' twice" % [p.id, gid])
				continue
			seen[gid] = true
			ever_green[gid] = true
			for cid: String in g.connection_ids:
				var c: NetConnection = net.get_connection(cid)
				if c != null:
					phase_conns.append(c)
		for i: int in phase_conns.size():
			for j: int in range(i + 1, phase_conns.size()):
				var why: String = NetConflicts.reason(phase_conns[i], phase_conns[j])
				if why != "":
					errs.append("E_PHASE_CONFLICT: phase '%s' makes '%s' and '%s' green together (%s conflict)" % [
							p.id, phase_conns[i].id, phase_conns[j].id, why])
	for g: NetSignalGroup in net.signal_groups:
		if not ever_green.has(g.id):
			errs.append("E_GROUP_NEVER_GREEN: signal group '%s' is not green in any phase" % g.id)
