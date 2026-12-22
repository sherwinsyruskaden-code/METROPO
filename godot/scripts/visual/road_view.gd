class_name RoadView
extends Node3D
## Draws the road surface, kerbs, pavements and markings of a CityNetwork. Lane positions
## come from the network, so vehicles always drive inside the painted lanes. Read-only.

const KERB_H: float = 0.14
const KERB_W: float = 0.28
const WALK_W: float = 4.2
const RUNOUT_M: float = 160.0      ## roads leaving the city continue visually this far
const MARK_Y: float = 0.012
const WHITE := Color(0.80, 0.80, 0.78)
const YELLOW := Color(0.78, 0.52, 0.06)

var _city: CityNetwork
var _half: float
var _marks := SurfaceKit.new()


func build(city: CityNetwork, stop_line_offset_m: float) -> void:
	_city = city
	_half = CityNetwork.LANES_PER_DIRECTION * city.lane_width_m
	var road := SurfaceKit.new()
	var paving := SurfaceKit.new()
	for j: CityNetwork.Junction in city.junctions:
		_junction_surface(road, j)
		for i: int in 4:
			var side: String = CityNetwork.SIDES[i]
			_corner(paving, j, side, CityNetwork.SIDES[(i + 1) % 4])
			_road(road, j, side)
			_approach_marks(j, side, stop_line_offset_m)
	road.attach(self, "RoadSurface", VisualMaterials.shader("asphalt"), false)
	paving.attach(self, "Pavement", VisualMaterials.shader("paving"), false)
	_marks.attach(self, "Markings", VisualMaterials.shader("marking"), false)


## Length of drawn road from the junction edge outwards; linked roads are split in half.
func _reach(j: CityNetwork.Junction, side: String) -> float:
	if j.neighbours.has(side):
		return j.position.distance_to(_city.junctions[int(j.neighbours[side])].position) * 0.5
	return _city.junction_half_m + _city.arm_length_m + RUNOUT_M


func _at(j: CityNetwork.Junction, side: String, along: float, across: float) -> Vector2:
	var d: Vector2 = CityNetwork.OUTWARD[side]
	return j.position + d * along + Vector2(-d.y, d.x) * across


func _road(kit: SurfaceKit, j: CityNetwork.Junction, side: String) -> void:
	kit.style = Vector2(0, 0)
	var a: float = _city.junction_half_m
	var b: float = _reach(j, side)
	kit.ground(PackedVector2Array([_at(j, side, a, -_half), _at(j, side, b, -_half), _at(j, side, b, _half), _at(j, side, a, _half)]), 0.0,
			PackedVector2Array([Vector2(-_half, a), Vector2(-_half, b), Vector2(_half, b), Vector2(_half, a)]))


## Kerb line from the end of one arm, around the rounded corner, to the end of the next
## (clockwise). The city block lies to the left of this path.
func _corner_path(j: CityNetwork.Junction, side_a: String, side_b: String) -> PackedVector2Array:
	var edge: float = _city.junction_half_m
	var out := PackedVector2Array([_at(j, side_a, _reach(j, side_a), _half)])
	var da: Vector2 = CityNetwork.OUTWARD[side_a]
	var db: Vector2 = CityNetwork.OUTWARD[side_b]
	var centre: Vector2 = j.position + (da + db) * edge
	var r: float = edge - _half
	for i: int in 13:
		var ang: float = PI * 0.5 * i / 12.0
		out.append(centre - db * cos(ang) * r - da * sin(ang) * r)
	out.append(_at(j, side_b, _reach(j, side_b), -_half))
	return out


func _corner(kit: SurfaceKit, j: CityNetwork.Junction, side_a: String, side_b: String) -> void:
	var path: PackedVector2Array = _corner_path(j, side_a, side_b)
	path.reverse()   # block on the right-hand side of the path
	kit.color = Color.WHITE
	kit.style = Vector2(1, 0)
	kit.ribbon(path, 0.0, -0.05, 0.0, KERB_H)
	kit.ribbon(path, 0.0, KERB_H, KERB_W, KERB_H)
	kit.style = Vector2(0, 0)
	kit.ribbon(path, KERB_W, KERB_H, WALK_W, KERB_H)


func _junction_surface(kit: SurfaceKit, j: CityNetwork.Junction) -> void:
	kit.style = Vector2(1, 0)
	for i: int in 4:
		var path: PackedVector2Array = _corner_path(j, CityNetwork.SIDES[i], CityNetwork.SIDES[(i + 1) % 4])
		var ring: PackedVector2Array = path.slice(1, path.size() - 1)
		# up to the edge of the next arm
		ring.append(_at(j, CityNetwork.SIDES[(i + 1) % 4], _city.junction_half_m, _half))
		for k: int in ring.size() - 1:
			kit.ground(PackedVector2Array([j.position, ring[k], ring[k + 1]]), 0.0)


# ----------------------------------------------------------------------- markings

func _rect(j: CityNetwork.Junction, side: String, a0: float, a1: float, c0: float, c1: float) -> void:
	_marks.ground(PackedVector2Array([_at(j, side, a0, c0), _at(j, side, a1, c0), _at(j, side, a1, c1), _at(j, side, a0, c1)]), MARK_Y)


## Seen along `side` (outwards), arriving traffic is on the left: across < 0.
func _approach_marks(j: CityNetwork.Junction, side: String, stop_offset: float) -> void:
	var edge: float = _city.junction_half_m
	var lw: float = _city.lane_width_m
	var stop: float = edge + stop_offset - 0.75
	var reach: float = _reach(j, side)
	_marks.color = WHITE
	var c: float = -_half + 0.45
	while c < _half - 0.3:                                      # zebra crossing
		_rect(j, side, edge + 0.4, edge + 3.4, c, c + 0.45)
		c += 0.95
	_rect(j, side, stop, stop + 0.45, -_half + 0.25, -0.30)    # stop line
	for s: float in [-1.0, 1.0]:                               # edge lines
		_rect(j, side, stop, reach, s * (_half - 0.30) - 0.06, s * (_half - 0.30) + 0.06)
	_rect(j, side, stop + 0.45, stop + 26.0, -lw - 0.06, -lw + 0.06)
	var x: float = stop + 29.0
	while x < reach:
		_rect(j, side, x, minf(x + 3.0, reach), -lw - 0.06, -lw + 0.06)
		x += 9.0
	x = stop + 2.0
	while x < reach:
		_rect(j, side, x, minf(x + 3.0, reach), lw - 0.06, lw + 0.06)
		x += 9.0
	_marks.color = YELLOW
	for o: float in [-0.17, 0.05]:
		_rect(j, side, stop, reach, o, o + 0.12)
	_marks.color = WHITE
	for d: float in [8.0, 24.0]:
		_arrow(j, side, stop + d, -lw * 0.5, NetConnection.LEFT)
		_arrow(j, side, stop + d, -lw * 1.5, NetConnection.RIGHT)


## Straight arrow with a side branch, pointing towards the junction.
func _arrow(j: CityNetwork.Junction, side: String, along: float, across: float, turn: String) -> void:
	var s: float = 1.0 if turn == NetConnection.LEFT else -1.0   # driver's left is towards the centre
	var shapes: Array = [
		[[0.0, -0.08], [0.0, 0.08], [2.6, 0.08], [2.6, -0.08]],
		[[2.4, -0.32], [2.4, 0.32], [3.6, 0.0]],
		[[0.9, 0.0], [1.15, 0.0], [1.75, 0.55], [1.5, 0.55]],
		[[1.28, 0.50], [1.98, 0.50], [1.63, 1.02]],
	]
	for shape: Array in shapes:
		var pts := PackedVector2Array()
		for p: Array in shape:
			pts.append(_at(j, side, along + 3.6 - float(p[0]), across + s * float(p[1])))
		_marks.ground(pts, MARK_Y)
