extends SceneTree
## Measures the running application at 1920x1080 without VSync (needs a window and a GPU).
## godot --path godot --resolution 1920x1080 --script res://tests/perf_city.gd -- --out=<file.json>
## [--network=grid2x2] [--density=heavy] [--time=0] [--speed=1]. Records numbers, no pass/fail.

const WARM_S: float = 300.0
const FRAMES: int = 300


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = "user://perf_city.json"
	var speed_steps: int = 0
	var high: int = 1
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--quality="):
			high = int(a.substr(10))
		elif a.begins_with("--speed="):
			speed_steps = CityRunner.SPEEDS.find(float(a.substr(8))) - 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var config: SessionConfig = SessionConfig.create(AppConfig.load_file())
	var errors: Array[String] = []
	config.apply_arguments(OS.get_cmdline_user_args(), errors)
	var session := CitySession.new()
	root.add_child(session)
	var t0: int = Time.get_ticks_msec()
	var settings: Dictionary = config.app.camera.duplicate()
	settings["high_quality"] = high
	errors.append_array(session.start(config, settings))
	if not errors.is_empty():
		print(errors)
		quit(1)
		return
	var result: Dictionary = {"load_ms": Time.get_ticks_msec() - t0, "adapter": RenderingServer.get_video_adapter_name(),
			"renderer": RenderingServer.get_current_rendering_method(), "network": config.network_id, "controller": config.controller,
			"density": config.density, "quality": ["balanced", "high"][high], "time_of_day": SkyView.NAMES[session.sky.index], "views": {}}
	t0 = Time.get_ticks_usec()
	for i: int in int(WARM_S / session.runner.dt()):
		session.runner.step()
	result["simulation_step_ms"] = snappedf((Time.get_ticks_usec() - t0) / 1000.0 / (WARM_S / session.runner.dt()), 0.001)
	for i: int in speed_steps:
		session.runner.change_speed(1)
	result["speed"] = session.runner.speed()
	var rid: RID = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for mode: int in [CityCamera.Mode.OVERVIEW, CityCamera.Mode.INTERSECTION, CityCamera.Mode.STREET, CityCamera.Mode.TOP, CityCamera.Mode.FOLLOW]:
		session.choose_view(mode)
		await create_timer(1.3).timeout
		var frame := PackedFloat64Array()
		var gpu: float = 0.0
		var cpu: float = 0.0
		var last: int = Time.get_ticks_usec()
		for i: int in FRAMES:
			await process_frame
			var now: int = Time.get_ticks_usec()
			frame.append((now - last) / 1000.0)
			last = now
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		var total: float = 0.0
		for f: float in frame:
			total += f
		frame.sort()
		result["views"][CityCamera.TITLES[mode]] = {"mean_fps": snappedf(FRAMES * 1000.0 / total, 0.1), "p50_ms": snappedf(frame[FRAMES / 2], 0.01),
				"p99_ms": snappedf(frame[int(FRAMES * 0.99)], 0.01), "gpu_ms": snappedf(gpu / FRAMES, 0.01), "render_cpu_ms": snappedf(cpu / FRAMES, 0.01),
				"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				"triangles": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), "vehicles": session.runner.sim.vehicles.size()}
	result["window"] = "%dx%d" % [root.size.x, root.size.y]
	result["video_memory_mb"] = snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1)
	result["static_memory_mb"] = snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1)
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(result, "  "))
	f.close()
	print(JSON.stringify(result, "  "))
	quit(0)
