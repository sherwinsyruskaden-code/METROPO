class_name VehicleFleetView
extends Node3D
## Draws all vehicles of a TrafficSim with one MultiMesh per vehicle type. Read-only.
##
## The engine moves in 0.1 s steps; this view shows positions interpolated along each
## vehicle's own route between the last two steps (up to 0.1 s of simulated time behind).
## Wheel rotation comes from distance driven, steering from path curvature, brake lights
## from the engine's acceleration, indicators from the vehicle's next movement.

const FADE_M: float = 9.0            ## vehicles dissolve in/out at the ends of the network
const INDICATE_FROM_M: float = 42.0
const DETAIL_M: float = 75.0
const FLOATS: int = 20               ## MultiMesh buffer: 12 transform + 4 colour + 4 custom


class Track:
	extends RefCounted
	var vehicle: SimVehicle
	var starts: PackedFloat64Array      # route distance where each segment begins
	var total_m: float
	var prev_d: float
	var cur_d: float
	var pitch: float = 0.0
	var steer: float = 0.0
	var lean: float = 0.0
	var paint: Color
	var transform: Transform3D
	var seen: int = 0


class Kind:
	extends RefCounted
	var multimesh: MultiMesh
	var far_multimesh: MultiMesh   # simpler model beyond DETAIL_M
	var radius: float
	var base: float
	var front: float      # front bumper to front axle
	var length: float
	var two_wheels: bool
	var data := PackedFloat32Array()
	var far_data := PackedFloat32Array()


var night: bool = false

var _sim: TrafficSim
var _tracks: Dictionary = {}          # vehicle id -> Track
var _types: Dictionary = {}           # type -> Kind
var _stamp: int = 0
var _pools: MultiMesh
var _marker: MeshInstance3D


func setup(sim: TrafficSim) -> void:
	_sim = sim
	var kinds: Dictionary = sim.config.vehicle_types
	if kinds.is_empty():
		kinds = {"car": {"length_m": sim.config.vehicle_length_m, "width_m": sim.config.vehicle_width_m}}
	for type: String in kinds:
		var length: float = kinds[type]["length_m"]
		var full: ArrayMesh = VehicleMeshes.build(type, length, kinds[type]["width_m"])
		var base: float = VehicleMeshes.wheelbase(type, length)
		var kind := Kind.new()
		kind.multimesh = _add_fleet("Fleet_" + type, full)
		kind.far_multimesh = _add_fleet("FleetFar_" + type, MeshLod.reduced(full, 0.2))
		kind.radius = VehicleMeshes.wheel_radius(type)
		kind.base = base
		kind.front = (length - base) * 0.48
		kind.length = length
		kind.two_wheels = type in ["motorcycle", "scooter"]
		_types[type] = kind
	_build_headlight_pools()
	_build_marker()


func _add_fleet(node_name: String, mesh: ArrayMesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = VisualMaterials.shader("vehicle")
	mi.custom_aabb = AABB(Vector3(-2000, -5, -2000), Vector3(4000, 20, 4000))
	add_child(mi)
	return mm


## Call after every simulation step.
func on_step() -> void:
	_stamp += 1
	for v: SimVehicle in _sim.vehicles:
		var t: Track = _tracks.get(v.id) as Track
		if t == null:
			t = Track.new()
			t.vehicle = v
			t.starts = PackedFloat64Array()
			for seg: SimSegment in v.route:
				t.starts.append(t.total_m)
				t.total_m += seg.length_m
			t.paint = VehicleMeshes.paint_for(v.type, v.id)
			t.paint.a = fposmod(v.id * 0.37, 1.0) * 0.55
			t.cur_d = t.starts[v.route_index] + v.s
			_tracks[v.id] = t
		t.prev_d = t.cur_d
		t.cur_d = t.starts[v.route_index] + v.s
		t.seen = _stamp
	if _tracks.size() > _sim.vehicles.size():
		for id: int in _tracks.keys():
			if (_tracks[id] as Track).seen != _stamp:
				_tracks.erase(id)


func clear() -> void:
	_tracks.clear()


## `alpha`: how far real time has moved from the previous to the current step (0..1).
func draw(alpha: float, delta: float) -> void:
	for k: Kind in _types.values():
		k.data.clear()
		k.far_data.clear()
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye: Vector3 = camera.global_position if camera != null else Vector3(0, INF, 0)
	var pools := PackedFloat32Array()
	var blink: bool = fmod(Time.get_ticks_msec() / 1000.0, 0.72) < 0.38
	var smooth_t: float = 1.0 - exp(-delta * 9.0)
	for t: Track in _tracks.values():
		var v: SimVehicle = t.vehicle
		var kind: Kind = _types[v.type]
		var base: float = kind.base
		var d: float = lerpf(t.prev_d, t.cur_d, alpha)
		var front_d: float = d - kind.front
		var p0: Vector2 = _point(t, front_d)
		var p1: Vector2 = _point(t, front_d - base)
		var ahead: Vector2 = _point(t, front_d + 0.4) - p0
		var h: Vector2 = (p0 - p1).normalized()
		var steer: float = clampf(-h.angle_to(ahead), -0.7, 0.7)
		t.steer = lerpf(t.steer, steer, smooth_t)
		t.pitch = lerpf(t.pitch, clampf(v.a, -4.0, 2.0) * 0.0028, smooth_t)
		var basis := Basis(Vector3.UP, atan2(-h.x, -h.y))
		if kind.two_wheels:
			var curve: float = 2.0 * sin(t.steer) / base
			t.lean = lerpf(t.lean, clampf(atan(v.v * v.v * curve / 9.81), -0.6, 0.6), smooth_t)
			basis = basis * Basis(Vector3.BACK, t.lean)
		else:
			basis = basis * Basis(Vector3.RIGHT, t.pitch)
		var mid: Vector2 = p1 + h * (base + kind.front - kind.length * 0.5)
		t.transform = Transform3D(basis, Vector3(mid.x, 0.0, mid.y))
		var fade: float = clampf(minf(d - kind.length, t.total_m - d) / FADE_M, 0.0, 1.0)
		var bits: int = lamp_bits(v, blink) | (8 if night else 0)
		var roll: float = fposmod(-d / kind.radius, TAU)
		(kind.data if eye.distance_squared_to(t.transform.origin) < DETAIL_M * DETAIL_M else kind.far_data).append_array([
				basis.x.x, basis.y.x, basis.z.x, mid.x, basis.x.y, basis.y.y, basis.z.y, 0.0, basis.x.z, basis.y.z, basis.z.z, mid.y,
				t.paint.r, t.paint.g, t.paint.b, t.paint.a, roll, t.steer, float(bits), fade])
		if night:
			var nose: Vector2 = mid + h * (kind.length * 0.5 + 5.2)
			pools.append_array([basis.x.x, 0.0, basis.z.x, nose.x, 0.0, 1.0, 0.0, 0.03, basis.x.z, 0.0, basis.z.z, nose.y, 1.0, 0.93, 0.80, fade])
	for k: Kind in _types.values():
		_write(k.multimesh, k.data, FLOATS)
		_write(k.far_multimesh, k.far_data, FLOATS)
	_write(_pools, pools, 16)


## Brake 1, left 2, right 4. `blink` = indicators in their lit half.
static func lamp_bits(v: SimVehicle, blink: bool) -> int:
	var bits: int = 0
	if v.a < -0.7 or v.v < 0.2:
		bits |= 1
	if blink:
		var i: int = v.route_index
		var movement: String = ""
		if i % 2 == 1:
			movement = v.route[i].connection.movement
		elif i + 1 < v.route.size() and v.route[i].length_m - v.s < INDICATE_FROM_M:
			movement = v.route[i + 1].connection.movement
		if movement == NetConnection.LEFT:
			bits |= 2
		elif movement == NetConnection.RIGHT:
			bits |= 4
	return bits


static func _write(mm: MultiMesh, data: PackedFloat32Array, stride: int) -> void:
	var n: int = data.size() / stride
	if mm.instance_count < n:
		mm.instance_count = n + 32
	mm.visible_instance_count = n
	if n == 0:
		return
	data.resize(mm.instance_count * stride)
	mm.buffer = data


static func _point(t: Track, d: float) -> Vector2:
	var i: int = t.vehicle.route_index
	while i > 0 and d < t.starts[i]:
		i -= 1
	while i + 1 < t.starts.size() and d >= t.starts[i + 1]:
		i += 1
	return t.vehicle.route[i].position_at(d - t.starts[i])


# ---------------------------------------------------------------- selection and extras

## Vehicle id nearest to a camera ray, or -1.
func pick(origin: Vector3, direction: Vector3) -> int:
	var best: int = -1
	var best_t: float = INF
	for id: int in _tracks:
		var t: Track = _tracks[id]
		var c: Vector3 = t.transform.origin + Vector3(0, 0.8, 0)
		var along: float = (c - origin).dot(direction)
		if along <= 0.0 or along > best_t:
			continue
		var miss: float = (origin + direction * along).distance_to(c)
		if miss < maxf(t.vehicle.length_m * 0.5, 1.4) + along * 0.008:
			best = id
			best_t = along
	return best


## Instances in the detailed and in the simple models (tests).
func drawn_counts() -> Vector2i:
	var n := Vector2i.ZERO
	for k: Kind in _types.values():
		n += Vector2i(k.multimesh.visible_instance_count, k.far_multimesh.visible_instance_count)
	return n


func has_vehicle(id: int) -> bool:
	return _tracks.has(id)


func vehicle(id: int) -> SimVehicle:
	return (_tracks[id] as Track).vehicle if _tracks.has(id) else null


func transform_of(id: int) -> Transform3D:
	return (_tracks[id] as Track).transform


## Next vehicle id after `id` in the order of ids (wraps around); -1 if there is none.
func neighbour_id(id: int, step: int) -> int:
	var ids: Array = _tracks.keys()
	if ids.is_empty():
		return -1
	ids.sort()
	var i: int = ids.bsearch(id)
	if i >= ids.size() or ids[i] != id:
		return ids[i % ids.size()] if step > 0 else ids[posmod(i - 1, ids.size())]
	return ids[posmod(i + step, ids.size())]


func mark(id: int) -> void:
	_marker.visible = _tracks.has(id)
	if _marker.visible:
		var t: Track = _tracks[id]
		var height: float = 4.2 if t.vehicle.length_m > 6.0 else 2.6
		_marker.position = t.transform.origin + Vector3(0, height + 0.15 * sin(Time.get_ticks_msec() * 0.005), 0)


func _build_marker() -> void:
	_marker = MeshInstance3D.new()
	_marker.name = "Marker"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.38
	cone.bottom_radius = 0.0
	cone.height = 0.7
	cone.radial_segments = 4
	cone.rings = 0
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.15, 0.75, 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cone.material = m
	_marker.mesh = cone
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.visible = false
	add_child(_marker)


## Light patch on the road in front of each vehicle at night (much cheaper than lights).
func _build_headlight_pools() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(5.2, 11.0)
	quad.material = VisualMaterials.shader("headlight_pool")
	_pools = MultiMesh.new()
	_pools.transform_format = MultiMesh.TRANSFORM_3D
	_pools.use_colors = true
	_pools.mesh = quad
	var mi := MultiMeshInstance3D.new()
	mi.name = "HeadlightPools"
	mi.multimesh = _pools
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2000, -5, -2000), Vector3(4000, 20, 4000))
	add_child(mi)
