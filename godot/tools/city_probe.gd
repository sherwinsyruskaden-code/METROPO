extends SceneTree
## Runs one baseline on one city scenario, headless, and prints the network metrics as JSON:
##   godot --headless --path godot --script res://tools/city_probe.gd -- --scenario=heavy_balanced
## Options: --config=grid2x2 (configs/rl/) --controller=actuated --seed=1

func _initialize() -> void:
	var o: Dictionary = {"config": "grid2x2", "controller": "actuated", "scenario": "medium_balanced", "seed": "1"}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var kv: PackedStringArray = arg.substr(2).split("=", true, 1)
			o[kv[0]] = kv[1]
	var env: CityEnvironment = CityEnvironment.create("res://../configs/rl/%s.json" % o["config"])
	if not env.errors.is_empty() or not env.reset(int(o["seed"]), o["scenario"], o["controller"]):
		push_error("city_probe: %s" % [env.errors])
		quit(2)
		return
	var actions: Dictionary = {}
	for id: String in env.ids:
		actions[id] = 0
	var t0: int = Time.get_ticks_msec()
	var total: float = 0.0
	while true:
		var r: Dictionary = env.step(actions)
		for id: String in env.ids:
			total += r["reward"][id]
		if r["truncated"]:
			var m: Dictionary = r["info"]["network"]["episode_metrics"]
			m.merge({"scenario": o["scenario"], "controller": o["controller"], "seed": int(o["seed"]),
					"return": snappedf(total, 0.1), "wall_s": (Time.get_ticks_msec() - t0) / 1000.0})
			print(JSON.stringify(m))
			break
	quit(0)
