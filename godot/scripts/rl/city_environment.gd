class_name CityEnvironment
extends RefCounted
## Multi-agent view of a connected city (Phase 15, ADR-0019): one agent per junction, all
## acting on ONE TrafficSim. Same interface as CorridorEnvironment, so the protocol server
## treats both alike.
##
## Observation (28 floats) and actions are those of RlEnvironment, built from the agent's
## own junction only. Reward of agent k for one decision =
##   -(vehicle-seconds halted on k's approaches or inside k, plus arrivals waiting outside
##     k's entry roads) / (decision_interval_s * halted_vehicle_scale)
## On the last step `info["network"]["episode_metrics"]` holds the metrics of the whole
## city (door-to-door travel time, vehicles that left the city, ...).
## Config: configs/rl/*.json with "city_network" (id in configs/networks/city/).

const SIMULATION_CONFIG: String = "res://../configs/simulation/city.json"
const HALTED_MPS: float = 0.5

var errors: Array[String] = []
var ids: Array[String] = []
var city: CityNetwork
var sim: TrafficSim

var _settings: RlEnvironment                     # timing, observation and reward settings
var _agents: Array[RlSignalController] = []
var _active: Array[SignalController] = []         # the agents, or a baseline
var _observations: Array[RlObservation] = []
var _collector := MetricsCollector.new()
var _halted_s: PackedFloat64Array = PackedFloat64Array()
var _queue_sum: PackedFloat64Array = PackedFloat64Array()
var _decisions: int = 0
var _scenario: String = ""
var _controller: String = "rl"
var _done: bool = true


static func create(config_path: String) -> CityEnvironment:
	var e := CityEnvironment.new()
	e._settings = RlEnvironment.create(config_path)
	e.errors.append_array(e._settings.errors)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NetworkLoader.resolve_path(config_path)))
	var network_id: String = str((parsed as Dictionary).get("city_network", "")) if typeof(parsed) == TYPE_DICTIONARY else ""
	e.city = CityNetwork.load_id(network_id)
	e.errors.append_array(e.city.errors)
	if not e.errors.is_empty():
		return e
	for j: CityNetwork.Junction in e.city.junctions:
		e.ids.append(j.id)
		var c := RlSignalController.new()
		c.setup(j.network, e._settings.min_green_s, e._settings.intergreen_s)
		c.phase_order.assign(e._settings.phase_cycle)
		c.junction_index = j.index
		e._agents.append(c)
		var o := RlObservation.new()
		o.setup(j.network, e._settings.phase_cycle, e._settings.detector_range_m, e._settings.queue_cap)
		e._observations.append(o)
	return e


func spec() -> Dictionary:
	var d: Dictionary = {}
	for k: int in ids.size():
		var s: Dictionary = _settings.spec()
		s["obs_names"] = _observations[k].names()
		d[ids[k]] = s
	return d


func reset(seed_value: int, scenario: String = "", baseline: String = "") -> bool:
	_scenario = scenario if scenario != "" else _settings.default_scenario
	var sc: Scenario = Scenario.load_file(RlEnvironment.SCENARIO_DIR + _scenario + ".json")
	var cfg: SimConfig = sc.make_config(SIMULATION_CONFIG)
	var problems: Array[String] = []
	problems.append_array(sc.errors)
	problems.append_array(cfg.errors)
	if problems.is_empty():
		cfg.demand = city.expand_demand(cfg.demand)
		problems.append_array(city.errors)
		city.errors.clear()
	if problems.is_empty() and baseline != "":
		_active = CityControllers.baseline(baseline, city, problems)
	else:
		_active.assign(_agents)
	if not problems.is_empty():
		errors = problems
		return false
	_controller = baseline if baseline != "" else "rl"
	sim = TrafficSim.for_city(city, cfg)
	sim.reset(seed_value)
	_collector.reset()
	_queue_sum.resize(ids.size())
	_queue_sum.fill(0.0)
	_halted_s.resize(ids.size())
	_decisions = 0
	for c: SignalController in _active:
		c.reset()
		c.update(sim)   # enters the first phase
	_done = false
	return true


func observations() -> Dictionary:
	var d: Dictionary = {}
	for k: int in ids.size():
		d[ids[k]] = _observations[k].build(sim, _active[k])
	return d


func reset_info() -> Dictionary:
	var d: Dictionary = {}
	for k: int in ids.size():
		d[ids[k]] = {"time_s": 0.0, "phase": _active[k].current_phase_id, "scenario": _scenario, "controller": _controller}
	return d


func step(actions: Dictionary) -> Dictionary:
	if sim == null or _done:
		return {"error": "step called before reset or after the episode ended"}
	var order: Array[String] = _settings.phase_cycle
	for id: String in ids:
		if not actions.has(id) or int(actions[id]) < 0 or int(actions[id]) >= order.size():
			return {"error": "actions must contain a value 0..%d for '%s'" % [order.size() - 1, id]}
	if _controller == "rl":
		for k: int in ids.size():
			var a: int = int(actions[ids[k]])
			if _settings.action_mode == "relative":
				a = (order.find(_agents[k].effective_phase_id()) + a) % order.size()
			_agents[k].request_phase(order[a])
	_halted_s.fill(0.0)
	var dt: float = sim.config.time_step_s
	for i: int in int(round(_settings.decision_interval_s / dt)):
		for c: SignalController in _active:
			c.update(sim)
		sim.step()
		_collector.sample(sim)
		sim.exit_events.clear()
		_count_halted(dt)
	_decisions += 1
	return _result()


func _count_halted(dt: float) -> void:
	for v: SimVehicle in sim.vehicles:
		if v.v < HALTED_MPS:
			var k: int = v.segment().junction_index
			if k >= 0:
				_halted_s[k] += dt
	var waiting: PackedInt64Array = sim.pending_per_junction()
	for k: int in waiting.size():
		_halted_s[k] += float(waiting[k]) * dt


func _result() -> Dictionary:
	_done = sim.time_s + 1e-6 >= _settings.episode_s
	var reward: Dictionary = {}
	var info: Dictionary = {}
	for k: int in ids.size():
		reward[ids[k]] = -_halted_s[k] / (_settings.decision_interval_s * _settings.halted_scale)
		_queue_sum[k] += _halted_s[k] / _settings.decision_interval_s
		info[ids[k]] = {
			"time_s": snappedf(sim.time_s, 0.01), "phase": _active[k].current_phase_id,
			"clearing": _active[k].is_clearing(), "halted_vehicle_seconds": snappedf(_halted_s[k], 0.01),
			"vehicles_crossed": sim.crossed[k], "scenario": _scenario, "controller": _controller,
		}
		if _done:
			info[ids[k]]["mean_halted_vehicles"] = snappedf(_queue_sum[k] / _decisions, 0.01)
			info[ids[k]]["phase_switches"] = _active[k].switches
	info["network"] = {"time_s": snappedf(sim.time_s, 0.01), "vehicles": sim.vehicles.size(),
			"exited": sim.exited, "pending": sim.pending_arrivals(), "collisions": sim.collisions}
	if _done:
		info["network"]["episode_metrics"] = _collector.summary(sim)
	return {"obs": observations(), "reward": reward, "info": info, "terminated": false, "truncated": _done}
