class_name SimVehicle
extends RefCounted
## Simulation state of one vehicle. `s` is the position of the FRONT bumper along
## the current segment; the rear is `length_m` behind it and may lie on the
## previous segment of the route. Plain data: no rendering types.

var id: int = 0
var route: Array[SimSegment] = []   # [in lane, connection, out lane]
var route_index: int = 0
var s: float = 0.0
var v: float = 0.0
var a: float = 0.0
var length_m: float = 4.5
var width_m: float = 1.8
var desired_speed_mps: float = 13.9
var approach_id: String = ""
var movement: String = ""
## True while this vehicle holds the right to use its connection (see TrafficSim).
var has_claim: bool = false
var spawn_time_s: float = 0.0
var stopped_time_s: float = 0.0   # total time spent (almost) standing still
var stops: int = 0
var _was_stopped: bool = false


func segment() -> SimSegment:
	return route[route_index]


func connection_id() -> String:
	return route[1].id
