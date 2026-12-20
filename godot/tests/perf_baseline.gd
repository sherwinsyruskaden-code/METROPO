extends SceneTree
## Graphical baseline: renders the real main scene (needs a window and a GPU),
## saves one screenshot per camera viewpoint and measures frame statistics.
## Run: godot --path godot --script res://tests/perf_baseline.gd -- --out=<dir> [--novsync]
## Not a pass/fail test: it records numbers. Anything it cannot measure is reported as "unavailable".

const WARMUP_FRAMES: int = 90
const SAMPLE_FRAMES: int = 400

var _out_dir: String = ""
var _results: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var vsync_on: bool = not args.has("--novsync")
	for a: String in args:
		if a.begins_with("--out="):
			_out_dir = a.trim_prefix("--out=")
	if _out_dir == "":
		_out_dir = ProjectSettings.globalize_path("user://")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_on else DisplayServer.VSYNC_DISABLED)

	var main: Node = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	var rig := main.get_node("CameraRig") as CameraRig
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)

	_results["godot_version"] = Engine.get_version_info()["string"]
	_results["rendering_method"] = RenderingServer.get_current_rendering_method()
	_results["adapter"] = RenderingServer.get_video_adapter_name()
	_results["adapter_vendor"] = RenderingServer.get_video_adapter_vendor()
	_results["window_size"] = "%dx%d" % [root.size.x, root.size.y]
	_results["vsync"] = "on" if vsync_on else "off"
	_results["msaa_3d"] = int(root.msaa_3d)
	_results["node_count"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_results["views"] = {}

	for i: int in rig.viewpoints.size():
		rig.go_to(i, true)
		await _measure_view(rig.viewpoints[i].display_name)

	_results["working_set_mb"] = _working_set_mb()
	_results["static_mem_mb"] = snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1)
	_results["video_mem_mb"] = snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1)
	var f := FileAccess.open(_out_dir.path_join("perf_vsync_%s.json" % _results["vsync"]), FileAccess.WRITE)
	f.store_string(JSON.stringify(_results, "  "))
	f.close()
	print(JSON.stringify(_results, "  "))
	quit(0)


func _measure_view(view_name: String) -> void:
	for n: int in WARMUP_FRAMES:
		await process_frame
	root.get_texture().get_image().save_png(_out_dir.path_join(view_name.to_lower().replace(" ", "_") + ".png"))
	var frame_ms: PackedFloat64Array = PackedFloat64Array()
	var gpu_ms: PackedFloat64Array = PackedFloat64Array()
	var cpu_ms: PackedFloat64Array = PackedFloat64Array()
	var smi_file: String = _out_dir.path_join("smi_tmp.txt")
	var last: int = Time.get_ticks_usec()
	for n: int in SAMPLE_FRAMES:
		await process_frame
		var now: int = Time.get_ticks_usec()
		frame_ms.append((now - last) / 1000.0)
		last = now
		gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		if n == SAMPLE_FRAMES / 2:
			# Non-blocking so the render loop is not stalled while the GPU is sampled.
			OS.create_process("cmd.exe", ["/c", "nvidia-smi --query-gpu=utilization.gpu,memory.used --format=csv,noheader > \"%s\"" % smi_file])
	var sorted: PackedFloat64Array = frame_ms.duplicate()
	sorted.sort()
	var smi: String = "unavailable"
	if FileAccess.file_exists(smi_file):
		smi = FileAccess.get_file_as_string(smi_file).strip_edges()
		DirAccess.remove_absolute(smi_file)
	_results["views"][view_name] = {
		"frames": SAMPLE_FRAMES,
		"viewport_size": "%dx%d" % [root.size.x, root.size.y],
		"avg_frame_ms": snappedf(_mean(frame_ms), 0.01),
		"avg_fps": snappedf(1000.0 / _mean(frame_ms), 0.1),
		"p95_frame_ms": snappedf(sorted[int(SAMPLE_FRAMES * 0.95)], 0.01),
		"max_frame_ms": snappedf(sorted[SAMPLE_FRAMES - 1], 0.01),
		"avg_gpu_render_ms": snappedf(_mean(gpu_ms), 0.01),
		"avg_cpu_render_ms": snappedf(_mean(cpu_ms), 0.01),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects_in_frame": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"primitives_in_frame": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"nvidia_smi_util_pct_mem_mib": smi,
	}


func _mean(a: PackedFloat64Array) -> float:
	var s: float = 0.0
	for v: float in a:
		s += v
	return s / maxf(1.0, float(a.size()))


func _working_set_mb() -> Variant:
	var out: Array = []
	var code: int = OS.execute("powershell", ["-NoProfile", "-Command",
			"[math]::Round((Get-Process -Id %d).WorkingSet64 / 1MB, 1)" % OS.get_process_id()], out)
	if code != 0 or out.is_empty():
		return "unavailable"
	return str(out[0]).strip_edges()
