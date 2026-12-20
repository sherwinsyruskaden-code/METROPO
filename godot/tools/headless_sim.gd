extends SceneTree
## Headless traffic simulation (no window, no rendering). Run:
##   godot --headless --path godot --script res://tools/headless_sim.gd -- [options]
## Options: --seconds=600  --seed=1  --phase-seconds=30  --demand-scale=1.0  --out=<file.json>
## With no controller yet (Phase 4), phases are simply cycled every --phase-seconds
## (0 = hold the first phase). Prints a JSON report: simulation metrics plus wall-clock
## cost. Speed-up = simulated seconds per wall-clock second.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts: Dictionary = {"seconds": "600", "seed": "1", "phase-seconds": "30", "demand-scale": "1.0", "out": ""}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var kv: PackedStringArray = arg.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var net: RoadNetwork = NetworkLoader.load_file("res://../configs/networks/four_way_intersection.json")
	var cfg: SimConfig = SimConfig.load_file("res://../configs/simulation/default.json")
	var problems: Array[String] = NetworkValidator.validate(net)
	problems.append_array(cfg.errors)
	if not problems.is_empty():
		push_error("invalid inputs: %s" % [problems])
		quit(2)
		return
	var scale: float = float(opts["demand-scale"])
	for ap: String in cfg.demand:
		cfg.demand[ap]["rate_vph"] = float(cfg.demand[ap]["rate_vph"]) * scale
	var sim := TrafficSim.new(net, cfg)
	sim.reset(int(opts["seed"]))
	var phases: Array[String] = sim.signals.phase_ids()
	var phase_s: float = float(opts["phase-seconds"])
	var steps: int = int(round(float(opts["seconds"]) / cfg.time_step_s))
	var steps_per_phase: int = int(round(phase_s / cfg.time_step_s)) if phase_s > 0.0 else 0
	var peak: int = 0
	var vehicle_steps: int = 0
	var t0: int = Time.get_ticks_usec()
	sim.set_phase(phases[0])
	for i: int in steps:
		if steps_per_phase > 0 and i % steps_per_phase == 0:
			sim.set_phase(phases[(i / steps_per_phase) % phases.size()])
		sim.step()
		peak = maxi(peak, sim.vehicles.size())
		vehicle_steps += sim.vehicles.size()
	var wall_s: float = float(Time.get_ticks_usec() - t0) / 1e6
	var report: Dictionary = {
		"seconds_simulated": float(opts["seconds"]), "seed": int(opts["seed"]), "demand_scale": scale,
		"phase_seconds": phase_s, "time_step_s": cfg.time_step_s,
		"wall_seconds": snappedf(wall_s, 0.001),
		"speedup_vs_realtime": snappedf(float(opts["seconds"]) / maxf(wall_s, 1e-9), 0.1),
		"peak_vehicles": peak, "mean_vehicles": snappedf(float(vehicle_steps) / float(steps), 0.1),
		"vehicle_steps_per_second": int(float(vehicle_steps) / maxf(wall_s, 1e-9)),
		"static_memory_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1),
		"state_hash": sim.state_hash(),
		"metrics": sim.metrics(),
	}
	var text: String = JSON.stringify(report, "  ")
	print(text)
	if opts["out"] != "":
		var f := FileAccess.open(str(opts["out"]), FileAccess.WRITE)
		f.store_string(text)
		f.close()
	quit(0)
