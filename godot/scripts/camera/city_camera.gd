class_name CityCamera
extends Camera3D
## Free flight, four presets and vehicle following. Only reads the scene; it never touches
## the simulation, and it leaves every key it does not use to the session.
##
## Free: W A S D move, Space up, Ctrl down and faster (also E / Q), Shift faster, wheel changes the speed, hold the right
## mouse button to look around. Following: drag with the right button to orbit, wheel zooms.

signal mode_changed(mode: int)

enum Mode { FREE, OVERVIEW, INTERSECTION, STREET, TOP, FOLLOW }
## Steep enough to look over a truck or bus standing behind the followed vehicle.
const FOLLOW_PITCH_DEG: float = -24.0
const TITLES: Array[String] = ["Free camera", "City overview", "Intersection", "Street level", "Top-down", "Following"]
const TRANSITION_S: float = 0.9
const FAST: float = 3.0

var mode: int = Mode.OVERVIEW
## Junction shown by the intersection, street and top-down presets.
var junction: int = 0
var followed_id: int = -1
var mouse_sensitivity: float = 0.18      ## degrees per pixel
var fly_speed_mps: float = 25.0

var _city: CityNetwork
var _fleet: VehicleFleetView
var _min_y: float = 1.0
var _max_y: float = 420.0
var _area: Rect2
var _yaw: float = 0.0
var _pitch: float = 0.0
var _velocity := Vector3.ZERO
var _looking: bool = false
var _from: Transform3D
var _to: Transform3D
var _blend: float = 1.0
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = FOLLOW_PITCH_DEG
var _distance: float = 11.0
var _chase_yaw: float = 0.0


func setup(city: CityNetwork, fleet: VehicleFleetView, settings: Dictionary) -> void:
	_city = city
	_fleet = fleet
	mouse_sensitivity = float(settings.get("mouse_sensitivity", mouse_sensitivity))
	fly_speed_mps = float(settings.get("fly_speed_mps", fly_speed_mps))
	_min_y = float(settings.get("min_height_m", _min_y))
	_max_y = float(settings.get("max_height_m", _max_y))
	_area = city.bounds().grow(float(settings.get("margin_m", 220.0)))
	near = 0.15
	far = 2200.0
	fov = 50.0
	junction = 0
	show_preset(Mode.OVERVIEW, true)


## Fly to a preset (OVERVIEW, INTERSECTION, STREET, TOP) or hand over to free flight.
func show_preset(preset: int, instant: bool = false) -> void:
	followed_id = -1
	if preset == Mode.FREE or preset == Mode.FOLLOW:
		_go_free()
		return
	mode = preset
	_from = global_transform
	_to = preset_transform(preset, junction)
	_blend = 1.0 if instant else 0.0
	if instant:
		transform = _to
	_read_angles(_to)
	_velocity = Vector3.ZERO
	mode_changed.emit(mode)


func next_junction(step: int = 1) -> void:
	junction = posmod(junction + step, _city.junctions.size())
	show_preset(mode if mode in [Mode.INTERSECTION, Mode.STREET, Mode.TOP] else Mode.INTERSECTION)


func follow(id: int) -> bool:
	if not _fleet.has_vehicle(id):
		return false
	var fresh: bool = mode != Mode.FOLLOW
	followed_id = id
	mode = Mode.FOLLOW
	_from = global_transform
	_blend = 0.0
	if fresh:
		_orbit_yaw = 0.0
		_orbit_pitch = FOLLOW_PITCH_DEG
	_distance = clampf(_fleet.vehicle(id).length_m * 1.1 + 5.5, 7.0, 22.0)
	_chase_yaw = _fleet.transform_of(id).basis.get_euler().y
	mode_changed.emit(mode)
	return true


func follow_neighbour(step: int) -> void:
	var id: int = _fleet.neighbour_id(followed_id, step)
	if id >= 0:
		follow(id)


## Index of the junction nearest to what the camera looks at.
func nearest_junction() -> int:
	var focus := Vector2(global_position.x, global_position.z)
	var dir: Vector3 = -global_basis.z
	if dir.y < -0.05:
		var hit: Vector3 = global_position + dir * minf(global_position.y / -dir.y, 200.0)
		focus = Vector2(hit.x, hit.z)
	var best: int = 0
	for j: CityNetwork.Junction in _city.junctions:
		if j.position.distance_to(focus) < _city.junctions[best].position.distance_to(focus):
			best = j.index
	return best


func preset_transform(preset: int, junction_index: int) -> Transform3D:
	var b: Rect2 = _city.bounds()
	var p: Vector2 = _city.junctions[clampi(junction_index, 0, _city.junctions.size() - 1)].position
	var at := Vector3(p.x, 0, p.y)
	match preset:
		Mode.INTERSECTION:
			return _looking_at(at + Vector3(13.5, 14.0, 35.0), at + Vector3(-1.5, 0.0, 0.5))
		Mode.STREET:
			return _looking_at(at + Vector3(8.9, 1.75, 15.0), at + Vector3(-3.5, 2.0, -6.0))
		Mode.TOP:
			return Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at + Vector3(0, 78, 0))
	# overview: frame the junctions, not the long entry roads
	var core := Rect2(_city.junctions[0].position, Vector2.ZERO)
	for j: CityNetwork.Junction in _city.junctions:
		core = core.expand(j.position)
	core = core.grow(50.0)
	var c := Vector3(b.get_center().x, 0, b.get_center().y)
	var reach: float = maxf(core.size.x * 0.62, core.size.y)
	return _looking_at(c + Vector3(reach * 0.22, reach * 1.05, reach * 0.80), c + Vector3(0, 0, reach * 0.10))


static func _looking_at(from: Vector3, target: Vector3) -> Transform3D:
	return Transform3D(Basis(), from).looking_at(target, Vector3.UP)


func _go_free() -> void:
	mode = Mode.FREE
	followed_id = -1
	_blend = 1.0
	_velocity = Vector3.ZERO
	_read_angles(global_transform)
	mode_changed.emit(mode)


func _read_angles(t: Transform3D) -> void:
	var f: Vector3 = -t.basis.z
	_pitch = rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))
	_yaw = rad_to_deg(atan2(-f.x, -f.z)) if absf(f.y) < 0.999 else rad_to_deg(t.basis.get_euler().y)


# --------------------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_RIGHT:
			_set_looking(b.pressed)
		elif b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			wheel(1 if b.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
	elif event is InputEventMouseMotion and _looking:
		look((event as InputEventMouseMotion).relative)


func _set_looking(on: bool) -> void:
	_looking = on
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	_set_looking(false)


func wheel(direction: int) -> void:
	if mode == Mode.FOLLOW:
		_distance = clampf(_distance * pow(0.88, direction), 4.0, 60.0)
	else:
		fly_speed_mps = clampf(fly_speed_mps * pow(1.2, direction), 3.0, 200.0)


func look(pixels: Vector2) -> void:
	if mode == Mode.FOLLOW:
		_orbit_yaw = wrapf(_orbit_yaw - pixels.x * mouse_sensitivity, -180.0, 180.0)
		_orbit_pitch = clampf(_orbit_pitch - pixels.y * mouse_sensitivity, -80.0, -2.0)
		return
	if mode != Mode.FREE:
		_go_free()
	_yaw -= pixels.x * mouse_sensitivity
	_pitch = clampf(_pitch - pixels.y * mouse_sensitivity, -89.0, 89.0)


## Wanted direction in camera terms: x right, y up, z backwards.
static func pressed_direction() -> Vector3:
	var d := Vector3.ZERO
	for k: Array in [[KEY_W, Vector3.FORWARD], [KEY_S, Vector3.BACK], [KEY_A, Vector3.LEFT], [KEY_D, Vector3.RIGHT], [KEY_SPACE, Vector3.UP], [KEY_CTRL, Vector3.DOWN], [KEY_E, Vector3.UP], [KEY_Q, Vector3.DOWN]]:
		if Input.is_physical_key_pressed(k[0]):
			d += k[1]
	return d


## Shift is faster in every direction; Ctrl is down at the same fast speed.
static func pressed_fast() -> bool:
	return Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_CTRL)


# -------------------------------------------------------------------------- update

## Called by the session after the vehicles have been placed for this frame.
func update(delta: float) -> void:
	move(pressed_direction(), pressed_fast(), delta)


func move(direction: Vector3, fast: bool, delta: float) -> void:
	if direction != Vector3.ZERO and mode != Mode.FREE:
		_go_free()
	match mode:
		Mode.FREE:
			_fly(direction, fast, delta)
		Mode.FOLLOW:
			_chase(delta)
		_:
			if _blend < 1.0:
				_blend = minf(1.0, _blend + delta / TRANSITION_S)
				global_transform = _mix(_from, _to, _blend)


func _fly(direction: Vector3, fast: bool, delta: float) -> void:
	basis = Basis.from_euler(Vector3(deg_to_rad(_pitch), deg_to_rad(_yaw), 0.0))
	var flat := Basis(Vector3.UP, deg_to_rad(_yaw))
	var wanted: Vector3 = flat * Vector3(direction.x, 0, direction.z)
	wanted.y = direction.y
	if wanted.length_squared() > 1.0:
		wanted = wanted.normalized()
	wanted *= fly_speed_mps * (FAST if fast else 1.0)
	_velocity = _velocity.lerp(wanted, 1.0 - exp(-10.0 * delta))
	position = _inside(position + _velocity * delta)


func _inside(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, _area.position.x, _area.end.x), clampf(p.y, _min_y, _max_y), clampf(p.z, _area.position.y, _area.end.y))


func _chase(delta: float) -> void:
	if not _fleet.has_vehicle(followed_id):
		_go_free()       # it left the city: keep the view where it is
		return
	var t: Transform3D = _fleet.transform_of(followed_id)
	_chase_yaw = lerp_angle(_chase_yaw, atan2(t.basis.z.x, t.basis.z.z), 1.0 - exp(-3.5 * delta))
	var turn := Basis.from_euler(Vector3(deg_to_rad(_orbit_pitch), _chase_yaw + deg_to_rad(_orbit_yaw), 0.0))
	var target: Vector3 = t.origin + Vector3(0, 1.2, 0)
	var place: Vector3 = target + turn * Vector3(0, 0, _distance)
	place.y = maxf(place.y, 0.6)
	var goal: Transform3D = _looking_at(place, target)
	if _blend < 1.0:
		_blend = minf(1.0, _blend + delta / TRANSITION_S)
		goal = _mix(_from, goal, _blend)
	global_transform = goal


static func _mix(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	var s: float = w * w * (3.0 - 2.0 * w)
	var q: Quaternion = a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), s)
	return Transform3D(Basis(q), a.origin.lerp(b.origin, s))
