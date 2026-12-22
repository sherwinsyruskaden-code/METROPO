class_name CitySession
extends Node3D
## A running city: owns the runner (simulation), the views, the camera and the HUD, and
## routes keys. Order each frame: simulate, place vehicles, move the camera, update texts.

signal leave_requested

var config: SessionConfig
var runner := CityRunner.new()
var fleet: VehicleFleetView
var signals: SignalView
var scenery: CityScenery
var sky: SkyView
var camera: CityCamera
var hud: CityHud

var _bars: bool = true


## Builds the city. Returns the problems if the session cannot start (nothing is built).
func start(session: SessionConfig, settings: Dictionary) -> Array[String]:
	config = session
	var errors: Array[String] = runner.setup(session)
	if not errors.is_empty():
		return errors
	var roads := RoadView.new()
	fleet = VehicleFleetView.new()
	signals = SignalView.new()
	scenery = CityScenery.new()
	sky = SkyView.new()
	camera = CityCamera.new()
	hud = CityHud.new()
	for n: Array in [[roads, "Roads"], [scenery, "Scenery"], [signals, "Signals"], [fleet, "Fleet"], [sky, "Sky"], [camera, "Camera"], [hud, "Hud"]]:
		(n[0] as Node).name = n[1]
		add_child(n[0])
	roads.build(runner.city, runner.sim.config.stop_line_offset_m)
	scenery.build(runner.city, runner.sim.config.vehicle_types)
	signals.build(runner.city, runner.sim)
	fleet.setup(runner.sim)
	sky.build(330.0)
	sky.set_quality(int(settings.get("high_quality", 1)) == 1)
	set_time(session.time_of_day)
	camera.setup(runner.city, fleet, settings)
	camera.make_current()
	hud.build(session, runner.city)
	runner.stepped.connect(fleet.on_step)
	runner.restarted.connect(fleet.clear)
	runner.controllers_changed.connect(_on_controller_changed)
	camera.mode_changed.connect(hud.show_mode)
	hud.show_mode(camera.mode)
	hud.show_controller(runner.controller_kind)
	hud.pause_pressed.connect(toggle_pause)
	hud.speed_pressed.connect(runner.change_speed)
	hud.restart_pressed.connect(restart)
	hud.menu_pressed.connect(func() -> void: leave_requested.emit())
	hud.controller_chosen.connect(choose_controller)
	hud.density_changed.connect(set_density)
	hud.view_chosen.connect(choose_view)
	hud.junction_step.connect(camera.next_junction)
	hud.follow_step.connect(camera.follow_neighbour)
	hud.phase_pressed.connect(next_phase)
	hud.time_pressed.connect(next_time)
	hud.refresh(runner, camera)
	return errors


func _process(delta: float) -> void:
	if runner.sim == null:
		return
	var followed: int = camera.followed_id
	var steps: int = runner.advance(delta)
	scenery.advance(steps * runner.dt())
	signals.update_signals()
	fleet.draw(runner.alpha(), 0.0 if runner.paused else delta * runner.speed())
	camera.update(delta)
	if followed >= 0 and camera.followed_id < 0 and camera.mode == CityCamera.Mode.FREE and not fleet.has_vehicle(followed):
		hud.toast("That vehicle has left the city")
	fleet.mark(camera.followed_id)
	if camera.followed_id >= 0:
		hud.show_vehicle(fleet.vehicle(camera.followed_id))
	hud.update(runner, camera, delta)


# ------------------------------------------------------------------------- commands

func toggle_pause() -> void:
	runner.paused = not runner.paused
	hud.refresh(runner, camera)


func restart() -> void:
	runner.restart()
	hud.toast("Restarted with seed %d" % config.seed_value)


func choose_controller(kind: String) -> void:
	if kind == runner.controller_kind:
		return
	var errors: Array[String] = runner.set_controller(kind)
	if not errors.is_empty():
		var before: String = config.controller
		config.controller = kind
		var reason: String = config.policy_problem(runner.city)
		config.controller = before
		hud.toast(reason if reason != "" else errors[0], true)
		hud.show_controller(runner.controller_kind)


func next_controller() -> void:
	var ids: Array[String] = hud.controller_ids()
	choose_controller(ids[(ids.find(runner.controller_kind) + 1) % ids.size()])


func _on_controller_changed(kind: String) -> void:
	hud.show_controller(kind)
	hud.toast("%s now controls the signals" % config.app.controllers[kind]["title"])


func set_density(scale_value: float) -> void:
	runner.sim.demand_scale = clampf(scale_value, 0.0, 3.0)
	hud.refresh(runner, camera)


func next_phase() -> void:
	var k: int = camera.nearest_junction()
	if not runner.next_manual_phase(k):
		hud.toast("Choose the Manual controller to switch the signals yourself")


func set_time(i: int) -> void:
	var night: float = sky.set_time(i)
	scenery.set_night(night)
	fleet.night = night > 0.0


func next_time() -> void:
	set_time(sky.index + 1)
	hud.toast(SkyView.NAMES[sky.index])


func choose_view(mode: int) -> void:
	if mode != CityCamera.Mode.FOLLOW:
		camera.show_preset(mode)
		return
	var id: int = _vehicle_near_view()
	if id < 0 or not camera.follow(id):
		hud.toast("There is no vehicle to follow yet")
		hud.show_mode(camera.mode)


## The vehicle closest to the centre of the picture.
func _vehicle_near_view() -> int:
	var best: int = -1
	var best_angle: float = INF
	for v: SimVehicle in runner.sim.vehicles:
		if fleet.has_vehicle(v.id):
			var to: Vector3 = fleet.transform_of(v.id).origin - camera.global_position
			var angle: float = to.angle_to(-camera.global_basis.z) + to.length() * 0.0005
			if angle < best_angle:
				best_angle = angle
				best = v.id
	return best


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if m.pressed and m.button_index == MOUSE_BUTTON_LEFT:
			var id: int = fleet.pick(camera.project_ray_origin(m.position), camera.project_ray_normal(m.position))
			if id >= 0:
				camera.follow(id)
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_K: toggle_pause()
		KEY_BRACKETLEFT: runner.change_speed(-1)
		KEY_BRACKETRIGHT: runner.change_speed(1)
		KEY_R: restart()
		KEY_C: next_controller()
		KEY_P: next_phase()
		KEY_T: next_time()
		KEY_H: hud.toggle_visible()
		KEY_F1: hud.toggle_help()
		KEY_B:
			_bars = not _bars
			signals.set_bars_visible(_bars)
		KEY_MINUS: set_density(runner.sim.demand_scale - 0.1)
		KEY_EQUAL: set_density(runner.sim.demand_scale + 0.1)
		KEY_1: choose_view(CityCamera.Mode.OVERVIEW)
		KEY_2: choose_view(CityCamera.Mode.INTERSECTION)
		KEY_3: choose_view(CityCamera.Mode.STREET)
		KEY_4: choose_view(CityCamera.Mode.TOP)
		KEY_F: choose_view(CityCamera.Mode.FREE)
		KEY_TAB: camera.next_junction()
		KEY_COMMA: camera.follow_neighbour(-1)
		KEY_PERIOD: camera.follow_neighbour(1)
		KEY_ESCAPE: leave_requested.emit()
