class_name SimSegment
extends RefCounted
## One drivable stretch: a lane or a junction connection. Holds its geometry
## (ground-plane polyline) and the vehicles currently on it, ordered rear -> front.

const KIND_LANE: String = "lane"
const KIND_CONNECTION: String = "connection"

var id: String = ""
var kind: String = KIND_LANE
var points: PackedVector2Array = PackedVector2Array()
var length_m: float = 0.0
var speed_limit_mps: float = 13.9
## For connections only: the NetConnection this segment represents.
var connection: NetConnection = null
## Junction this segment belongs to (connections) or leads to (approach lanes); -1 for exits.
var junction_index: int = -1
## Lanes: road space promised to vehicles that are crossing the junction towards it.
var reserved_m: float = 0.0
## Connections: lane they lead to, and the signal that controls them.
var to_segment: SimSegment = null
var signals: SignalState = null
## Vehicles on this segment sorted by `s` ascending (rear-most first).
var vehicles: Array[SimVehicle] = []

var _cumulative: PackedFloat64Array = PackedFloat64Array()


func setup(segment_id: String, segment_kind: String, polyline: PackedVector2Array, limit_mps: float) -> void:
	id = segment_id
	kind = segment_kind
	points = polyline
	speed_limit_mps = limit_mps
	_cumulative = PackedFloat64Array()
	_cumulative.append(0.0)
	for i: int in range(1, points.size()):
		_cumulative.append(_cumulative[i - 1] + points[i].distance_to(points[i - 1]))
	length_m = _cumulative[_cumulative.size() - 1]


## Ground position at distance `s` along the segment. Outside [0, length] the
## position is extrapolated along the first/last piece of the polyline.
func position_at(s: float) -> Vector2:
	var n: int = points.size()
	if s <= 0.0:
		return points[0] + (points[1] - points[0]).normalized() * s
	if s >= length_m:
		return points[n - 1] + (points[n - 1] - points[n - 2]).normalized() * (s - length_m)
	for i: int in range(1, n):
		if s <= _cumulative[i]:
			var piece: float = _cumulative[i] - _cumulative[i - 1]
			var t: float = (s - _cumulative[i - 1]) / piece if piece > 0.0 else 0.0
			return points[i - 1].lerp(points[i], t)
	return points[n - 1]


## Unit travel direction at distance `s`.
func heading_at(s: float) -> Vector2:
	var n: int = points.size()
	var clamped: float = clampf(s, 0.0, length_m)
	for i: int in range(1, n):
		if clamped <= _cumulative[i] or i == n - 1:
			return (points[i] - points[i - 1]).normalized()
	return Vector2.RIGHT


func insert_vehicle(v: SimVehicle) -> void:
	var i: int = vehicles.size()
	while i > 0 and vehicles[i - 1].s > v.s:
		i -= 1
	vehicles.insert(i, v)
