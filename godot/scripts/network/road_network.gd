class_name RoadNetwork
extends RefCounted
## In-memory road network: plain data, independent of rendering and simulation.
## Built by NetworkLoader, checked by NetworkValidator. Unique IDs are required
## within each kind (approach, lane, connection, group, phase); lookups return
## the first match, and the validator reports duplicates.

var id: String = ""
var schema_version: int = 0
var approaches: Array[NetApproach] = []
var lanes: Array[NetLane] = []
var connections: Array[NetConnection] = []
var signal_groups: Array[NetSignalGroup] = []
var signal_phases: Array[NetSignalPhase] = []
## Problems found while reading the file (wrong types, missing fields...).
var parse_errors: Array[String] = []

var _approach_by_id: Dictionary = {}
var _lane_by_id: Dictionary = {}
var _connection_by_id: Dictionary = {}
var _group_by_id: Dictionary = {}


## Rebuild lookup tables and derive connection paths. Call after filling the arrays.
func finalize() -> void:
	_approach_by_id.clear()
	_lane_by_id.clear()
	_connection_by_id.clear()
	_group_by_id.clear()
	for a: NetApproach in approaches:
		if not _approach_by_id.has(a.id):
			_approach_by_id[a.id] = a
	for l: NetLane in lanes:
		if not _lane_by_id.has(l.id):
			_lane_by_id[l.id] = l
	for c: NetConnection in connections:
		if not _connection_by_id.has(c.id):
			_connection_by_id[c.id] = c
	for g: NetSignalGroup in signal_groups:
		if not _group_by_id.has(g.id):
			_group_by_id[g.id] = g
	for c: NetConnection in connections:
		_derive_path(c)


func get_approach(approach_id: String) -> NetApproach:
	return _approach_by_id.get(approach_id) as NetApproach


func get_lane(lane_id: String) -> NetLane:
	return _lane_by_id.get(lane_id) as NetLane


func get_connection(connection_id: String) -> NetConnection:
	return _connection_by_id.get(connection_id) as NetConnection


func has_phase(phase_id: String) -> bool:
	for p: NetSignalPhase in signal_phases:
		if p.id == phase_id:
			return true
	return false


func get_group(group_id: String) -> NetSignalGroup:
	return _group_by_id.get(group_id) as NetSignalGroup


## Lanes of one approach and direction ("in"/"out"), ordered by index.
func lanes_of(approach_id: String, direction: String) -> Array[NetLane]:
	var out: Array[NetLane] = []
	for l: NetLane in lanes:
		if l.approach_id == approach_id and l.direction == direction:
			out.append(l)
	out.sort_custom(func(x: NetLane, y: NetLane) -> bool: return x.index < y.index)
	return out


func connections_from(lane_id: String) -> Array[NetConnection]:
	var out: Array[NetConnection] = []
	for c: NetConnection in connections:
		if c.from_lane_id == lane_id:
			out.append(c)
	return out


func _derive_path(c: NetConnection) -> void:
	c.path = PackedVector2Array()
	var from_lane: NetLane = get_lane(c.from_lane_id)
	var to_lane: NetLane = get_lane(c.to_lane_id)
	if from_lane == null or to_lane == null or from_lane.points.size() < 2 or to_lane.points.size() < 2:
		return
	c.path = NetGeometry.turn_path(from_lane.end_point(), NetGeometry.end_heading(from_lane.points),
			to_lane.start_point(), NetGeometry.start_heading(to_lane.points))
