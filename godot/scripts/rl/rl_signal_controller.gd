class_name RlSignalController
extends SignalController
## Controller whose phase choice comes from outside (an RL agent): `request_phase`
## states the wanted phase; the base class applies the all-red clearance. A request to
## leave the current phase is held until the minimum green has elapsed, so an agent
## cannot flicker the signal.

var min_green_s: float = 6.0
var requested_phase_id: String = ""
var phase_order: Array[String] = []


func controller_name() -> String:
	return "rl"


func setup(net: RoadNetwork, min_green: float, intergreen: float) -> void:
	min_green_s = min_green
	intergreen_s = intergreen
	phase_order.clear()
	for p: NetSignalPhase in net.signal_phases:
		phase_order.append(p.id)


func request_phase(phase_id: String) -> void:
	requested_phase_id = phase_id


func _first_phase() -> String:
	return phase_order[0]


func _on_reset() -> void:
	requested_phase_id = ""


func _decide(_sim: TrafficSim) -> String:
	if requested_phase_id != "" and requested_phase_id != current_phase_id and green_elapsed_s + 1e-6 >= min_green_s:
		return requested_phase_id
	return current_phase_id
