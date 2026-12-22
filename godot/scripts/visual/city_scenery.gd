class_name CityScenery
extends Node3D
## Buildings, trees and street furniture around the roads of a CityNetwork. Purely
## decorative and generated from a fixed seed, so the same network always looks the same.

const STYLE_WALLS: Array = [
	[Color(0.36, 0.17, 0.115), Color(0.42, 0.26, 0.18), Color(0.48, 0.41, 0.32), Color(0.30, 0.14, 0.11)],
	[Color(0.46, 0.45, 0.43), Color(0.38, 0.39, 0.41), Color(0.52, 0.49, 0.44)],
	[Color(0.16, 0.19, 0.22), Color(0.22, 0.24, 0.25)],
	[Color(0.58, 0.54, 0.47), Color(0.54, 0.45, 0.36), Color(0.60, 0.59, 0.56), Color(0.42, 0.46, 0.45)]]
const LAMP_SPACING_M: float = 32.0
const PLAZA_M: float = 14.0
const DETAIL_RANGE_M: float = 125.0   ## street furniture up to this far along each road

var _city: CityNetwork
var _rng := RandomNumberGenerator.new()
var _half: float
var _lights: Array[Light3D] = []
var _night: float = 0.0


func build(city: CityNetwork) -> void:
	_city = city
	_half = CityNetwork.LANES_PER_DIRECTION * city.lane_width_m
	_rng.seed = hash(city.id)
	_ground()
	_blocks()
	_street_furniture()


## 0 = day, 1 = night: switches the street lights.
func set_night(amount: float) -> void:
	_night = amount
	for l: Light3D in _lights:
		l.visible = amount > 0.05
		l.light_energy = 16.0 * amount


# ----------------------------------------------------------------- ground and blocks

func _ground() -> void:
	var plane := PlaneMesh.new()
	var b: Rect2 = _city.bounds()
	plane.size = Vector2(b.size.x + 5000.0, b.size.y + 5000.0)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = plane
	mi.position = Vector3(b.get_center().x, -0.03, b.get_center().y)
	mi.material_override = VisualMaterials.shader("grass")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _lines(axis: int) -> Array[float]:
	var out: Array[float] = []
	for j: CityNetwork.Junction in _city.junctions:
		var v: float = j.position[axis]
		if not out.any(func(x: float) -> bool: return absf(x - v) < 1.0):
			out.append(v)
	out.sort()
	return out


## The road grid divides the plane into cells; each cell becomes one city block.
func _blocks() -> void:
	var far: float = _city.junction_half_m + _city.arm_length_m + 95.0
	var xs: Array[float] = _lines(0)
	var zs: Array[float] = _lines(1)
	var x_edges: Array[float] = [xs[0] - far]
	x_edges.append_array(xs)
	x_edges.append(xs[-1] + far)
	var z_edges: Array[float] = [zs[0] - far]
	z_edges.append_array(zs)
	z_edges.append(zs[-1] + far)
	var inset: float = _half + RoadView.WALK_W
	for i: int in x_edges.size() - 1:
		for k: int in z_edges.size() - 1:
			var has: Array[bool] = [i > 0, i < x_edges.size() - 2, k > 0, k < z_edges.size() - 2]   # road on W, E, N, S
			var p0 := Vector2(x_edges[i] + (inset if has[0] else 0.0), z_edges[k] + (inset if has[2] else 0.0))
			var p1 := Vector2(x_edges[i + 1] - (inset if has[1] else 0.0), z_edges[k + 1] - (inset if has[3] else 0.0))
			_block(Rect2(p0, p1 - p0), has, "%d_%d" % [i, k])


func _block(r: Rect2, road: Array[bool], tag: String) -> void:
	var kit := SurfaceKit.new()
	var yard := SurfaceKit.new()
	var trees: Array[Transform3D] = []
	# paved forecourt along the roads
	yard.color = Color(0.86, 0.84, 0.80)
	var deep: float = 24.0
	var strips: Array[Rect2] = []
	if road[0]:
		strips.append(Rect2(r.position, Vector2(deep, r.size.y)))
	if road[1]:
		strips.append(Rect2(Vector2(r.end.x - deep, r.position.y), Vector2(deep, r.size.y)))
	if road[2]:
		strips.append(Rect2(r.position, Vector2(r.size.x, deep)))
	if road[3]:
		strips.append(Rect2(Vector2(r.position.x, r.end.y - deep), Vector2(r.size.x, deep)))
	for s: Rect2 in strips:
		var pts := PackedVector2Array([s.position, Vector2(s.end.x, s.position.y), s.end, Vector2(s.position.x, s.end.y)])
		yard.ground(pts, RoadView.KERB_H - 0.012 - 0.002 * strips.find(s))
	yard.attach(self, "Forecourt_" + tag, VisualMaterials.shader("paving"), false)
	# buildings: north and south frontages first, then the gaps on the west and east sides
	for e: int in [2, 3, 0, 1]:
		if not road[e]:
			continue
		var horizontal: bool = e >= 2
		var a: float = (r.position.x if horizontal else r.position.y)
		var b: float = (r.end.x if horizontal else r.end.y)
		# open plazas at the corners keep the junction visible
		if horizontal:
			a += PLAZA_M if road[0] else 0.0
			b -= PLAZA_M if road[1] else 0.0
			for corner: Array in [[road[0], r.position.x + 7.0], [road[1], r.end.x - 7.0]]:
				if corner[0]:
					var z: float = r.position.y + 7.0 if e == 2 else r.end.y - 7.0
					trees.append(_tree_at(Vector2(corner[1], z), 1.0))
		else:
			a += 25.0 if road[2] else 0.0
			b -= 25.0 if road[3] else 0.0
		var t: float = a + 1.5
		while t < b - 12.0:
			var w: float = minf(_rng.randf_range(15.0, 29.0), b - 1.0 - t)
			if b - 1.0 - t - w < 13.0:
				w = b - 1.0 - t
			w = minf(w, 34.0)
			var d: float = _rng.randf_range(14.0, 21.0)
			var setback: float = _rng.randf_range(1.0, 2.2)
			var off: float = setback + d * 0.5
			var at: Vector2
			match e:
				2:
					at = Vector2(t + w * 0.5, r.position.y + off)
				3:
					at = Vector2(t + w * 0.5, r.end.y - off)
				0:
					at = Vector2(r.position.x + off, t + w * 0.5)
				_:
					at = Vector2(r.end.x - off, t + w * 0.5)
			if _rng.randf() < 0.10 and w < 24.0:   # pocket park instead of a building
				for n: int in 5:
					trees.append(_tree_at(at + Vector2(_rng.randf_range(-0.4, 0.4) * w, _rng.randf_range(-0.4, 0.4) * w)))
			else:
				var gap: float = 0.0 if _rng.randf() < 0.6 else _rng.randf_range(1.5, 4.0)
				var yaw: float = {2: PI, 3: 0.0, 0: -PI * 0.5, 1: PI * 0.5}[e]
				_building(kit, at, w - gap, d, yaw)
			t += w
	# trees inside the block
	var inner: Rect2 = r.grow(-34.0)
	if inner.size.x > 10.0 and inner.size.y > 10.0:
		for n: int in mini(26, int(inner.get_area() / 160.0)):
			trees.append(_tree_at(Vector2(_rng.randf_range(inner.position.x, inner.end.x), _rng.randf_range(inner.position.y, inner.end.y))))
	kit.attach(self, "Buildings_" + tag, VisualMaterials.shader("facade"))
	_plant(trees, "Trees_" + tag)


## `yaw` turns the building so that its local +Z side faces the road.
func _building(kit: SurfaceKit, at: Vector2, w: float, d: float, yaw: float) -> void:
	var centre_dist: float = at.distance_to(_city.bounds().get_center())
	var tall: float = clampf(1.25 - centre_dist / 330.0, 0.25, 1.0)
	var style: int = [0, 0, 1, 2, 3, 3][_rng.randi_range(0, 5)]
	var floors: int = int(lerpf(3.0, [5.0, 7.0, 11.0, 6.0][style], _rng.randf() * tall)) + 1
	var fh: float = [3.2, 3.5, 3.6, 3.1][style]
	var h: float = 4.2 + floors * fh
	var walls: Array = STYLE_WALLS[style]
	var wall: Color = walls[_rng.randi_range(0, walls.size() - 1)]
	wall = wall.lightened(_rng.randf() * 0.08)
	var base := Vector3(at.x, RoadView.KERB_H - 0.02, at.y)
	var basis := Basis(Vector3.UP, yaw)
	var seed_value: float = float(_rng.randi_range(0, 400))
	kit.style = Vector2(style, seed_value)
	kit.color = wall
	var top: float = h
	if style == 2 and floors > 8:      # podium with a slimmer tower
		var ph: float = 4.2 + 2 * fh
		kit.box(base, Vector3(w, ph, d), yaw)
		kit.box(base + Vector3(0, ph, 0), Vector3(w * 0.74, h - ph, d * 0.80), yaw)
		_trim(kit, base, ph, w, d, yaw, wall * 0.8, 0.5)
		w *= 0.74
		d *= 0.80
	else:
		kit.box(base, Vector3(w, h, d), yaw)
	_trim(kit, base, h, w, d, yaw, wall * (0.7 if style != 2 else 0.5), 0.9 if style != 2 else 0.4)
	# band above the shops
	kit.color = wall * 0.62
	kit.box(base + Vector3(0, 3.55, 0) + basis.z * 0.0, Vector3(w + 0.30, 0.55, d + 0.30), yaw, true, true, true)
	if style == 0:                    # string courses and pilasters
		kit.color = wall.lightened(0.18)
		for f: int in range(2, floors, 2):
			kit.box(base + Vector3(0, 4.2 + f * fh - 0.12, 0), Vector3(w + 0.16, 0.2, d + 0.16), yaw, true, true, true)
		kit.color = wall * 0.92
		var n: int = int(w / 5.4)
		for i: int in n + 1:
			kit.box(base + basis * Vector3(-w * 0.5 + w * i / maxf(1.0, n), 0, d * 0.5), Vector3(0.42, h, 0.28), yaw, false, false, true)
	elif style == 1:
		kit.color = wall.lightened(0.10)
		var n: int = int(w / 6.4)
		for i: int in n + 1:
			kit.box(base + basis * Vector3(-w * 0.5 + w * i / maxf(1.0, n), 4.1, d * 0.5), Vector3(0.35, h - 4.1, 0.40), yaw, false, false, true)
	elif style == 3:                  # balconies on every second bay of the street side
		var bays: int = int(w / 3.8)
		for f: int in floors:
			for i: int in bays:
				if (i + int(seed_value)) % 2 == 0:
					continue
				var p: Vector3 = base + basis * Vector3(-w * 0.5 + 3.8 * (i + 0.5), 4.2 + f * fh, d * 0.5 + 0.65)
				kit.color = wall.lightened(0.12)
				kit.box(p, Vector3(3.2, 0.16, 1.3), yaw, true, true, true)
				kit.color = Color(0.10, 0.11, 0.12)
				kit.box(p + Vector3(0, 1.0, 0) + basis.z * 0.62, Vector3(3.2, 0.06, 0.06), yaw, true, true, true)
				for k: int in 9:
					kit.box(p + Vector3(0, 0.16, 0) + basis * Vector3(-1.55 + 0.3875 * k, 0, 0.62), Vector3(0.035, 0.85, 0.035), yaw, false, false, true)
	# awnings over some shop fronts
	if _rng.randf() < 0.55:
		kit.color = [Color(0.45, 0.06, 0.05), Color(0.05, 0.20, 0.13), Color(0.06, 0.13, 0.30), Color(0.55, 0.42, 0.18)][_rng.randi_range(0, 3)]
		var aw: float = minf(w * 0.55, 9.0)
		var o: Vector3 = base + basis * Vector3(_rng.randf_range(-0.2, 0.2) * w, 0, d * 0.5)
		var x: Vector3 = basis.x * aw * 0.5
		var plain := Vector2(-1, -1)
		var back: Vector3 = o + Vector3(0, 3.35, 0) + basis.z * 0.16
		var front: Vector3 = o + Vector3(0, 2.75, 0) + basis.z * 1.35
		kit.quad(back - x, back + x, front + x, front - x, plain, plain, plain, plain)
		kit.quad(front - x, front + x, back + x, back - x, plain, plain, plain, plain)
	# roof equipment
	for i: int in _rng.randi_range(1, 4):
		kit.color = Color(0.34, 0.35, 0.36) * _rng.randf_range(0.7, 1.2)
		var s := Vector3(_rng.randf_range(1.4, 3.6), _rng.randf_range(0.9, 2.3), _rng.randf_range(1.4, 3.2))
		kit.box(base + basis * Vector3(_rng.randf_range(-0.32, 0.32) * w, top, _rng.randf_range(-0.30, 0.30) * d), s, yaw, true, false, true)


## Parapet and cornice.
func _trim(kit: SurfaceKit, base: Vector3, h: float, w: float, d: float, yaw: float, color: Color, height: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	kit.color = color
	for s: float in [-1.0, 1.0]:
		kit.box(base + Vector3(0, h - 0.12, 0) + basis.z * s * (d * 0.5), Vector3(w + 0.5, height, 0.42), yaw, true, true, true)
		kit.box(base + Vector3(0, h - 0.12, 0) + basis.x * s * (w * 0.5), Vector3(0.42, height, d + 0.5), yaw, true, true, true)


# ------------------------------------------------------------------------------ trees

func _tree_at(p: Vector2, scale_min: float = 0.8) -> Transform3D:
	var s: float = _rng.randf_range(scale_min, scale_min + 0.5)
	return Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.9, 1.15), s)), Vector3(p.x, 0.05, p.y))


static var _tree_mesh: ArrayMesh

static func _tree() -> ArrayMesh:
	if _tree_mesh == null:
		var k := MeshKit.new()
		k.tube(Vector3.ZERO, Vector3(0.05, 2.9, 0), 0.16, 0.10, 7)
		for i: int in 5:
			var a: float = TAU * i / 5.0 + 0.4
			k.tube(Vector3(0.04, 2.2 + 0.14 * i, 0), Vector3(cos(a) * 1.0, 3.9 + 0.2 * i, sin(a) * 1.0), 0.06, 0.02, 5)
		_tree_mesh = k.commit(60.0)
		_tree_mesh.surface_set_material(0, VisualMaterials.shader("bark"))
		_add_crown(_tree_mesh)
	return _tree_mesh


## Leaf cards spread through several overlapping balls that together form the crown.
static func _add_crown(mesh: ArrayMesh) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var centre := Vector3(0, 4.5, 0)
	var balls: Array[Vector4] = [Vector4(0, 4.7, 0, 1.55), Vector4(0.1, 5.8, 0.1, 1.05)]
	for i: int in 6:
		var a: float = TAU * i / 6.0
		balls.append(Vector4(cos(a) * 1.15, rng.randf_range(3.7, 4.9), sin(a) * 1.15, rng.randf_range(0.9, 1.2)))
	var pos := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for b: Vector4 in balls:
		for i: int in int(34.0 * b.w * b.w):
			var dir := Vector3(rng.randfn(), rng.randfn() * 0.9, rng.randfn()).normalized()
			var c: Vector3 = Vector3(b.x, b.y, b.z) + dir * b.w * rng.randf_range(0.72, 1.0)
			var out: Vector3 = (c - centre) / Vector3(2.3, 2.3, 2.3)
			var n: Vector3 = (dir * 0.55 + out.normalized()).normalized()
			var facing: Vector3 = (n + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.45).normalized()
			var u: Vector3 = facing.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
			var w: Vector3 = facing.cross(u)
			var size: float = rng.randf_range(0.42, 0.62)
			var info := Vector2(clampf(out.length() * 1.15, 0.0, 1.0), rng.randf())
			for q: Array in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
				pos.append(c + (u * q[0] + w * q[1]) * size)
				normals.append(n)
				uv.append(Vector2(q[0] * 0.5 + 0.5, q[1] * 0.5 + 0.5))
				uv2.append(info)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, VisualMaterials.shader("foliage"))


func _plant(spots: Array[Transform3D], node_name: String) -> void:
	if spots.is_empty():
		return
	var colors: Array[Color] = []
	for s: Transform3D in spots:
		colors.append(Color(0.10, 0.17, 0.045).lerp(Color(0.21, 0.23, 0.06), _rng.randf()))
	_instances(node_name, _tree(), spots, colors)


func _instances(node_name: String, mesh: Mesh, spots: Array[Transform3D], colors: Array[Color] = []) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i: int in spots.size():
		mm.set_instance_transform(i, spots[i])
		if not colors.is_empty():
			mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	add_child(mi)
	return mi


# ------------------------------------------------------------------- street furniture

func _street_furniture() -> void:
	var lamps: Array[Transform3D] = []
	var trees: Array[Transform3D] = []
	var benches: Array[Transform3D] = []
	var bins: Array[Transform3D] = []
	var hydrants: Array[Transform3D] = []
	var stops: Array[Transform3D] = []
	for j: CityNetwork.Junction in _city.junctions:
		for side: String in CityNetwork.SIDES:
			var d: Vector2 = CityNetwork.OUTWARD[side]
			var across := Vector2(-d.y, d.x)
			var linked: bool = j.neighbours.has(side)
			var reach: float = DETAIL_RANGE_M
			if linked:
				reach = j.position.distance_to(_city.junctions[int(j.neighbours[side])].position) * 0.5
			for s: float in [-1.0, 1.0]:
				var facing: Vector2 = -across * s   # from the pavement towards the road
				var yaw: float = atan2(facing.x, facing.y)
				var x: float = _city.junction_half_m + (9.0 if s > 0.0 else 9.0 + LAMP_SPACING_M * 0.5)
				while x < reach - 4.0:
					lamps.append(_place(j.position + d * x + across * s * (_half + 0.75), yaw))
					x += LAMP_SPACING_M
				x = _city.junction_half_m + 15.0
				while x < reach - 3.0:
					var spot: Vector2 = j.position + d * x + across * s * (_half + 1.25)
					if not lamps.any(func(l: Transform3D) -> bool: return Vector2(l.origin.x, l.origin.z).distance_to(spot) < 3.5):
						trees.append(_tree_at(spot, 0.72))
					x += 11.0
				if s > 0.0:
					benches.append(_place(j.position + d * (_city.junction_half_m + 20.5) + across * s * (_half + 3.2), yaw))
					bins.append(_place(j.position + d * (_city.junction_half_m + 23.0) + across * s * (_half + 3.2), yaw))
				else:
					hydrants.append(_place(j.position + d * (_city.junction_half_m + 12.5) + across * s * (_half + 0.7), yaw))
			if side == "N" or side == "S":   # bus stop on the exit side of the road
				var f: Vector2 = -across
				stops.append(_place(j.position + d * (_city.junction_half_m + 36.0) + across * (_half + 2.9), atan2(f.x, f.y)))
	_instances("StreetLamps", _lamp_mesh(), lamps)
	_plant(trees, "StreetTrees")
	_instances("Benches", _bench_mesh(), benches)
	_instances("Bins", _bin_mesh(), bins)
	_instances("Hydrants", _hydrant_mesh(), hydrants)
	_instances("BusStops", _bus_stop_mesh(), stops)
	for t: Transform3D in lamps:
		var l := SpotLight3D.new()
		l.position = t * Vector3(0, 7.9, 2.2)
		l.rotation_degrees = Vector3(-90, 0, 0)
		l.spot_range = 19.0
		l.spot_angle = 64.0
		l.spot_angle_attenuation = 0.7
		l.light_color = Color(1.0, 0.77, 0.50)
		l.light_specular = 0.6
		l.visible = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 230.0
		l.distance_fade_length = 60.0
		add_child(l)
		_lights.append(l)


## Local +Z of the placed object points to the road.
func _place(p: Vector2, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, RoadView.KERB_H, p.y))


static func _furniture(k: MeshKit) -> ArrayMesh:
	var m: ArrayMesh = k.commit()
	m.surface_set_material(0, VisualMaterials.shader("furniture"))
	return m


static func _lamp_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	k.use(MeshKit.Mat.METAL, Color(0.10, 0.11, 0.12))
	k.tube(Vector3.ZERO, Vector3(0, 0.9, 0), 0.14, 0.10, 10)
	k.tube(Vector3(0, 0.9, 0), Vector3(0, 7.6, 0), 0.075, 0.055, 8)
	k.tube(Vector3(0, 7.5, 0), Vector3(0, 8.1, 0.8), 0.05, 0.045, 8)
	k.tube(Vector3(0, 8.1, 0.8), Vector3(0, 8.15, 1.9), 0.045, 0.04, 8)
	k.box(Vector3(0, 8.12, 2.2), Vector3(0.30, 0.12, 0.85), 0.04)
	k.use(MeshKit.Mat.LAMP, Color(1.0, 0.80, 0.55))
	k.box(Vector3(0, 8.05, 2.22), Vector3(0.22, 0.04, 0.70))
	return _furniture(k)


static func _bench_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	k.use(MeshKit.Mat.TINT, Color(0.25, 0.14, 0.07))
	for i: int in 4:
		k.box(Vector3(0, 0.45, -0.16 + 0.12 * i), Vector3(1.8, 0.04, 0.09))
	for i: int in 3:
		k.box(Vector3(0, 0.60 + 0.13 * i, -0.27 - 0.03 * i), Vector3(1.8, 0.09, 0.035))
	k.use(MeshKit.Mat.METAL, Color(0.08, 0.08, 0.09))
	for sx: float in [-0.75, 0.75]:
		k.box(Vector3(sx, 0.22, 0.02), Vector3(0.05, 0.44, 0.42))
		k.box(Vector3(sx, 0.66, -0.31), Vector3(0.05, 0.50, 0.05))
	return _furniture(k)


static func _bin_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	k.use(MeshKit.Mat.TINT, Color(0.05, 0.14, 0.10))
	k.tube(Vector3.ZERO, Vector3(0, 0.85, 0), 0.24, 0.27, 12)
	k.use(MeshKit.Mat.METAL, Color(0.12, 0.12, 0.13))
	k.tube(Vector3(0, 0.85, 0), Vector3(0, 0.98, 0), 0.29, 0.16, 12)
	return _furniture(k)


static func _hydrant_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	k.use(MeshKit.Mat.TINT, Color(0.52, 0.045, 0.03))
	k.tube(Vector3.ZERO, Vector3(0, 0.58, 0), 0.12, 0.11, 10)
	k.ellipsoid(Vector3(0, 0.60, 0), Vector3(0.14, 0.13, 0.14))
	k.tube(Vector3(-0.20, 0.42, 0), Vector3(0.20, 0.42, 0), 0.055, -1.0, 8)
	k.tube(Vector3(0, 0.40, 0), Vector3(0, 0.40, 0.19), 0.07, -1.0, 8)
	return _furniture(k)


static func _bus_stop_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	k.use(MeshKit.Mat.METAL, Color(0.16, 0.17, 0.18))
	for p: Vector3 in [Vector3(-2.0, 0, -0.6), Vector3(2.0, 0, -0.6), Vector3(-2.0, 0, 0.6), Vector3(2.0, 0, 0.6)]:
		k.tube(p, p + Vector3(0, 2.45, 0), 0.04, -1.0, 6)
	k.box(Vector3(0, 2.50, 0), Vector3(4.4, 0.10, 1.6), 0.03)
	k.box(Vector3(0, 0.48, -0.35), Vector3(3.2, 0.06, 0.38))
	k.use(MeshKit.Mat.GLASS)
	k.box(Vector3(0, 1.35, -0.6), Vector3(3.9, 1.7, 0.03))
	k.use(MeshKit.Mat.LAMP, Color(0.55, 0.75, 1.0))
	k.box(Vector3(2.0, 1.35, 0.0), Vector3(0.10, 1.7, 1.1), 0.02)
	return _furniture(k)
