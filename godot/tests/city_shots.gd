extends SceneTree
## Renders the city view from fixed cameras to PNG files (needs a window):
## godot --path godot --script res://tests/city_shots.gd -- --out=<dir> [--net=grid2x2]
## [--only=a,b] [--time=0|1|2] [--warm=120]

func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _run() -> void:
	var city: CityNetwork = CityNetwork.load_id(_arg("net", "grid2x2"))
	var cfg: SimConfig = SimConfig.load_file("res://../configs/simulation/city.json")
	cfg.demand = city.expand_demand(cfg.demand)
	cfg.profile = [Vector2(0.0, 1.6)] as Array[Vector2]
	var sim: TrafficSim = TrafficSim.for_city(city, cfg)
	var errors: Array[String] = []
	var controllers: Array[SignalController] = CityControllers.baseline("actuated", city, errors)
	sim.reset(1)
	var t0: int = Time.get_ticks_msec()
	var roads := RoadView.new()
	root.add_child(roads)
	roads.build(city, cfg.stop_line_offset_m)
	var t1: int = Time.get_ticks_msec()
	var scenery := CityScenery.new()
	root.add_child(scenery)
	scenery.build(city, cfg.vehicle_types)
	var t2: int = Time.get_ticks_msec()
	var signals := SignalView.new()
	root.add_child(signals)
	signals.build(city, sim)
	var fleet := VehicleFleetView.new()
	root.add_child(fleet)
	fleet.setup(sim)
	var sky := SkyView.new()
	root.add_child(sky)
	sky.build(330.0)
	sky.set_quality(_arg("quality", "1") == "1")
	var night: float = sky.set_time(int(_arg("time", "0")))
	scenery.set_night(night)
	fleet.night = night > 0.0
	print("build ms: roads %d, scenery %d, rest %d" % [t1 - t0, t2 - t1, Time.get_ticks_msec() - t2])
	for i: int in int(_arg("warm", "120")) * 10:
		for c: SignalController in controllers:
			c.update(sim)
		sim.step()
		fleet.on_step()
	signals.update_signals()
	for i: int in 40:
		fleet.draw(1.0, 0.05)
	print("vehicles %d" % sim.vehicles.size())
	var cam := Camera3D.new()
	cam.fov = 50
	cam.far = 1500
	root.add_child(cam)
	var c0: Vector2 = city.junctions[0].position
	var mid: Vector2 = city.bounds().get_center()
	var j := Vector3(c0.x, 0, c0.y)
	var m := Vector3(mid.x, 0, mid.y)
	var shots: Dictionary = {
		"overview": [m + Vector3(-150, 120, 190), m],
		"junction": [j + Vector3(12, 11, 34), j + Vector3(-2, 1, -2)],
		"street": [j + Vector3(-4.5, 1.8, 42), j + Vector3(-2, 3.0, 0)],
		"kerb": [j + Vector3(9.5, 1.9, 30), j + Vector3(0, 1.6, 4)],
		"park": [m + Vector3(38, 22, 44), m],
		"shops": [j + Vector3(-4.0, 1.7, 34), j + Vector3(-17, 3.2, 21)],
		"people": [j + Vector3(8.6, 1.7, 26), j + Vector3(9.0, 1.4, 40)],
		"top": [j + Vector3(0, 55, 0.1), j],
	}
	var only: PackedStringArray = _arg("only", "").split(",", false)
	for s: String in shots:
		if not only.is_empty() and not s in only:
			continue
		cam.position = shots[s][0]
		cam.look_at(shots[s][1])
		for n: int in 24:
			await process_frame
		root.get_texture().get_image().save_png(_arg("out", "user://").path_join("city_%s_%s.png" % [s, _arg("time", "0")]))
	quit(0)
