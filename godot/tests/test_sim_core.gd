extends SceneTree
## Phase 3 tests for the traffic simulation core (headless, no rendering). Run:
##   godot --headless --path godot --script res://tests/test_sim_core.gd

const NETWORK_PATH: String = "res://../configs/networks/four_way_intersection.json"
const SIM_PATH: String = "res://../configs/simulation/default.json"

var _failures: int = 0
var _checks: int = 0
var _net: RoadNetwork
var _cfg_dict: Dictionary = {}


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
	print("== METROPO test_sim_core ==")
	_net = NetworkLoader.load_file(NETWORK_PATH)
	var json := JSON.new()
	json.parse(FileAccess.get_file_as_string(NetworkLoader.resolve_path(SIM_PATH)))
	_cfg_dict = json.data as Dictionary
	_test_config()
	_test_architecture_separation()
	_test_segment_geometry()
	_test_free_flow()
	_test_stop_at_red_and_queue()
	_test_car_following()
	_test_junction_exclusion()
	_test_demand()
	_test_determinism()
	_test_soak()
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _cfg(overrides: Dictionary = {}) -> SimConfig:
	var d: Dictionary = _cfg_dict.duplicate(true)
	for k: String in overrides:
		d[k] = overrides[k]
	return SimConfig.from_dict(d)


func _no_demand() -> Dictionary:
	return {"approaches": {}, "profile": [[0, 1.0]]}


func _sim(overrides: Dictionary = {}) -> TrafficSim:
	return TrafficSim.new(_net, _cfg(overrides))


func _run_steps(sim: TrafficSim, seconds: float) -> void:
	var n: int = int(round(seconds / sim.config.time_step_s))
	for i: int in n:
		sim.step()


# ------------------------------------------------------------------------ tests

func _test_config() -> void:
	var cfg: SimConfig = SimConfig.load_file(SIM_PATH)
	_check(cfg.errors.is_empty(), "default simulation config loads without errors %s" % [cfg.errors])
	_check(is_equal_approx(cfg.time_step_s, 0.1) and cfg.demand.size() == 4, "config values read (dt 0.1 s, 4 approaches)")
	var bad: Dictionary = _cfg_dict.duplicate(true)
	bad["vehicle"]["max_decel_mps2"] = 1.0
	_check(not SimConfig.from_dict(bad).errors.is_empty(), "rejects max_decel below comfortable decel")
	bad = _cfg_dict.duplicate(true)
	bad["time_step_s"] = 2.0
	_check(not SimConfig.from_dict(bad).errors.is_empty(), "rejects an over-coarse time step")
	bad = _cfg_dict.duplicate(true)
	bad["demand"]["approaches"]["AP_N"]["turn_split"]["left"] = 0.9
	_check(not SimConfig.from_dict(bad).errors.is_empty(), "rejects turn split not summing to 1")
	_check(not SimConfig.load_file("res://tests/fixtures/none.json").errors.is_empty(), "reports a missing config file")


func _test_architecture_separation() -> void:
	var offenders: Array[String] = []
	var forbidden: Array[String] = ["Node3D", "MeshInstance3D", "Camera3D", "get_node(", "extends Node", "MultiMesh", "@onready"]
	for dir_path: String in ["res://scripts/simulation", "res://scripts/network", "res://scripts/control"]:
		for f: String in DirAccess.get_files_at(dir_path):
			if f.get_extension() != "gd":
				continue
			var text: String = FileAccess.get_file_as_string(dir_path.path_join(f))
			for token: String in forbidden:
				if text.contains(token):
					offenders.append("%s uses %s" % [f, token])
	_check(offenders.is_empty(), "simulation and network scripts use no node/rendering types %s" % [offenders])
	var sim: TrafficSim = _sim()
	var as_variant: Variant = sim
	_check(as_variant is RefCounted and not (as_variant is Node), "TrafficSim is a plain RefCounted object")


func _test_segment_geometry() -> void:
	var sim: TrafficSim = _sim()
	var lane: SimSegment = sim.lane_segment("LN_N_in0")
	_check(is_equal_approx(lane.length_m, 60.0), "lane segment length is 60 m")
	_check(lane.position_at(0.0).is_equal_approx(Vector2(-1.75, -67.0)) and lane.position_at(60.0).is_equal_approx(Vector2(-1.75, -7.0)), "lane positions at both ends")
	_check(lane.heading_at(10.0).is_equal_approx(Vector2(0, 1)), "North in-lane heads towards +Z")
	var turn: SimSegment = sim.segment("CN_N_in0_left")
	_check(turn.length_m > 14.0 and turn.speed_limit_mps == 6.0, "left-turn connection is longer than 14 m with the left speed limit")
	_check(turn.position_at(turn.length_m).is_equal_approx(Vector2(7.0, 1.75)), "left-turn ends at East out lane start")


func _test_free_flow() -> void:
	var sim: TrafficSim = _sim({"demand": _no_demand()})
	sim.set_phase("PH_NS_THROUGH")
	var v: SimVehicle = sim.spawn_vehicle("CN_N_in1_straight", 4.5, 0.0)
	_check(v != null, "vehicle spawned")
	var max_a: float = 0.0
	var min_a: float = 0.0
	var max_v: float = 0.0
	var steps: int = 0
	while sim.vehicles.size() > 0 and steps < 3000:
		sim.step()
		steps += 1
		for x: SimVehicle in sim.vehicles:
			max_a = maxf(max_a, x.a)
			min_a = minf(min_a, x.a)
			max_v = maxf(max_v, x.v)
	_check(sim.exited == 1 and sim.vehicles.is_empty(), "single vehicle crosses on green and leaves the network")
	var travel: float = sim.total_travel_time_s
	_check(travel > 134.0 / 13.9 and travel < 40.0, "travel time %.1f s is plausible for ~134 m" % travel)
	_check(max_a <= sim.config.max_accel_mps2 + 1e-6, "acceleration never exceeds the limit (%.2f)" % max_a)
	_check(min_a >= -sim.config.max_decel_mps2 - 1e-6, "deceleration never exceeds the limit (%.2f)" % min_a)
	_check(max_v <= v.desired_speed_mps + 0.05, "speed never exceeds desired speed (%.2f)" % max_v)
	_check(sim.collisions == 0 and sim.stop_line_overruns == 0 and sim.total_stops <= 1, "no collisions, overruns or extra stops")


func _test_stop_at_red_and_queue() -> void:
	var sim: TrafficSim = _sim({"demand": _no_demand()})
	sim.set_phase("PH_EW_THROUGH")   # north is red
	var first: SimVehicle = sim.spawn_vehicle("CN_N_in1_straight", 4.5, 13.0)
	var stop_s: float = 60.0 - sim.config.stop_line_offset_m
	var max_s: float = 0.0
	_run_steps(sim, 12.0)
	for i: int in 3:
		# feed more vehicles behind the first
		sim.spawn_vehicle("CN_N_in1_straight", 4.5, 10.0)
		_run_steps(sim, 4.0)
		max_s = maxf(max_s, first.s)
	_run_steps(sim, 40.0)
	_check(first.v < 0.01 and first.route_index == 0, "first vehicle is standing in front of the red stop line")
	_check(first.s <= stop_s + 0.01 and first.s > stop_s - 2.0, "it stopped just before the line (s=%.2f, line at %.1f)" % [first.s, stop_s])
	_check(sim.queue_length("AP_N") == 4, "a queue of 4 formed on approach N (got %d)" % sim.queue_length("AP_N"))
	var seg: SimSegment = sim.lane_segment("LN_N_in1")
	var min_gap: float = INF
	for i: int in range(1, seg.vehicles.size()):
		min_gap = minf(min_gap, seg.vehicles[i].s - seg.vehicles[i].length_m - seg.vehicles[i - 1].s)
	_check(min_gap > 1.0 and min_gap < 3.5, "standing gap between queued vehicles is %.2f m (min gap 2 m)" % min_gap)
	_check(sim.collisions == 0 and sim.stop_line_overruns == 0, "no collisions or overruns while queuing")
	sim.set_phase("PH_NS_THROUGH")
	_run_steps(sim, 60.0)
	_check(sim.exited == 4 and sim.vehicles.is_empty(), "the whole queue discharges after green (exited %d)" % sim.exited)
	_check(sim.collisions == 0, "no collisions during discharge")


func _test_car_following() -> void:
	var sim: TrafficSim = _sim({"demand": _no_demand()})
	sim.set_phase("PH_NS_THROUGH")
	var leader: SimVehicle = sim.spawn_vehicle("CN_N_in1_straight", 40.0, 0.0)
	leader.desired_speed_mps = 5.0   # slow leader
	var follower: SimVehicle = sim.spawn_vehicle("CN_N_in1_straight", 4.5, 13.9)
	var min_gap: float = INF
	for i: int in 400:
		sim.step()
		if sim.vehicles.has(leader) and follower.segment() == leader.segment():
			min_gap = minf(min_gap, leader.s - leader.length_m - follower.s)
	_check(min_gap > 1.0, "follower closing on a slow leader keeps a positive gap (min %.2f m)" % min_gap)
	_check(sim.collisions == 0, "no collision while following")


func _test_junction_exclusion() -> void:
	# A vehicle committed to crossing on N-S green; phase flips to E-W while it is still
	# approaching. The E-W vehicle must wait for it: no overlap in the junction.
	var sim: TrafficSim = _sim({"demand": _no_demand()})
	sim.set_phase("PH_NS_THROUGH")
	var north: SimVehicle = sim.spawn_vehicle("CN_N_in1_straight", 45.0, 12.0)
	var east: SimVehicle = sim.spawn_vehicle("CN_E_in1_straight", 45.0, 12.0)
	_run_steps(sim, 1.0)
	_check(north.has_claim and not east.has_claim, "N-S vehicle holds a claim, E-W vehicle does not")
	sim.set_phase("PH_EW_THROUGH")
	var east_entered_before_north_left: bool = false
	for i: int in 400:
		sim.step()
		if east.route_index >= 1 and north.route_index == 1:
			east_entered_before_north_left = true
	_check(not east_entered_before_north_left, "E-W vehicle never entered while the N-S vehicle was in the junction")
	_check(sim.collisions == 0 and sim.stop_line_overruns == 0, "no collisions or overruns at the phase change")
	_check(sim.exited == 2, "both vehicles eventually cross (exited %d)" % sim.exited)
	_check(sim.conflicting("CN_N_in0_left").has("CN_S_in0_straight") and not sim.conflicting("CN_N_in0_straight").has("CN_S_in0_straight"), "conflict table matches the network rules")


func _test_demand() -> void:
	var rate_cfg: Dictionary = {"approaches": {"AP_N": {"rate_vph": 600, "turn_split": {"straight": 1.0, "left": 0.0, "right": 0.0}}}, "profile": [[0, 1.0]]}
	var sim: TrafficSim = _sim({"demand": rate_cfg})
	sim.set_phase("PH_NS_THROUGH")
	_run_steps(sim, 3600.0)
	var arrivals: int = sim.spawned + sim.pending_arrivals()
	_check(arrivals > 540 and arrivals < 660, "Poisson demand: %d arrivals in 1 h at 600 veh/h (within 10%%)" % arrivals)
	_check(sim.collisions == 0, "no collisions under steady demand on green")
	var profile_cfg: Dictionary = {"approaches": {"AP_N": {"rate_vph": 600, "turn_split": {"straight": 1.0, "left": 0.0, "right": 0.0}}}, "profile": [[0, 0.0], [600, 1.0]]}
	var sim2: TrafficSim = _sim({"demand": profile_cfg})
	sim2.set_phase("PH_NS_THROUGH")
	_run_steps(sim2, 590.0)
	_check(sim2.spawned == 0, "time-varying demand: nothing spawns while the multiplier is 0")
	_run_steps(sim2, 1210.0)
	_check(sim2.spawned > 60, "time-varying demand: vehicles spawn after the multiplier rises (%d)" % sim2.spawned)


func _test_determinism() -> void:
	var a: TrafficSim = _sim()
	var b: TrafficSim = _sim()
	var c: TrafficSim = _sim({"seed": 7})
	var same: bool = true
	for i: int in 3000:
		if i % 500 == 0:
			a.set_phase(a.signals.phase_ids()[(i / 500) % 6])
			b.set_phase(b.signals.phase_ids()[(i / 500) % 6])
			c.set_phase(c.signals.phase_ids()[(i / 500) % 6])
		a.step()
		b.step()
		c.step()
		if i % 250 == 0 and a.state_hash() != b.state_hash():
			same = false
	_check(same and a.state_hash() == b.state_hash(), "same seed and commands give identical state hashes throughout")
	_check(a.spawned == b.spawned and a.exited == b.exited, "same seed gives identical counters")
	_check(a.state_hash() != c.state_hash(), "a different seed gives a different run")
	var before: int = a.state_hash()
	a.reset(1)
	for i: int in 3000:
		if i % 500 == 0:
			a.set_phase(a.signals.phase_ids()[(i / 500) % 6])
		a.step()
	_check(a.state_hash() == before, "reset(seed) reproduces the same run")


func _test_soak() -> void:
	# Default demand, phases switched every 7 s through all four phases plus all-red.
	# Safety invariants are checked after every single step.
	var sim: TrafficSim = _sim()
	var order: Array[String] = ["PH_NS_THROUGH", "PH_N_PROTECTED", "PH_EW_THROUGH", "PH_S_PROTECTED", "PH_E_PROTECTED", "", "PH_W_PROTECTED"]
	var violations: Array[String] = []
	var steps: int = 18000   # 1800 s
	var peak: int = 0
	for i: int in steps:
		if i % 70 == 0:
			sim.set_phase(order[(i / 70) % order.size()])
		sim.step()
		peak = maxi(peak, sim.vehicles.size())
		if violations.size() < 5:
			_collect_violations(sim, violations)
	_check(violations.is_empty(), "invariants hold every step over 1800 s %s" % [violations])
	_check(sim.collisions == 0, "no collisions in the soak run (%d) %s" % [sim.collisions, sim.collision_log])
	_check(sim.stop_line_overruns == 0, "no stop-line overruns in the soak run (%d)" % sim.stop_line_overruns)
	_check(sim.exited > 100, "traffic keeps flowing: %d vehicles exited, %d spawned, peak %d on the network" % [sim.exited, sim.spawned, peak])


func _collect_violations(sim: TrafficSim, out: Array[String]) -> void:
	for v: SimVehicle in sim.vehicles:
		if v.v < 0.0 or is_nan(v.v) or is_nan(v.s):
			out.append("vehicle %d bad speed/position %.2f/%.2f" % [v.id, v.v, v.s])
	for seg: SimSegment in sim._segments.values():
		for i: int in seg.vehicles.size():
			var cur: SimVehicle = seg.vehicles[i]
			if cur.s < -0.001 or cur.s > seg.length_m + 0.001:
				out.append("vehicle %d outside segment %s (s=%.2f)" % [cur.id, seg.id, cur.s])
			if i > 0 and seg.vehicles[i - 1].s > cur.s:
				out.append("segment %s order broken at t=%.1f" % [seg.id, sim.time_s])
