class_name ManualController
extends SignalController
## Signals switched by hand. Uses the same all-red clearance as every other controller.

var _phases: Array[String] = []
var _wanted: String = ""


func setup(network: RoadNetwork) -> void:
	_phases.clear()
	for p: NetSignalPhase in network.signal_phases:
		_phases.append(p.id)
	_wanted = _first_phase()


func controller_name() -> String:
	return "manual"


func request_next() -> void:
	_wanted = _phases[(_phases.find(effective_phase_id()) + 1) % _phases.size()]


func _first_phase() -> String:
	return _phases[0] if not _phases.is_empty() else ""


func _decide(_sim: TrafficSim) -> String:
	return _wanted


func _on_reset() -> void:
	_wanted = _first_phase()
