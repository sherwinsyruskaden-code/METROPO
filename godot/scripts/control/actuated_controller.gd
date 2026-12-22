class_name ActuatedController
extends SignalController
## Vehicle-actuated control with gap-out and max-out (standard traffic-engineering logic).
## Detectors: any vehicle whose movement is served by a phase and that is within
## `detector_range_m` of the stop line (queued or approaching) counts as demand.
##  - A green is held at least `min_green_s`.
##  - After that it ends when no served vehicle was detected for `gap_s` (gap-out) or
##    after `max_green_s` (max-out).
##  - The next phase is the next one in cyclic `order` that has demand; if no phase
##    has demand the current green is kept ("rest in green").
## Uses only information a real loop detector could provide.

var order: Array[String] = []
var min_green_s: float = 6.0
var max_green_s: float = 35.0
var gap_s: float = 3.0
var detector_range_m: float = 35.0

var _since_detection_s: float = 0.0
var _in_lane_ids: Array[String] = []
var _greens: Dictionary = {}   # phase id -> {connection id: true}


static func from_dict(net: RoadNetwork, d: Dictionary, intergreen: float) -> ActuatedController:
	var c := ActuatedController.new()
	c.intergreen_s = intergreen
	c.min_green_s = float(d.get("min_green_s", c.min_green_s))
	c.max_green_s = float(d.get("max_green_s", c.max_green_s))
	c.gap_s = float(d.get("gap_s", c.gap_s))
	c.detector_range_m = float(d.get("detector_range_m", c.detector_range_m))
	var raw: Variant = d.get("order", [])
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		c.errors.append("E_CTRL: actuated.order must be a non-empty array")
	else:
		for p: Variant in raw as Array:
			if not net.has_phase(str(p)):
				c.errors.append("E_CTRL: unknown phase '%s' in order" % str(p))
			c.order.append(str(p))
	if c.min_green_s <= 0.0 or c.max_green_s < c.min_green_s or c.gap_s <= 0.0 or c.detector_range_m <= 0.0:
		c.errors.append("E_CTRL: need 0 < min_green_s <= max_green_s, gap_s > 0, detector_range_m > 0")
	if intergreen < 0.0:
		c.errors.append("E_CTRL: intergreen_s must be >= 0")
	for lane: NetLane in net.lanes:
		if lane.direction == NetLane.DIR_IN:
			c._in_lane_ids.append(lane.id)
	for phase: NetSignalPhase in net.signal_phases:
		var conns: Dictionary = {}
		for gid: String in phase.green_group_ids:
			var g: NetSignalGroup = net.get_group(gid)
			if g != null:
				for cid: String in g.connection_ids:
					conns[cid] = true
		c._greens[phase.id] = conns
	return c


func controller_name() -> String:
	return "actuated"


## Number of vehicles waiting or approaching within the detector range whose movement
## is green in `phase_id`.
func demand_count(sim: TrafficSim, phase_id: String) -> int:
	var served: Dictionary = _greens.get(phase_id, {})
	var n: int = 0
	for lane_id: String in _in_lane_ids:
		var seg: SimSegment = sim.lane_segment(lane_id)
		var limit_s: float = seg.length_m - detector_range_m
		for i: int in range(seg.vehicles.size() - 1, -1, -1):   # front vehicle first
			var v: SimVehicle = seg.vehicles[i]
			if v.s < limit_s:
				break
			if served.has(v.connection_id()):
				n += 1
	return n


func _first_phase() -> String:
	return order[0]


func _on_reset() -> void:
	_since_detection_s = 0.0


func _on_enter(_sim: TrafficSim, _phase_id: String) -> void:
	_since_detection_s = 0.0


func _decide(sim: TrafficSim) -> String:
	if demand_count(sim, current_phase_id) > 0:
		_since_detection_s = 0.0
	else:
		_since_detection_s += sim.config.time_step_s
	if green_elapsed_s + 1e-6 < min_green_s:
		return current_phase_id
	var gapped_out: bool = _since_detection_s + 1e-6 >= gap_s
	var maxed_out: bool = green_elapsed_s + 1e-6 >= max_green_s
	if not (gapped_out or maxed_out):
		return current_phase_id
	var start: int = order.find(current_phase_id)
	for k: int in range(1, order.size() + 1):
		var candidate: String = order[(start + k) % order.size()]
		if candidate != current_phase_id and demand_count(sim, candidate) > 0:
			return candidate
	return current_phase_id
