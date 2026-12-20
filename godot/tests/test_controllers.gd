extends SceneTree
## Phase 4 tests: signal controllers, scenarios, metrics, reproducibility (headless). Run:
##   godot --headless --path godot --script res://tests/test_controllers.gd

const NETWORK_PATH: String = "res://../configs/networks/four_way_intersection.json"
const SIM_PATH: String = "res://../configs/simulation/default.json"
const CTRL_PATH: String = "res://../configs/controllers/default.json"
const SCENARIOS: Array[String] = ["light_balanced", "medium_balanced", "heavy_balanced", "ns_dominant", "rush_profile"]

var _failures: int = 0
var _checks: int = 0
var _net: RoadNetwork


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
	print("== METROPO test_controllers ==")
	_net = NetworkLoader.load_file(NETWORK_PATH)
	_test_architecture()
	_test_loader()
	_test_scenarios()
	_test_fixed_time()
	_test_actuated_detection()
	_test_actuated_logic()
	_test_episodes()
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _empty_sim() -> TrafficSim:
	var json := JSON.new()
	json.parse(FileAccess.get_file_as_string(NetworkLoader.resolve_path(SIM_PATH)))
	var d: Dictionary = json.data as Dictionary
	d["demand"] = {"approaches": {}, "profile": [[0, 1.0]]}
	var sim := TrafficSim.new(_net, SimConfig.from_dict(d))
	sim.reset(1)
	return sim


## Run `seconds` of simulation under `ctrl`; returns [[phase, steps], ...] run-length encoded.
func _trace(sim: TrafficSim, ctrl: SignalController, seconds: float) -> Array:
	var runs: Array = []
	for i: int in int(seconds / sim.config.time_step_s):
		ctrl.update(sim)
		var p: String = sim.signals.current_phase_id
		if runs.is_empty() or (runs.back() as Array)[0] != p:
			runs.append([p, 1])
		else:
			(runs.back() as Array)[1] += 1
		sim.step()
	return runs


func _test_architecture() -> void:
	var offenders: Array[String] = []
	var forbidden: Array[String] = ["Node3D", "MeshInstance3D", "Camera3D", "get_node(", "extends Node", "MultiMesh", "@onready"]
	for f: String in DirAccess.get_files_at("res://scripts/control"):
		if f.get_extension() != "gd":
			continue
		var text: String = FileAccess.get_file_as_string("res://scripts/control".path_join(f))
		for token: String in forbidden:
			if text.contains(token):
				offenders.append("%s uses %s" % [f, token])
	_check(offenders.is_empty(), "controller scripts use no node/rendering types %s" % [offenders])


func _test_loader() -> void:
	var errors: Array[String] = []
	var fixed: SignalController = ControllerLoader.create("fixed_time", _net, CTRL_PATH, errors)
	_check(fixed != null and errors.is_empty(), "default fixed_time config loads")
	_check(fixed is FixedTimeController and (fixed as FixedTimeController).cycle_length_s() == 108.0, "fixed-time cycle is 6 greens + 6 intergreens = 108 s")
	var act: SignalController = ControllerLoader.create("actuated", _net, CTRL_PATH, errors)
	_check(act != null and errors.is_empty(), "default actuated config loads")
	var e1: Array[String] = []
	_check(ControllerLoader.create("pid", _net, CTRL_PATH, e1) == null and not e1.is_empty(), "unknown controller kind is rejected")
	var e2: Array[String] = []
	_check(ControllerLoader.create("fixed_time", _net, "res://../configs/controllers/missing.json", e2) == null and not e2.is_empty(), "missing controller file is rejected")
	var e3: Array[String] = []
	var bad: FixedTimeController = FixedTimeController.from_dict(_net, {"plan": [{"phase": "PH_NOPE", "green_s": 5}]}, 3.0)
	e3.append_array(bad.errors)
	_check(not e3.is_empty(), "plan with an unknown phase is rejected")
	var bad2: ActuatedController = ActuatedController.from_dict(_net, {"order": ["PH_NS_THROUGH"], "min_green_s": 10, "max_green_s": 5}, 3.0)
	_check(not bad2.errors.is_empty(), "actuated max_green below min_green is rejected")
	var bad3: FixedTimeController = FixedTimeController.from_dict(_net, {"plan": [{"phase": "PH_NS_THROUGH", "green_s": 0}]}, 3.0)
	_check(not bad3.errors.is_empty(), "non-positive green time is rejected")


func _test_scenarios() -> void:
	var all_ok: bool = true
	for n: String in SCENARIOS:
		var s: Scenario = Scenario.load_file("res://../configs/scenarios/%s.json" % n)
		var cfg: SimConfig = s.make_config(SIM_PATH)
		if not s.errors.is_empty() or not cfg.errors.is_empty() or s.name != n:
			all_ok = false
	_check(all_ok, "all 5 scenario files load and produce valid simulation configs")
	var bad: Scenario = Scenario.load_file("res://../configs/scenarios/nope.json")
	_check(not bad.errors.is_empty(), "missing scenario file reports an error")
	var rush: SimConfig = Scenario.load_file("res://../configs/scenarios/rush_profile.json").make_config(SIM_PATH)
	_check(rush.demand_multiplier(0.0) == 0.5 and rush.demand_multiplier(700.0) == 1.5, "rush_profile has a time-varying demand multiplier")


func _test_fixed_time() -> void:
	var ctrl: FixedTimeController = FixedTimeController.from_dict(_net, {"plan": [
			{"phase": "PH_NS_THROUGH", "green_s": 5}, {"phase": "PH_EW_THROUGH", "green_s": 4}]}, 2.0)
	var sim: TrafficSim = _empty_sim()
	var runs: Array = _trace(sim, ctrl, 24.0)
	var phases: Array[String] = []
	for r: Variant in runs:
		phases.append((r as Array)[0])
	_check(phases.slice(0, 5) == ["PH_NS_THROUGH", "", "PH_EW_THROUGH", "", "PH_NS_THROUGH"], "fixed-time sequence is green, all-red, green, all-red, repeat %s" % [phases.slice(0, 5)])
	var steps: Array = []
	for r: Variant in runs.slice(0, 4):
		steps.append((r as Array)[1])
	_check(absi(steps[0] - 50) <= 1 and absi(steps[1] - 20) <= 1 and absi(steps[2] - 40) <= 1 and absi(steps[3] - 20) <= 1,
			"green and all-red durations match the plan (5 s, 2 s, 4 s, 2 s): %s steps" % [steps])
	var sim2: TrafficSim = _empty_sim()
	var ctrl2: FixedTimeController = FixedTimeController.from_dict(_net, {"plan": [
			{"phase": "PH_NS_THROUGH", "green_s": 5}, {"phase": "PH_EW_THROUGH", "green_s": 4}]}, 2.0)
	var runs2: Array = _trace(sim2, ctrl2, 24.0)
	_check(str(runs) == str(runs2), "fixed-time controller is deterministic")
	ctrl.reset()
	var sim3: TrafficSim = _empty_sim()
	_check(str(_trace(sim3, ctrl, 24.0)) == str(runs), "reset() restarts the plan identically")
	var def: SignalController = ControllerLoader.create("fixed_time", _net, CTRL_PATH, [] as Array[String])
	var sim4: TrafficSim = _empty_sim()
	var seen: Dictionary = {}
	for r: Variant in _trace(sim4, def, 120.0):
		seen[(r as Array)[0]] = true
	_check(seen.size() == 7, "default plan visits all 6 phases plus all-red within one cycle")


func _test_actuated_detection() -> void:
	var act: ActuatedController = ActuatedController.from_dict(_net, {"order": ["PH_NS_THROUGH", "PH_EW_THROUGH", "PH_N_PROTECTED"], "detector_range_m": 35}, 3.0)
	var sim: TrafficSim = _empty_sim()
	var lane_len: float = sim.lane_segment("LN_E_in1").length_m
	_check(act.demand_count(sim, "PH_EW_THROUGH") == 0, "no vehicles, no demand")
	sim.spawn_vehicle("CN_E_in1_straight", lane_len - 10.0, 0.0)
	_check(act.demand_count(sim, "PH_EW_THROUGH") == 1 and act.demand_count(sim, "PH_NS_THROUGH") == 0, "vehicle near the stop line counts for its own phase only")
	var sim2: TrafficSim = _empty_sim()
	sim2.spawn_vehicle("CN_E_in1_straight", 20.0, 0.0)
	_check(act.demand_count(sim2, "PH_EW_THROUGH") == 0, "vehicle outside the detector range is not counted")
	var sim3: TrafficSim = _empty_sim()
	sim3.spawn_vehicle("CN_N_in0_left", lane_len - 10.0, 0.0)
	_check(act.demand_count(sim3, "PH_N_PROTECTED") == 1 and act.demand_count(sim3, "PH_NS_THROUGH") == 0, "a left-turner is demand for the protected phase, not the through phase")


func _test_actuated_logic() -> void:
	var params: Dictionary = {"order": ["PH_NS_THROUGH", "PH_EW_THROUGH"], "min_green_s": 6, "max_green_s": 35, "gap_s": 3, "detector_range_m": 35}
	# 1. Rest in green when nobody is waiting anywhere.
	var sim: TrafficSim = _empty_sim()
	var act := ActuatedController.from_dict(_net, params, 3.0)
	var runs: Array = _trace(sim, act, 60.0)
	_check(runs.size() == 1 and (runs[0] as Array)[0] == "PH_NS_THROUGH", "with no demand anywhere the first green rests")
	# 2. Waiting vehicle on the other phase: switch after min green (gap already exceeded), via all-red.
	var sim2: TrafficSim = _empty_sim()
	var lane_len: float = sim2.lane_segment("LN_E_in1").length_m
	sim2.spawn_vehicle("CN_E_in1_straight", lane_len - 8.0, 0.0)
	var act2 := ActuatedController.from_dict(_net, params, 3.0)
	var runs2: Array = _trace(sim2, act2, 14.0)
	var first_len_s: float = float((runs2[0] as Array)[1]) * 0.1
	_check(runs2.size() >= 3 and (runs2[1] as Array)[0] == "" and (runs2[2] as Array)[0] == "PH_EW_THROUGH", "waiting vehicle triggers NS -> all-red -> EW")
	_check(first_len_s >= 5.9 and first_len_s <= 6.3, "first green lasts the minimum green (%.1f s)" % first_len_s)
	_check(absi(int((runs2[1] as Array)[1]) - 30) <= 1, "all-red clearance lasts the intergreen (3 s)")
	# 3. Max-out: gap never expires, green must end at max_green.
	var sim3: TrafficSim = _empty_sim()
	sim3.spawn_vehicle("CN_E_in1_straight", lane_len - 8.0, 0.0)
	var p3: Dictionary = params.duplicate()
	p3["gap_s"] = 1000
	p3["max_green_s"] = 12
	var act3 := ActuatedController.from_dict(_net, p3, 3.0)
	var runs3: Array = _trace(sim3, act3, 20.0)
	var max_s: float = float((runs3[0] as Array)[1]) * 0.1
	_check(runs3.size() >= 2 and max_s >= 11.9 and max_s <= 12.3, "green ends at max_green when the gap never expires (%.1f s)" % max_s)
	# 4. Gap-out must wait for min green even if the first phase has no demand.
	_check(first_len_s >= params["min_green_s"] - 0.15, "no early termination below min green")


func _test_episodes() -> void:
	var heavy: Scenario = Scenario.load_file("res://../configs/scenarios/heavy_balanced.json")
	for kind: String in ["fixed_time", "actuated"]:
		var r: Dictionary = Evaluation.run_episode(kind, heavy, 1, 600.0, _net)
		var m: Dictionary = r["metrics"] as Dictionary
		_check(bool(r["ok"]) and int(m["collisions"]) == 0 and int(m["stop_line_overruns"]) == 0,
				"%s on heavy demand, 600 s: 0 collisions, 0 stop-line overruns" % kind)
		_check(int(m["vehicles_exited"]) > 100 and int(r["switches"]) > 5, "%s serves traffic and changes phases (%d exited, %d switches)" % [kind, int(m["vehicles_exited"]), int(r["switches"])])
	var a: Dictionary = Evaluation.run_episode("actuated", heavy, 3, 300.0, _net)
	var b: Dictionary = Evaluation.run_episode("actuated", heavy, 3, 300.0, _net)
	_check(int(a["state_hash"]) == int(b["state_hash"]) and str(a["metrics"]) == str(b["metrics"]), "same controller, scenario and seed reproduce identical results")
	var c: Dictionary = Evaluation.run_episode("actuated", heavy, 4, 300.0, _net)
	_check(int(a["state_hash"]) != int(c["state_hash"]), "a different seed gives a different run")
	var light: Scenario = Scenario.load_file("res://../configs/scenarios/light_balanced.json")
	var f_res: Dictionary = Evaluation.run_episode("fixed_time", light, 1, 900.0, _net)
	var a_res: Dictionary = Evaluation.run_episode("actuated", light, 1, 900.0, _net)
	_check(float((a_res["metrics"] as Dictionary)["mean_travel_time_s"]) < float((f_res["metrics"] as Dictionary)["mean_travel_time_s"]),
			"actuated beats fixed-time on mean travel time under light demand (seed 1, 900 s)")
	var bad: Dictionary = Evaluation.run_episode("nope", light, 1, 10.0, _net)
	_check(not bool(bad["ok"]), "unknown controller makes run_episode fail cleanly")
