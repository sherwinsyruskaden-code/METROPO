class_name RlEnvironment
extends RefCounted
## Reinforcement-learning view of one signalised intersection: reset / step with a
## discrete action (which phase should be green), a normalised observation vector and a
## reward. Pure logic on top of TrafficSim (no nodes, no transport). The protocol server
## (tools/rl_server.gd) only translates messages to calls on this class.
##
## One decision = `decision_interval_s` of simulated time. Reward for a decision =
##   -(vehicle-seconds spent halted, incl. arrivals blocked at the network edge)
##    / (decision_interval_s * halted_vehicle_scale)  -  switch_penalty * (phase changed)

const BASE_CONFIG: String = "res://../configs/simulation/default.json"
const NETWORK: String = "res://../configs/networks/four_way_intersection.json"
const SCENARIO_DIR: String = "res://../configs/scenarios/"
const HALTED_MPS: float = 0.5

var errors: Array[String] = []
var intersection_id: String = "I0"
var default_scenario: String = "medium_balanced"
var decision_interval_s: float = 5.0
var episode_s: float = 1800.0
var min_green_s: float = 6.0
var intergreen_s: float = 3.0
var detector_range_m: float = 50.0
var queue_cap: float = 20.0
var halted_scale: float = 10.0
var switch_penalty: float = 0.0
## "relative": action k = k-th phase after the current one in `phase_cycle` (0 = keep).
## "absolute": action k = phase_cycle[k].
var action_mode: String = "relative"
var phase_cycle: Array[String] = []

var network: RoadNetwork
var sim: TrafficSim
var controller: RlSignalController = RlSignalController.new()
var scenario_name: String = ""
var controller_name: String = "rl"

var _active: SignalController = null     # RL controller, or a baseline when evaluating
var _collector := MetricsCollector.new()

var _in_lanes: Array[NetLane] = []
var _phase_ids: Array[String] = []
var _done: bool = true


static func create(config_path: String = "res://../configs/rl/default.json") -> RlEnvironment:
	var e := RlEnvironment.new()
	var real_path: String = NetworkLoader.resolve_path(config_path)
	var json := JSON.new()
	if not FileAccess.file_exists(real_path) or json.parse(FileAccess.get_file_as_string(real_path)) != OK \
			or typeof(json.data) != TYPE_DICTIONARY:
		e.errors.append("E_RL: cannot read %s" % real_path)
		return e
	var d: Dictionary = json.data as Dictionary
	e.intersection_id = str(d.get("intersection_id", e.intersection_id))
	e.default_scenario = str(d.get("default_scenario", e.default_scenario))
	e.decision_interval_s = float(d.get("decision_interval_s", e.decision_interval_s))
	e.episode_s = float(d.get("episode_s", e.episode_s))
	e.min_green_s = float(d.get("min_green_s", e.min_green_s))
	e.intergreen_s = float(d.get("intergreen_s", e.intergreen_s))
	e.detector_range_m = float(d.get("detector_range_m", e.detector_range_m))
	e.queue_cap = float(d.get("queue_cap_vehicles", e.queue_cap))
	var r: Dictionary = d.get("reward", {}) as Dictionary
	e.halted_scale = float(r.get("halted_vehicle_scale", e.halted_scale))
	e.switch_penalty = float(r.get("switch_penalty", e.switch_penalty))
	e.action_mode = str(d.get("action_mode", e.action_mode))
	for p: Variant in d.get("phase_cycle", []) as Array:
		e.phase_cycle.append(str(p))
	if not ["relative", "absolute"].has(e.action_mode):
		e.errors.append("E_RL: action_mode must be relative or absolute")
	if e.decision_interval_s <= 0.0 or e.episode_s < e.decision_interval_s or e.queue_cap <= 0.0 or e.halted_scale <= 0.0:
		e.errors.append("E_RL: decision_interval_s, episode_s, queue_cap_vehicles and halted_vehicle_scale must be positive and consistent")
	e.network = NetworkLoader.load_file(NETWORK)
	e.errors.append_array(NetworkValidator.validate(e.network))
	if e.errors.is_empty():
		e._index_network()
	return e


func _index_network() -> void:
	for a: NetApproach in network.approaches:
		for l: NetLane in network.lanes_of(a.id, NetLane.DIR_IN):
			_in_lanes.append(l)
	for p: NetSignalPhase in network.signal_phases:
		_phase_ids.append(p.id)
	if phase_cycle.is_empty():
		phase_cycle.assign(_phase_ids)
	var sorted_cycle: Array[String] = phase_cycle.duplicate()
	var sorted_ids: Array[String] = _phase_ids.duplicate()
	sorted_cycle.sort()
	sorted_ids.sort()
	if sorted_cycle != sorted_ids:
		errors.append("E_RL: phase_cycle must list every network phase exactly once")
	_phase_ids.assign(phase_cycle)
	controller.setup(network, min_green_s, intergreen_s)


func obs_names() -> Array[String]:
	var names: Array[String] = []
	for l: NetLane in _in_lanes:
		names.append("halted_%s" % l.id)
	for l: NetLane in _in_lanes:
		names.append("near_%s" % l.id)
	for a: NetApproach in network.approaches:
		names.append("pending_%s" % a.id)
	for p: String in _phase_ids:
		names.append("phase_%s" % p)
	names.append("all_red")
	names.append("green_elapsed")
	return names


func _action_names() -> Array[String]:
	if action_mode == "absolute":
		return _phase_ids
	var names: Array[String] = ["keep"]
	for k: int in range(1, _phase_ids.size()):
		names.append("next+%d" % k if k > 1 else "next")
	return names


func spec() -> Dictionary:
	return {
		"obs_size": obs_names().size(), "obs_names": obs_names(),
		"n_actions": _phase_ids.size(), "action_names": _action_names(), "action_mode": action_mode,
		"decision_interval_s": decision_interval_s, "episode_s": episode_s,
		"min_green_s": min_green_s, "intergreen_s": intergreen_s,
	}


## Start a new episode. Returns false (and fills `errors`) for an unknown scenario.
## `baseline` ("fixed_time" / "actuated") replaces the agent by that controller; actions
## are then ignored. Same episode loop, reward and metrics, so results are comparable.
func reset(seed_value: int, scenario: String = "", baseline: String = "") -> bool:
	scenario_name = scenario if scenario != "" else default_scenario
	var sc: Scenario = Scenario.load_file(SCENARIO_DIR + scenario_name + ".json")
	var cfg: SimConfig = sc.make_config(BASE_CONFIG)
	var problems: Array[String] = []
	problems.append_array(sc.errors)
	problems.append_array(cfg.errors)
	if not problems.is_empty():
		errors = problems
		return false
	if baseline != "":
		var ctrl_errors: Array[String] = []
		_active = ControllerLoader.create(baseline, network, Evaluation.CONTROLLERS, ctrl_errors)
		if _active == null:
			errors = ctrl_errors
			return false
	else:
		_active = controller
	controller_name = baseline if baseline != "" else "rl"
	sim = TrafficSim.new(network, cfg)
	sim.reset(seed_value)
	_active.reset()
	_collector.reset()
	_active.update(sim)   # enters the first phase
	_done = false
	return true


func observation() -> Array[float]:
	var out: Array[float] = []
	var halted: Array[float] = []
	var near: Array[float] = []
	for l: NetLane in _in_lanes:
		var seg: SimSegment = sim.lane_segment(l.id)
		var limit_s: float = seg.length_m - detector_range_m
		var h: int = 0
		var n: int = 0
		for v: SimVehicle in seg.vehicles:
			if v.v < HALTED_MPS:
				h += 1
			if v.s >= limit_s:
				n += 1
		halted.append(minf(float(h) / queue_cap, 1.0))
		near.append(minf(float(n) / queue_cap, 1.0))
	out.append_array(halted)
	out.append_array(near)
	for a: NetApproach in network.approaches:
		out.append(minf(float(sim.pending_arrivals_of(a.id)) / queue_cap, 1.0))
	for p: String in _phase_ids:
		out.append(1.0 if (p == _active.current_phase_id and not _active.is_clearing()) else 0.0)
	out.append(1.0 if _active.is_clearing() else 0.0)
	out.append(minf(_active.green_elapsed_s / 60.0, 1.0))
	return out


## Apply one decision. `action` indexes the phase list. Returns
## {"obs", "reward", "terminated", "truncated", "info"} or {"error": text}.
func step(action: int) -> Dictionary:
	if sim == null or _done:
		return {"error": "step called before reset or after the episode ended"}
	if action < 0 or action >= _phase_ids.size():
		return {"error": "action %d out of range 0..%d" % [action, _phase_ids.size() - 1]}
	var before: String = _active.current_phase_id
	if _active == controller:
		controller.request_phase(_target_phase(action))
	var steps: int = int(round(decision_interval_s / sim.config.time_step_s))
	var halted_seconds: float = 0.0
	var dt: float = sim.config.time_step_s
	for i: int in steps:
		_active.update(sim)
		sim.step()
		_collector.sample(sim)
		var h: int = sim.pending_arrivals()
		for v: SimVehicle in sim.vehicles:
			if v.v < HALTED_MPS:
				h += 1
		halted_seconds += float(h) * dt
	var changed: bool = _active.current_phase_id != before or _active.is_clearing()
	var reward: float = -halted_seconds / (decision_interval_s * halted_scale) - (switch_penalty if changed else 0.0)
	var truncated: bool = sim.time_s + 1e-6 >= episode_s
	_done = truncated
	var m: Dictionary = sim.metrics()
	var info: Dictionary = {
		"time_s": snappedf(sim.time_s, 0.01), "phase": _active.current_phase_id,
		"clearing": _active.is_clearing(), "vehicles": m["vehicles"], "exited": m["exited"],
		"pending": m["pending_arrivals"], "collisions": m["collisions"],
		"halted_vehicle_seconds": snappedf(halted_seconds, 0.01), "scenario": scenario_name,
		"controller": controller_name,
	}
	if truncated:
		info["episode_metrics"] = _collector.summary(sim)
	return {
		"obs": observation(), "reward": reward, "terminated": false, "truncated": truncated,
		"info": info,
	}


func _target_phase(action: int) -> String:
	if action_mode == "absolute":
		return _phase_ids[action]
	return _phase_ids[(_phase_ids.find(controller.effective_phase_id()) + action) % _phase_ids.size()]


func reset_info() -> Dictionary:
	return {"time_s": 0.0, "phase": _active.current_phase_id, "scenario": scenario_name, "controller": controller_name}
