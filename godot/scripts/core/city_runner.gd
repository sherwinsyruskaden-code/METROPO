class_name CityRunner
extends RefCounted
## Runs a city session in real time: fixed simulation steps from frame time, one signal
## controller per junction, live density and rolling statistics. Draws nothing, so it can
## be tested headless. Rendering never changes what a step computes.

signal stepped
signal restarted
signal controllers_changed(kind: String)

const SPEEDS: Array[float] = [0.5, 1.0, 2.0, 4.0, 8.0]
const WINDOW_S: float = 300.0          ## throughput and travel time cover the last 5 min
const STEP_BUDGET_US: int = 14000      ## simulation time allowed per drawn frame
const HANDOVER_S: float = 3.0          ## all red while a new controller takes over

var session: SessionConfig
var city: CityNetwork
var sim: TrafficSim
var controllers: Array[SignalController] = []
var controller_kind: String = ""
var paused: bool = false
## False while the computer cannot keep up with the chosen speed.
var keeping_up: bool = true

var _speed_index: int = 1
var _accumulator_s: float = 0.0
var _handover_until_s: float = -1.0
var _exits: Array[Vector2] = []        # (time, travel time) inside the window


## Returns the problems that prevent the session from starting.
func setup(config: SessionConfig) -> Array[String]:
	session = config
	var errors: Array[String] = config.problems()
	if not errors.is_empty():
		return errors
	city = CityNetwork.load_id(config.network_id)
	var cfg: SimConfig = config.sim_config(city)
	errors.append_array(cfg.errors)
	errors.append_array(city.errors)
	if not errors.is_empty():
		return errors
	sim = TrafficSim.for_city(city, cfg)
	controllers = config.make_controllers(config.controller, city, errors)
	if not errors.is_empty():
		return errors
	controller_kind = config.controller
	sim.demand_scale = config.demand_scale()
	sim.reset(config.seed_value)
	return errors


func dt() -> float:
	return sim.config.time_step_s


func speed() -> float:
	return SPEEDS[_speed_index]


func change_speed(direction: int) -> void:
	_speed_index = clampi(_speed_index + direction, 0, SPEEDS.size() - 1)


## Same seed, controller and density from time zero.
func restart() -> void:
	sim.reset(session.seed_value)
	for c: SignalController in controllers:
		c.reset()
	_exits.clear()
	_accumulator_s = 0.0
	_handover_until_s = -1.0
	restarted.emit()


## Swap the controller of every junction while traffic keeps moving. All signals show red
## first, so no movement starts while vehicles of the old phase are still crossing.
func set_controller(kind: String) -> Array[String]:
	var errors: Array[String] = []
	var next: Array[SignalController] = session.make_controllers(kind, city, errors)
	if not errors.is_empty():
		return errors
	controllers = next
	controller_kind = kind
	for i: int in sim.junction_count():
		sim.set_phase("", i)
	_handover_until_s = sim.time_s + HANDOVER_S
	controllers_changed.emit(kind)
	return errors


func next_manual_phase(junction_index: int) -> bool:
	var c := controllers[junction_index] as ManualController
	if c == null:
		return false
	c.request_next()
	return true


## Advance by one drawn frame of `delta` seconds. Returns the number of steps made.
func advance(delta: float) -> int:
	if paused:
		return 0
	_accumulator_s += minf(delta, 0.25) * speed()
	var started: int = Time.get_ticks_usec()
	var steps: int = 0
	keeping_up = true
	while _accumulator_s >= dt():
		step()
		_accumulator_s -= dt()
		steps += 1
		if Time.get_ticks_usec() - started > STEP_BUDGET_US and _accumulator_s >= dt():
			_accumulator_s = 0.0      # drop the backlog: slower simulation, smooth picture
			keeping_up = false
	return steps


## Position of the drawn frame between the previous and the current step (0..1).
func alpha() -> float:
	return clampf(_accumulator_s / dt(), 0.0, 1.0)


func step() -> void:
	if sim.time_s + 1e-6 >= _handover_until_s:
		for c: SignalController in controllers:
			c.update(sim)
	sim.step()
	for e: Dictionary in sim.exit_events:
		_exits.append(Vector2(e["time_s"], e["travel_s"]))
	sim.exit_events.clear()
	stepped.emit()


# --------------------------------------------------------------------- statistics

func stats() -> Dictionary:
	while not _exits.is_empty() and _exits[0].x < sim.time_s - WINDOW_S:
		_exits.pop_front()
	var waiting: int = 0
	for v: SimVehicle in sim.vehicles:
		if v.v < TrafficSim.MOVING_SPEED_MPS:
			waiting += 1
	var queued: int = 0
	for a: NetApproach in sim.network.approaches:
		queued += sim.queue_length(a.id)
	var travel: float = 0.0
	for e: Vector2 in _exits:
		travel += e.y
	return {
		"time_s": sim.time_s,
		"vehicles": sim.vehicles.size(),
		"waiting": waiting,
		"outside": sim.pending_arrivals(),
		"mean_queue": float(queued) / maxf(1.0, sim.network.approaches.size()),
		"throughput_vph": _exits.size() * 3600.0 / clampf(sim.time_s, 1.0, WINDOW_S),
		"mean_travel_s": travel / _exits.size() if not _exits.is_empty() else -1.0,
		"exited": sim.exited,
		"collisions": sim.collisions,
	}


## Per junction: phase shown, seconds in it and vehicles waiting per approach side.
func junction_stats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for j: CityNetwork.Junction in city.junctions:
		var queues: Dictionary = {}
		for side: String in CityNetwork.SIDES:
			queues[side] = sim.queue_length("%s_AP_%s" % [j.id, side])
		out.append({"id": j.id, "phase": sim.junction_signals[j.index].current_phase_id,
				"seconds": sim.junction_signals[j.index].time_in_phase_s, "queues": queues})
	return out


static func phase_title(phase_id: String) -> String:
	return {"": "All red", "PH_NS_THROUGH": "North-south", "PH_EW_THROUGH": "East-west", "PH_N_PROTECTED": "North + left",
			"PH_S_PROTECTED": "South + left", "PH_E_PROTECTED": "East + left", "PH_W_PROTECTED": "West + left"}.get(phase_id, phase_id)
