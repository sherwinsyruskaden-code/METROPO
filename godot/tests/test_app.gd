extends SceneTree
## Application layer (Phases 12-14): session choices, real-time runner, views that must
## agree with the simulation, camera and HUD. Headless. Parts are independent:
##   godot --headless --path godot --script res://tests/test_app.gd [-- --part=<name>]

var _failures: int = 0
var _checks: int = 0
var _app: AppConfig


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if ok:
		print("  PASS  ", what)
	else:
		_failures += 1
		print("  FAIL  ", what)


func _run() -> void:
	print("== METROPO test_app ==")
	_app = AppConfig.load_file()
	_check(_app.errors.is_empty(), "app.json loads %s" % [_app.errors])
	var parts: Dictionary = {"session": _test_session, "runner": _test_runner, "views": _test_views, "camera": _test_camera, "shell": _test_shell, "launch": _test_every_launch}
	var only: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			only = arg.substr(7)
	for part: String in parts:
		if only == "" or only == part:
			await (parts[part] as Callable).call()
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _session(network: String, controller: String, density: String, seed_value: int = 1) -> SessionConfig:
	var s: SessionConfig = SessionConfig.create(_app)
	s.network_id = network
	s.controller = controller
	s.density = density
	s.seed_value = seed_value
	return s


func _runner(s: SessionConfig) -> CityRunner:
	var r := CityRunner.new()
	var errors: Array[String] = r.setup(s)
	_check(errors.is_empty(), "%s / %s / %s starts %s" % [s.network_id, s.controller, s.density, errors])
	return r


func _test_session() -> void:
	var defaults: SessionConfig = SessionConfig.create(_app)
	_check(defaults.problems().is_empty() and defaults.controller != "manual", "defaults can start and drive the signals automatically")
	var junctions: Dictionary = {"single": 1, "corridor3": 3, "grid2x2": 4, "custom": 6}
	for id: String in junctions:
		var r: CityRunner = _runner(_session(id, "actuated", "medium"))
		_check(r.sim.junction_count() == junctions[id] and r.controllers.size() == junctions[id], "%s loads %d junctions, one controller each" % [id, junctions[id]])
	var kinds: Dictionary = {"manual": ManualController, "fixed_time": FixedTimeController, "actuated": ActuatedController}
	for kind: String in kinds:
		var r: CityRunner = _runner(_session("single", kind, "medium"))
		_check(is_instance_of(r.controllers[0], kinds[kind]), "%s creates its own controller type" % kind)
	var arrivals: Array[int] = []
	for density: String in ["light", "medium", "heavy"]:
		var r: CityRunner = _runner(_session("single", "actuated", density))
		for i: int in 6000:
			r.step()
		arrivals.append(r.sim.spawned + r.sim.pending_arrivals())
	_check(arrivals[0] < arrivals[1] and arrivals[1] < arrivals[2], "density decides the traffic: %s arrivals in 600 s" % [arrivals])
	var rush: SimConfig = _session("single", "actuated", "rush_hour").sim_config(CityNetwork.load_id("single"))
	_check(rush.demand_multiplier(0.0) < rush.demand_multiplier(700.0) and rush.demand_multiplier(2200.0) < rush.demand_multiplier(700.0), "rush hour rises and falls")
	var custom: SessionConfig = _session("single", "actuated", "custom")
	custom.custom_rates = {"AP_N": 0.0, "AP_E": 0.0, "AP_S": 0.0, "AP_W": 600.0}
	var west: CityRunner = _runner(custom)
	for i: int in 1200:
		west.step()
	_check(west.sim.spawned > 5 and west.sim.vehicles.all(func(v: SimVehicle) -> bool: return v.route[0].id.contains("_LN_W_")), "custom demand only enters where it was asked for")
	custom.custom_rates["AP_W"] = 0.0
	_check(custom.problems().size() == 1, "zero custom demand is refused")
	_check(_session("nowhere", "actuated", "medium").problems().size() == 1, "unknown network is refused")
	_check(_session("single", "magic", "medium").problems().size() == 1, "unknown controller is refused")
	_check(_session("single", "mappo", "medium").problems()[0].contains("two junctions"), "MAPPO on one junction is explained")
	_check(_session("custom", "ippo", "medium").problems()[0].contains("trained"), "a network without trained agents is explained")
	var missing: AppConfig = AppConfig.load_file()
	missing.policies = {"ippo": {"grid2x2": {"dir": "experiments/policies/does_not_exist", "create": "COMMAND"}}}
	var s: SessionConfig = SessionConfig.create(missing)
	s.controller = "ippo"
	_check(s.problems().size() == 1 and s.problems()[0].contains("COMMAND"), "missing policy files name the command that creates them")
	var shared: AppConfig = AppConfig.load_file()
	for id: String in ["single", "grid2x2", "custom"]:
		var net: CityNetwork = CityNetwork.load_id(id)
		var used: Array[String] = shared.policy_files("shared_ppo", net)
		_check(used.size() == net.junctions.size() and used.count(used[0]) == used.size(), "shared PPO uses one policy at every junction of %s" % id)
	# Four different policy files must give four agents that act on their own weights.
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/policy_tiny.json"))
	var files: Array[String] = []
	for i: int in 4:
		var bias: Array = (fixture["layers"] as Array).back()["b"]
		for k: int in bias.size():
			bias[k] = 100.0 if k == i else 0.0      # agent i always chooses action i
		files.append("user://test_policy_%d.json" % i)
		var f := FileAccess.open(files[i], FileAccess.WRITE)
		f.store_string(JSON.stringify(fixture))
		f.close()
	var grid: CityNetwork = CityNetwork.load_id("grid2x2")
	var agent_errors: Array[String] = []
	var agents: Array[SignalController] = CityControllers.learned(files, grid, agent_errors)
	_check(agent_errors.is_empty() and agents.size() == 4, "one agent per junction from four policy files %s" % [agent_errors])
	var r4: CityRunner = _runner(_session("grid2x2", "actuated", "medium"))
	r4.controllers = agents
	for i: int in 1200:
		r4.step()
	_check(agents[0].switches == 1 and agents[1].switches > 3 and agents[3].switches > 3, "each agent follows its own policy (switches %s)" % [agents.map(func(c: SignalController) -> int: return c.switches)])
	for f: String in files:
		DirAccess.remove_absolute(f)
	var errors: Array[String] = []
	var parsed: SessionConfig = SessionConfig.create(_app)
	_check(parsed.apply_arguments(PackedStringArray(["--network=corridor3", "--controller=fixed_time", "--density=heavy", "--seed=9"]), errors)
			and parsed.network_id == "corridor3" and parsed.controller == "fixed_time" and parsed.density == "heavy" and parsed.seed_value == 9, "command line fills the session")


func _test_runner() -> void:
	# The same steps in a plain loop and through the frame-driven runner with views attached.
	var plain: CityRunner = _runner(_session("grid2x2", "actuated", "medium", 5))
	for i: int in 1500:
		plain.step()
	var session := CitySession.new()
	root.add_child(session)
	_check(session.start(_session("grid2x2", "actuated", "medium", 5), _app.camera).is_empty(), "session with views starts headless")
	session.set_process(false)
	var rng := RandomNumberGenerator.new()
	var r: CityRunner = session.runner
	while roundi(r.sim.time_s * 10.0) < 1500:
		r.advance(minf(rng.randf_range(0.001, 0.05), (1500 - roundi(r.sim.time_s * 10.0)) * 0.1))
		session.signals.update_signals()
		session.fleet.draw(r.alpha(), 0.016)
		session.camera.move(Vector3(1, 0, -1), true, 0.016)
	_check(r.sim.state_hash() == plain.sim.state_hash(), "irregular frames, views and camera do not change the simulation")
	var st: Dictionary = r.stats()
	_check(int(st["vehicles"]) == r.sim.vehicles.size() and float(st["throughput_vph"]) > 0.0 and float(st["mean_travel_s"]) > 10.0, "statistics: %s" % [st])
	r.paused = true
	var t: float = r.sim.time_s
	r.advance(1.0)
	_check(r.sim.time_s == t, "pause stops the simulation")
	r.paused = false
	_check(r.set_controller("fixed_time").is_empty() and r.controller_kind == "fixed_time", "controller can be swapped while running")
	r.step()
	_check(r.sim.junction_signals.all(func(s: SignalState) -> bool: return s.current_phase_id == ""), "all signals are red during the handover")
	for i: int in 40:
		r.step()
	_check(r.sim.junction_signals.all(func(s: SignalState) -> bool: return s.current_phase_id != ""), "the new controller then takes over")
	r.set_controller("manual")
	for i: int in 60:
		r.step()
	var before: String = r.sim.junction_signals[2].current_phase_id
	_check(r.next_manual_phase(2), "manual phase change accepted")
	r.step()
	_check(r.sim.junction_signals[2].current_phase_id == "", "manual change also goes through all red")
	for i: int in 40:
		r.step()
	_check(r.sim.junction_signals[2].current_phase_id != before and r.sim.junction_signals[0].current_phase_id == before, "only the chosen junction changed")
	_check(r.sim.collisions == 0, "no collisions during the swaps")
	r.restart()
	_check(r.sim.time_s == 0.0 and r.sim.vehicles.is_empty() and r.stats()["throughput_vph"] == 0.0, "restart clears traffic and statistics")
	r.sim.demand_scale = 0.0
	for i: int in 600:
		r.step()
	_check(r.sim.spawned == 0, "density slider at zero stops arrivals")
	session.free()


func _test_views() -> void:
	var r: CityRunner = _runner(_session("grid2x2", "actuated", "heavy", 3))
	var fleet := VehicleFleetView.new()
	var signals := SignalView.new()
	root.add_child(fleet)
	root.add_child(signals)
	fleet.setup(r.sim)
	signals.build(r.city, r.sim)
	r.stepped.connect(fleet.on_step)
	var worst_gap: float = 0.0
	var worst_angle: float = 0.0
	var worst_jump: float = 0.0
	var wrong_lamps: int = 0
	var ambers: int = 0
	var bad_amber: int = 0
	var wrong_brakes: int = 0
	var last: Dictionary = {}
	for i: int in 3000:
		r.step()
		signals.update_signals()
		var shown: Dictionary = signals.shown_states()
		for c: String in shown:
			var green: bool = r.sim.junction_signals[r.city.junction_of[c]].is_green(c)
			if green != (int(shown[c]) == SignalView.State.GO):
				wrong_lamps += 1
			if int(shown[c]) == SignalView.State.CLEARING:
				ambers += 1
				bad_amber += int(green)
		if i < 600:
			continue
		for a: float in [0.5, 1.0]:
			fleet.draw(a, 0.05)
			for v: SimVehicle in r.sim.vehicles:
				var at: Vector3 = fleet.transform_of(v.id).origin
				if last.has(v.id):
					worst_jump = maxf(worst_jump, at.distance_to(last[v.id]) - v.v * 0.05)
				last[v.id] = at
		for v: SimVehicle in r.sim.vehicles:
			var pose: Dictionary = r.sim.vehicle_pose(v)
			var t: Transform3D = fleet.transform_of(v.id)
			worst_gap = maxf(worst_gap, Vector2(t.origin.x, t.origin.z).distance_to(pose["position"]))
			var facing := Vector2(-t.basis.z.x, -t.basis.z.z)
			worst_angle = maxf(worst_angle, absf(facing.angle_to(pose["heading"])))
			var bits: int = VehicleFleetView.lamp_bits(v, true)
			if v.a < -0.7 and bits & 1 == 0:
				wrong_brakes += 1
	_check(worst_gap < 0.9, "drawn vehicles are where the engine has them (worst %.2f m)" % worst_gap)
	_check(worst_angle < 0.45, "drawn heading follows the path (worst %.2f rad)" % worst_angle)
	_check(worst_jump < 0.45, "motion between frames is continuous (worst jump %.2f m)" % worst_jump)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(-85, 5, -85)
	camera.make_current()
	fleet.draw(1.0, 0.1)
	var drawn: Vector2i = fleet.drawn_counts()
	_check(drawn.x > 0 and drawn.y > 0 and drawn.x + drawn.y == r.sim.vehicles.size(), "every vehicle is drawn once, near or far model: %s" % drawn)
	camera.free()
	var scenery := CityScenery.new()
	root.add_child(scenery)
	scenery.build(r.city, r.sim.config.vehicle_types)
	var on_road: int = 0
	var people: int = 0
	for mi: Node in scenery.find_children("People_*_near", "MultiMeshInstance3D", true, false):
		var box: AABB = (mi as MultiMeshInstance3D).custom_aabb.grow(-1.5)
		people += (mi as MultiMeshInstance3D).multimesh.instance_count
		for at: Vector3 in [box.position, box.end]:
			for j: CityNetwork.Junction in r.city.junctions:
				if absf(at.x - j.position.x) < 7.0 or absf(at.z - j.position.y) < 7.0:
					on_road += 1
	_check(people > 100 and on_road == 0, "%d people walk on the pavements, none on a road" % people)
	scenery.free()
	_check(wrong_lamps == 0, "signal heads show the engine's state at every step")
	_check(ambers > 0 and bad_amber == 0, "amber appears only while the movement has no green")
	_check(wrong_brakes == 0, "brake lights follow the engine's deceleration")
	_check(r.sim.collisions == 0, "no collisions in 300 s of heavy traffic")
	for type: String in r.sim.config.vehicle_types:
		var kind: Dictionary = r.sim.config.vehicle_types[type]
		var size: Vector3 = VehicleMeshes.build(type, kind["length_m"], kind["width_m"]).get_aabb().size
		_check(absf(size.z - float(kind["length_m"])) < 0.35, "%s model is as long as the simulated vehicle (%.2f / %.2f m)" % [type, size.z, kind["length_m"]])
	fleet.free()
	signals.free()


func _test_camera() -> void:
	var session := CitySession.new()
	root.add_child(session)
	session.start(_session("grid2x2", "actuated", "medium", 2), _app.camera)
	session.set_process(false)
	for i: int in 900:
		session.runner.step()
	session.fleet.draw(1.0, 0.1)
	var cam: CityCamera = session.camera
	for mode: int in [CityCamera.Mode.INTERSECTION, CityCamera.Mode.STREET, CityCamera.Mode.TOP, CityCamera.Mode.OVERVIEW]:
		session.choose_view(mode)
		for i: int in 80:
			cam.move(Vector3.ZERO, false, 0.016)
		_check(cam.global_transform.is_equal_approx(cam.preset_transform(mode, 0)), "preset %s reached" % CityCamera.TITLES[mode])
	cam.next_junction()
	_check(cam.junction == 1 and cam.mode == CityCamera.Mode.INTERSECTION, "next junction")
	session.choose_view(CityCamera.Mode.FREE)
	var start: Vector3 = cam.position
	for i: int in 30:
		cam.move(Vector3.UP, false, 0.016)
	var slow: float = cam.position.y - start.y
	start = cam.position
	for i: int in 30:
		cam.move(Vector3.UP, true, 0.016)
	_check(slow > 1.0 and cam.position.y - start.y > slow * 1.5, "E climbs, Shift is faster")
	for i: int in 4000:
		cam.move(Vector3(1, -1, 0), true, 0.05)
	var area: Rect2 = session.runner.city.bounds().grow(221.0)
	_check(cam.position.y >= 1.0 and area.has_point(Vector2(cam.position.x, cam.position.z)), "free camera stays inside its limits: %s" % cam.position)
	var speed: float = cam.fly_speed_mps
	cam.wheel(1)
	_check(cam.fly_speed_mps > speed, "wheel changes the flying speed")
	session.choose_view(CityCamera.Mode.FOLLOW)
	var id: int = cam.followed_id
	_check(id >= 0 and cam.mode == CityCamera.Mode.FOLLOW, "follow picks a vehicle")
	var lowest: float = INF
	for each: SimVehicle in session.runner.sim.vehicles:
		cam.follow(each.id)
		for i: int in 80:
			cam.move(Vector3.ZERO, false, 0.016)
		lowest = minf(lowest, cam.position.y)
	_check(lowest > 4.2, "the follow camera starts above any vehicle queued behind (lowest %.1f m)" % lowest)
	cam.follow(id)
	cam.follow_neighbour(1)
	_check(cam.followed_id != id and session.fleet.has_vehicle(cam.followed_id), "switch to another vehicle")
	id = cam.followed_id
	var furthest: float = 0.0
	for i: int in 4000:
		session.runner.step()
		session.fleet.draw(1.0, 0.1)
		cam.move(Vector3.ZERO, false, 0.1)
		if cam.mode != CityCamera.Mode.FOLLOW:
			break
		if i > 20:
			furthest = maxf(furthest, cam.position.distance_to(session.fleet.transform_of(id).origin))
	_check(furthest > 0.0 and furthest < 25.0, "camera stays with the vehicle (at most %.1f m away)" % furthest)
	_check(cam.mode == CityCamera.Mode.FREE and not session.fleet.has_vehicle(id), "returns to free flight when the vehicle leaves the city")
	var v: SimVehicle = session.runner.sim.vehicles[0]
	var centre: Vector3 = session.fleet.transform_of(v.id).origin + Vector3(0, 0.8, 0)
	_check(session.fleet.pick(centre + Vector3(0, 30, 0), Vector3.DOWN) == v.id, "a click ray selects the vehicle under it")
	session.free()


func _test_shell() -> void:
	_check(str(ProjectSettings.get_setting("application/run/main_scene")) == "res://scenes/app/app.tscn", "the application starts with the startup screen")
	var app: MetropoApp = (load("res://scenes/app/app.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await process_frame
	_check(app.screen != null and app.screen.start_enabled(), "startup screen with a valid default")
	app.screen.choose("network", "single")
	app.screen.choose("controller", "mappo")
	_check(not app.screen.start_enabled() and app.screen.message() != "", "an impossible choice disables Start and says why")
	app.start_session()
	_check(app.running == null and app.screen != null, "an impossible session does not start")
	app.screen.choose("network", "corridor3")
	app.screen.choose("controller", "fixed_time")
	app.screen.choose("density", "heavy")
	_check(app.screen.start_enabled(), "Start is available again")
	app.start_session()
	await process_frame
	var s: CitySession = app.running
	_check(s != null and s.runner.city.id == "corridor3" and s.runner.controller_kind == "fixed_time" and is_equal_approx(s.runner.sim.demand_scale, 1.6), "the session runs what was chosen")
	for i: int in 30:
		await process_frame
	s.hud.refresh(s.runner, s.camera)
	_check(s.hud.value("vehicles") == str(s.runner.sim.vehicles.size()) and s.hud.value("clock").begins_with("0:00"), "HUD shows the runner's numbers")
	var focusable: Array[Node] = s.hud.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c.get_window() == root and c.focus_mode != Control.FOCUS_NONE)   # an open drop-down list is its own window
	_check(focusable.is_empty(), "HUD controls never take the keyboard %s" % [focusable])
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_K
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	await process_frame
	_check(s.runner.paused, "K pauses")
	for keys: Array in [[KEY_SPACE, Vector3.UP, "Space flies up"], [KEY_CTRL, Vector3.DOWN, "Ctrl flies down"]]:
		var key := InputEventKey.new()
		key.keycode = keys[0]
		key.physical_keycode = keys[0]
		key.pressed = true
		Input.parse_input_event(key)
		Input.flush_buffered_events()
		_check(CityCamera.pressed_direction() == keys[1] and s.runner.paused, "%s and does not touch the pause" % keys[2])
		_check(CityCamera.pressed_fast() == (keys[0] == KEY_CTRL), "%s at %s speed" % [keys[2], "fast" if keys[0] == KEY_CTRL else "normal"])
		key = key.duplicate()
		key.pressed = false
		Input.parse_input_event(key)
		Input.flush_buffered_events()
	var map: NetworkMap = s.hud.find_children("*", "NetworkMap", true, false)[0]
	s.camera.show_preset(CityCamera.Mode.INTERSECTION, true)
	s.hud.update(s.runner, s.camera, 0.0)
	var i0: Vector2 = map.viewer_mark()
	s.camera.next_junction()
	s.camera.show_preset(CityCamera.Mode.INTERSECTION, true)
	s.hud.update(s.runner, s.camera, 0.0)
	_check(map.viewer_mark().x > i0.x + 10.0 and absf(map.viewer_mark().y - i0.y) < 1.0, "the map mark moves with the camera (east = right)")
	app.show_start_screen()
	await process_frame
	_check(app.running == null and app.screen != null and app.session.network_id == "corridor3", "Menu returns to the startup screen and keeps the choices")
	app.free()


## Every choice the startup screen offers must either run with moving traffic and without a
## collision, or be refused with an explanation. (Trained agents are not in the repository, so
## on a fresh clone the learned controllers are refused.)
func _test_every_launch() -> void:
	var ran: int = 0
	for network: String in CityNetwork.list_ids():
		for controller: String in _app.controllers:
			_launch(_session(network, controller, "medium"))
			ran += 1
	for density: String in _app.density:
		_launch(_session("grid2x2", "actuated", density))
	_check(ran == CityNetwork.list_ids().size() * _app.controllers.size(), "all %d network and controller pairs were tried" % ran)


func _launch(s: SessionConfig) -> void:
	var name: String = "%s / %s / %s" % [s.network_id, s.controller, s.density]
	var problems: Array[String] = s.problems()
	if not problems.is_empty():
		_check(_app.is_learned(s.controller) and problems[0].length() > 40, "%s is refused: %s" % [name, problems[0].get_slice("\n", 0)])
		return
	var r := CityRunner.new()
	var errors: Array[String] = r.setup(s)
	if not errors.is_empty():
		_check(false, "%s starts %s" % [name, errors])
		return
	for i: int in 1200:
		r.step()
	_check(r.sim.spawned > 5 and r.sim.mean_speed_mps() >= 0.0 and r.sim.collisions == 0 \
			and (r.sim.exited > 0 or s.controller == "manual" or s.density == "light"),
			"%s runs 120 s: %d entered, %d left, 0 collisions" % [name, r.sim.spawned, r.sim.exited])
