class_name FixedTimeController
extends SignalController
## Pre-timed control: a repeating plan of (phase, green seconds). Ignores traffic.
## This is the classic baseline an RL controller must beat.

var plan: Array[Dictionary] = []   # {"phase": String, "green_s": float}
var _index: int = 0


static func from_dict(net: RoadNetwork, d: Dictionary, intergreen: float) -> FixedTimeController:
	var c := FixedTimeController.new()
	c.intergreen_s = intergreen
	var raw: Variant = d.get("plan", [])
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		c.errors.append("E_CTRL: fixed_time.plan must be a non-empty array")
		return c
	for item: Variant in raw as Array:
		if typeof(item) != TYPE_DICTIONARY:
			c.errors.append("E_CTRL: plan entries must be objects")
			continue
		var phase_id: String = str((item as Dictionary).get("phase", ""))
		var green: float = float((item as Dictionary).get("green_s", 0.0))
		if not net.has_phase(phase_id):
			c.errors.append("E_CTRL: unknown phase '%s' in plan" % phase_id)
		if green <= 0.0:
			c.errors.append("E_CTRL: green_s of '%s' must be > 0" % phase_id)
		c.plan.append({"phase": phase_id, "green_s": green})
	if intergreen < 0.0:
		c.errors.append("E_CTRL: intergreen_s must be >= 0")
	return c


func controller_name() -> String:
	return "fixed_time"


func cycle_length_s() -> float:
	var total: float = 0.0
	for e: Dictionary in plan:
		total += float(e["green_s"]) + intergreen_s
	return total


func _first_phase() -> String:
	return str(plan[0]["phase"])


func _on_reset() -> void:
	_index = 0


func _decide(_sim: TrafficSim) -> String:
	if green_elapsed_s + 1e-6 >= float(plan[_index]["green_s"]):
		_index = (_index + 1) % plan.size()
		return str(plan[_index]["phase"])
	return current_phase_id
