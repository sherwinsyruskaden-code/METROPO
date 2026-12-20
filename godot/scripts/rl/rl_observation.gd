class_name RlObservation
extends RefCounted
## Builds the normalised observation vector of one intersection (see
## docs/architecture/RL_ENVIRONMENT.md). Shared by the training environment and by the
## visual-mode policy controller, so a policy sees identical inputs in both.

const HALTED_MPS: float = 0.5

var detector_range_m: float = 50.0
var queue_cap: float = 20.0

var _network: RoadNetwork
var _in_lanes: Array[NetLane] = []
var _phase_cycle: Array[String] = []


func setup(net: RoadNetwork, phase_cycle: Array[String], detector_range: float, queue_capacity: float) -> void:
	_network = net
	detector_range_m = detector_range
	queue_cap = queue_capacity
	_phase_cycle = phase_cycle.duplicate()
	_in_lanes.clear()
	for a: NetApproach in net.approaches:
		for l: NetLane in net.lanes_of(a.id, NetLane.DIR_IN):
			_in_lanes.append(l)


func names() -> Array[String]:
	var out: Array[String] = []
	for l: NetLane in _in_lanes:
		out.append("halted_%s" % l.id)
	for l: NetLane in _in_lanes:
		out.append("near_%s" % l.id)
	for a: NetApproach in _network.approaches:
		out.append("pending_%s" % a.id)
	for p: String in _phase_cycle:
		out.append("phase_%s" % p)
	out.append("all_red")
	out.append("green_elapsed")
	return out


func build(sim: TrafficSim, ctrl: SignalController) -> Array[float]:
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
	var out: Array[float] = []
	out.append_array(halted)
	out.append_array(near)
	for a: NetApproach in _network.approaches:
		out.append(minf(float(sim.pending_arrivals_of(a.id)) / queue_cap, 1.0))
	for p: String in _phase_cycle:
		out.append(1.0 if (p == ctrl.current_phase_id and not ctrl.is_clearing()) else 0.0)
	out.append(1.0 if ctrl.is_clearing() else 0.0)
	out.append(minf(ctrl.green_elapsed_s / 60.0, 1.0))
	return out
