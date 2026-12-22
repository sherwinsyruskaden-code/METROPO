class_name SimVehicle
extends RefCounted
## Simulation state of one vehicle. `s` is the position of the FRONT bumper along
## the current segment; the rear is `length_m` behind it and may lie on the
## previous segment of the route. Plain data: no rendering types.

var id: int = 0
## Alternating lanes (even index) and junction connections (odd index); ends on a lane.
var route: Array[SimSegment] = []
var route_index: int = 0
var s: float = 0.0
var v: float = 0.0
var a: float = 0.0
var length_m: float = 4.5
var width_m: float = 1.8
var desired_speed_mps: float = 13.9
var max_accel_mps2: float = 2.0
var comfort_decel_mps2: float = 3.0
## Vehicle type name from the simulation config ("car" when the config lists no types).
var type: String = "car"
var approach_id: String = ""
var movement: String = ""
## True while this vehicle holds the right to use a connection (see TrafficSim);
## `claim_index` is that connection's index in `route`.
var has_claim: bool = false
var claim_index: int = -1
var spawn_time_s: float = 0.0
var stopped_time_s: float = 0.0   # total time spent (almost) standing still
var stops: int = 0
var _was_stopped: bool = false


func segment() -> SimSegment:
	return route[route_index]


## The connection this vehicle is on or will use next (the last one on its final lane).
func connection_id() -> String:
	var i: int = route_index if route_index % 2 == 1 else route_index + 1
	return route[mini(i, route.size() - 2)].id


## Distance from the start of the route to the front bumper.
func route_distance_m() -> float:
	var d: float = s
	for i: int in route_index:
		d += route[i].length_m
	return d
