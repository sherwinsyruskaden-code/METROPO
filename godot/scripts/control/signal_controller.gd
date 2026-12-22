class_name SignalController
extends RefCounted
## Base class of traffic-signal controllers. A controller looks at the simulation each
## time step (call `update(sim)` BEFORE `sim.step()`) and sets the signal phase.
##
## It owns the phase state machine: GREEN(phase) -> CLEARANCE (all red for
## `intergreen_s`) -> GREEN(next phase). Subclasses only implement `_decide`, which
## names the phase that should be green next (the current one = keep). The all-red
## clearance stands in for yellow + all-red: vehicles already past the stop line keep
## their claim on the junction, so the next phase cannot enter before they clear.
## Controllers only use public TrafficSim API (no rendering, no internals).

var errors: Array[String] = []
var intergreen_s: float = 3.0
## Junction whose signals this controller sets (0 in a one-junction simulation).
var junction_index: int = 0
var current_phase_id: String = ""
var green_elapsed_s: float = 0.0
var switches: int = 0

var _clearing: bool = false
var _clearing_elapsed_s: float = 0.0
var _target_phase_id: String = ""
var _started: bool = false


func controller_name() -> String:
	return "base"


## Forget all state (call together with TrafficSim.reset).
func reset() -> void:
	current_phase_id = ""
	green_elapsed_s = 0.0
	switches = 0
	_clearing = false
	_clearing_elapsed_s = 0.0
	_target_phase_id = ""
	_started = false
	_on_reset()


func update(sim: TrafficSim) -> void:
	var dt: float = sim.config.time_step_s
	if not _started:
		_started = true
		_enter(sim, _first_phase())
		return
	if _clearing:
		_clearing_elapsed_s += dt
		if _clearing_elapsed_s + 1e-6 >= intergreen_s:
			_enter(sim, _target_phase_id)
		return
	green_elapsed_s += dt
	var next_phase: String = _decide(sim)
	if next_phase != "" and next_phase != current_phase_id:
		if intergreen_s <= 0.0:
			_enter(sim, next_phase)
		else:
			_clearing = true
			_clearing_elapsed_s = 0.0
			_target_phase_id = next_phase
			sim.set_phase("", junction_index)


func is_clearing() -> bool:
	return _clearing


## The phase that is green now, or the one that will be green after the clearance.
func effective_phase_id() -> String:
	return _target_phase_id if _clearing else current_phase_id


# -- hooks for subclasses ------------------------------------------------------

func _first_phase() -> String:
	return ""


func _decide(_sim: TrafficSim) -> String:
	return current_phase_id


func _on_reset() -> void:
	pass


func _on_enter(_sim: TrafficSim, _phase_id: String) -> void:
	pass


func _enter(sim: TrafficSim, phase_id: String) -> void:
	sim.set_phase(phase_id, junction_index)
	current_phase_id = phase_id
	green_elapsed_s = 0.0
	_clearing = false
	switches += 1
	_on_enter(sim, phase_id)
