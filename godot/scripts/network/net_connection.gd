class_name NetConnection
extends RefCounted
## A directed movement from the end of an incoming lane to the start of an
## outgoing lane. `path` is derived (not stored in the file) by NetGeometry.

const STRAIGHT: String = "straight"
const LEFT: String = "left"
const RIGHT: String = "right"
const MOVEMENTS: Array[String] = [STRAIGHT, LEFT, RIGHT]

var id: String = ""
var from_lane_id: String = ""
var to_lane_id: String = ""
var movement: String = ""
## Ground-plane path through the junction; empty if the lanes could not be resolved.
var path: PackedVector2Array = PackedVector2Array()


func path_length_m() -> float:
	return NetGeometry.polyline_length(path)
