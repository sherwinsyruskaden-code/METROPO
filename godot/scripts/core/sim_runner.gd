class_name SimulationRunner
extends Node
## Drives a TrafficSim from the game loop in visual mode: accumulates frame time and
## advances the simulation in fixed steps (never a variable step). Owns no rendering;
## views read `sim`. Headless runs do not use this node (see tools/headless_sim.gd).

signal status_changed(text: String)

@export var sim_config_path: String = "res://../configs/simulation/default.json"
@export var max_steps_per_frame: int = 60

const SPEEDS: Array[float] = [0.5, 1.0, 2.0, 4.0, 8.0]
const STATUS_INTERVAL_S: float = 0.25

var sim: TrafficSim
var paused: bool = false

var _speed_index: int = 1
var _accumulator_s: float = 0.0
var _status_timer_s: float = 0.0


func setup(net: RoadNetwork) -> bool:
	var cfg: SimConfig = SimConfig.load_file(sim_config_path)
	if not cfg.errors.is_empty():
		for e: String in cfg.errors:
			push_error("Simulation config: " + e)
		return false
	sim = TrafficSim.new(net, cfg)
	var phases: Array[String] = sim.signals.phase_ids()
	if not phases.is_empty():
		sim.set_phase(phases[0])
	_emit_status()
	return true


func time_scale() -> float:
	return SPEEDS[_speed_index]


func toggle_pause() -> void:
	paused = not paused
	_emit_status()


func change_speed(direction: int) -> void:
	_speed_index = clampi(_speed_index + direction, 0, SPEEDS.size() - 1)
	_emit_status()


## Cycle through the phases, then "all red", then back to the first phase.
func next_phase() -> void:
	if sim == null:
		return
	var phases: Array[String] = sim.signals.phase_ids()
	var current: int = phases.find(sim.signals.current_phase_id)
	var next_index: int = current + 1
	sim.set_phase("" if next_index == phases.size() else phases[next_index % phases.size()])
	_emit_status()


func _process(delta: float) -> void:
	if sim == null:
		return
	if not paused:
		_accumulator_s += delta * time_scale()
		var steps: int = 0
		while _accumulator_s >= sim.config.time_step_s and steps < max_steps_per_frame:
			sim.step()
			_accumulator_s -= sim.config.time_step_s
			steps += 1
		if steps == max_steps_per_frame:
			_accumulator_s = 0.0   # fell behind: drop the backlog instead of spiralling
	_status_timer_s += delta
	if _status_timer_s >= STATUS_INTERVAL_S:
		_status_timer_s = 0.0
		_emit_status()


func _emit_status() -> void:
	if sim == null:
		return
	var m: Dictionary = sim.metrics()
	var queues: Array[String] = []
	for ap: String in m["queues"]:
		queues.append("%s %d" % [ap.trim_prefix("AP_"), int(m["queues"][ap])])
	status_changed.emit("Sim %s t=%d s x%s | Phase: %s | Vehicles %d  Exited %d  Collisions %d | Queues %s" % [
			"PAUSED" if paused else "running", int(sim.time_s), str(time_scale()),
			sim.signals.current_phase_id if sim.signals.current_phase_id != "" else "ALL RED",
			int(m["vehicles"]), int(m["exited"]), int(m["collisions"]), ", ".join(queues)])
