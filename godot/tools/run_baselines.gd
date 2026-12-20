extends SceneTree
## Runs the baseline controllers on the evaluation scenarios (headless). Run:
##   godot --headless --path godot --script res://tools/run_baselines.gd -- [options]
## Options: --controllers=fixed_time,actuated  --scenarios=all|name,name  --seeds=1,2,3
##          --duration=<s, default per scenario>  --out=<dir for results.json + results.csv>
## Every (scenario, controller, seed) triple is an independent episode with the same
## seed for all controllers, so controllers face identical random demand.

const SCENARIO_DIR: String = "res://../configs/scenarios/"
const METRIC_KEYS: Array[String] = [
	"throughput_vph", "mean_travel_time_s", "mean_stopped_time_per_exited_s", "stops_per_exited",
	"mean_total_queue", "max_total_queue", "vehicles_unserved", "mean_speed_mps",
	"collisions", "stop_line_overruns"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var opts: Dictionary = {"controllers": "fixed_time,actuated", "scenarios": "all", "seeds": "1,2,3", "duration": "-1", "out": ""}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var kv: PackedStringArray = arg.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var scenario_names: PackedStringArray = _scenario_names(str(opts["scenarios"]))
	var controllers: PackedStringArray = str(opts["controllers"]).split(",", false)
	var seeds: PackedStringArray = str(opts["seeds"]).split(",", false)
	var duration: float = float(opts["duration"])
	var net: RoadNetwork = NetworkLoader.load_file(Evaluation.NETWORK)
	var problems: Array[String] = NetworkValidator.validate(net)
	if not problems.is_empty():
		push_error("invalid network: %s" % [problems])
		quit(2)
		return

	var rows: Array[Dictionary] = []
	var failed: bool = false
	for sname: String in scenario_names:
		var scenario: Scenario = Scenario.load_file(SCENARIO_DIR + sname + ".json")
		if not scenario.errors.is_empty():
			push_error("scenario %s: %s" % [sname, scenario.errors])
			failed = true
			continue
		for kind: String in controllers:
			for seed_text: String in seeds:
				var r: Dictionary = Evaluation.run_episode(kind, scenario, int(seed_text), duration, net)
				if not bool(r["ok"]):
					push_error("%s/%s: %s" % [sname, kind, r["errors"]])
					failed = true
					continue
				var row: Dictionary = {"scenario": sname, "controller": kind, "seed": int(seed_text),
						"state_hash": r["state_hash"], "phase_switches": r["switches"], "wall_s": snappedf(float(r["wall_s"]), 0.01)}
				row.merge(r["metrics"] as Dictionary)
				rows.append(row)
	_print_summary(rows)
	if str(opts["out"]) != "":
		var dir: String = str(opts["out"])
		DirAccess.make_dir_recursive_absolute(dir)
		_write(dir.path_join("results.json"), JSON.stringify({"episodes": rows, "means": _means(rows)}, "  "))
		_write(dir.path_join("results.csv"), _csv(rows))
	quit(1 if failed else 0)


func _scenario_names(spec: String) -> PackedStringArray:
	if spec != "all":
		return spec.split(",", false)
	var names := PackedStringArray()
	var dir := DirAccess.open(NetworkLoader.resolve_path(SCENARIO_DIR))
	if dir != null:
		for f: String in dir.get_files():
			if f.ends_with(".json"):
				names.append(f.trim_suffix(".json"))
	names.sort()
	return names


## Mean of every metric over seeds, per (scenario, controller).
func _means(rows: Array[Dictionary]) -> Array[Dictionary]:
	var groups: Dictionary = {}
	for r: Dictionary in rows:
		var key: String = "%s|%s" % [r["scenario"], r["controller"]]
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(r)
	var out: Array[Dictionary] = []
	for key: String in groups:
		var g: Array = groups[key]
		var m: Dictionary = {"scenario": (g[0] as Dictionary)["scenario"], "controller": (g[0] as Dictionary)["controller"], "episodes": g.size()}
		for k: String in METRIC_KEYS:
			var total: float = 0.0
			for r: Variant in g:
				total += float((r as Dictionary)[k])
			m[k] = snappedf(total / float(g.size()), 0.01)
		out.append(m)
	return out


func _print_summary(rows: Array[Dictionary]) -> void:
	print("%-18s %-11s %8s %8s %8s %7s %7s %9s %5s" % ["scenario", "controller", "thru_vph", "travel_s", "stopped_s", "q_mean", "q_max", "unserved", "coll"])
	for m: Dictionary in _means(rows):
		print("%-18s %-11s %8.1f %8.1f %8.1f %7.1f %7.1f %9.1f %5.1f" % [m["scenario"], m["controller"], m["throughput_vph"],
				m["mean_travel_time_s"], m["mean_stopped_time_per_exited_s"], m["mean_total_queue"], m["max_total_queue"],
				m["vehicles_unserved"], m["collisions"]])


func _csv(rows: Array[Dictionary]) -> String:
	if rows.is_empty():
		return ""
	var keys: Array = rows[0].keys()
	var lines: PackedStringArray = [",".join(PackedStringArray(keys))]
	for r: Dictionary in rows:
		var cells := PackedStringArray()
		for k: Variant in keys:
			cells.append(str(r[k]))
		lines.append(",".join(cells))
	return "\n".join(lines) + "\n"


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
