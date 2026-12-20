class_name NetLane
extends RefCounted
## One directed lane. `points` is its centre line in the direction of travel.
## "in" lanes carry traffic towards the junction, "out" lanes away from it.
## `index` counts outwards from the road centre line (0 = innermost lane).

const DIR_IN: String = "in"
const DIR_OUT: String = "out"

var id: String = ""
var approach_id: String = ""
var direction: String = ""
var index: int = 0
var width_m: float = 0.0
var length_m: float = 0.0
var points: PackedVector2Array = PackedVector2Array()


func start_point() -> Vector2:
	return points[0] if points.size() > 0 else Vector2.ZERO


func end_point() -> Vector2:
	return points[points.size() - 1] if points.size() > 0 else Vector2.ZERO
