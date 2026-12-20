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

var network: RoadNetwork
var sim: TrafficSim
var controller: RlSignalController = RlSignalController.new()
var scenario_name: String = ""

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


func spec() -> Dictionary:
	return {
		"obs_size": obs_names().size(), "obs_names": obs_names(),
		"n_actions": _phase_ids.size(), "action_names": _phase_ids,
		"decision_interval_s": decision_interval_s, "episode_s": episode_s,
		"min_green_s": min_green_s, "intergreen_s": intergreen_s,
	}


## Start a new episode. Returns false (and fills `errors`) for an unknown scenario.
func reset(seed_value: int, scenario: String = "") -> bool:
	scenario_name = scenario if scenario != "" else default_scenario
	var sc: Scenario = Scenario.load_file(SCENARIO_DIR + scenario_name + ".json")
	var cfg: SimConfig = sc.make_config(BASE_CONFIG)
	var problems: Array[String] = []
	problems.append_array(sc.errors)
	problems.append_array(cfg.errors)
	if not problems.is_empty():
		errors = problems
		return false
	sim = TrafficSim.new(network, cfg)
	sim.reset(seed_value)
	controller.reset()
	controller.update(sim)   # enters the first phase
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
		out.append(1.0 if (p == controller.current_phase_id and not controller.is_clearing()) else 0.0)
	out.append(1.0 if controller.is_clearing() else 0.0)
	out.append(minf(controller.green_elapsed_s / 60.0, 1.0))
	return out


## Apply one decision. `action` indexes the phase list. Returns
## {"obs", "reward", "terminated", "truncated", "info"} or {"error": text}.
func step(action: int) -> Dictionary:
	if sim == null or _done:
		return {"error": "step called before reset or after the episode ended"}
	if action < 0 or action >= _phase_ids.size():
		return {"error": "action %d out of range 0..%d" % [action, _phase_ids.size() - 1]}
	var before: String = controller.current_phase_id
	controller.request_phase(_phase_ids[action])
	var steps: int = int(round(decision_interval_s / sim.config.time_step_s))
	var halted_seconds: float = 0.0
	var dt: float = sim.config.time_step_s
	for i: int in steps:
		controller.update(sim)
		sim.step()
		var h: int = sim.pending_arrivals()
		for v: SimVehicle in sim.vehicles:
			if v.v < HALTED_MPS:
				h += 1
		halted_seconds += float(h) * dt
	var changed: bool = controller.current_phase_id != before or controller.is_clearing()
	var reward: float = -halted_seconds / (decision_interval_s * halted_scale) - (switch_penalty if changed else 0.0)
	var truncated: bool = sim.time_s + 1e-6 >= episode_s
	_done = truncated
	var m: Dictionary = sim.metrics()
	return {
		"obs": observation(), "reward": reward, "terminated": false, "truncated": truncated,
		"info": {
			"time_s": snappedf(sim.time_s, 0.01), "phase": controller.current_phase_id,
			"clearing": controller.is_clearing(), "vehicles": m["vehicles"], "exited": m["exited"],
			"pending": m["pending_arrivals"], "collisions": m["collisions"],
			"halted_vehicle_seconds": snappedf(halted_seconds, 0.01), "scenario": scenario_name,
		},
	}


func reset_info() -> Dictionary:
	return {"time_s": 0.0, "phase": controller.current_phase_id, "scenario": scenario_name}
