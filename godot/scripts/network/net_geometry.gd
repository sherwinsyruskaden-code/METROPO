class_name NetGeometry
extends RefCounted
## Pure 2D ground-plane math for the road network. No nodes, no rendering.
##
## Convention (see docs/architecture/ROAD_NETWORK.md): a Vector2 holds ground
## coordinates (x = world X / east, y = world Z / south). North is -Z.
## Seen from above with north up, a positive signed turn angle is a RIGHT turn
## (clockwise) and a negative one is a LEFT turn.

const BEZIER_SAMPLES: int = 12


static func polyline_length(points: PackedVector2Array) -> float:
	var total: float = 0.0
	for i: int in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	return total


## Unit direction of the first (or last) segment; ZERO if degenerate.
static func start_heading(points: PackedVector2Array) -> Vector2:
	if points.size() < 2:
		return Vector2.ZERO
	return (points[1] - points[0]).normalized()


static func end_heading(points: PackedVector2Array) -> Vector2:
	if points.size() < 2:
		return Vector2.ZERO
	return (points[points.size() - 1] - points[points.size() - 2]).normalized()


## Signed angle in degrees from `from_dir` to `to_dir` (positive = right turn).
static func signed_turn_deg(from_dir: Vector2, to_dir: Vector2) -> float:
	return rad_to_deg(atan2(from_dir.x * to_dir.y - from_dir.y * to_dir.x, from_dir.dot(to_dir)))


## Path through a junction: quadratic Bezier from `p0` (heading `dir0`) to `p2`
## (heading `dir2`). The control point is where the two tangent lines meet; for
## (near-)parallel headings it is the midpoint, giving a straight line.
static func turn_path(p0: Vector2, dir0: Vector2, p2: Vector2, dir2: Vector2) -> PackedVector2Array:
	var control: Vector2 = (p0 + p2) * 0.5
	var hit: Variant = Geometry2D.line_intersects_line(p0, dir0, p2, dir2)
	if hit != null and absf(dir0.cross(dir2)) > 0.01:
		control = hit as Vector2
	var out := PackedVector2Array()
	for i: int in BEZIER_SAMPLES + 1:
		var t: float = float(i) / float(BEZIER_SAMPLES)
		var u: float = 1.0 - t
		out.append(p0 * (u * u) + control * (2.0 * u * t) + p2 * (t * t))
	return out


## Smallest distance between two polylines (metres), measured vertex-to-segment.
static func polyline_distance(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var best: float = INF
	for p: Vector2 in a:
		for j: int in range(1, b.size()):
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, b[j - 1], b[j])))
	for p: Vector2 in b:
		for i: int in range(1, a.size()):
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a[i - 1], a[i])))
	return best


static func polylines_intersect(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for i: int in range(1, a.size()):
		for j: int in range(1, b.size()):
			if Geometry2D.segment_intersects_segment(a[i - 1], a[i], b[j - 1], b[j]) != null:
				return true
	return false
