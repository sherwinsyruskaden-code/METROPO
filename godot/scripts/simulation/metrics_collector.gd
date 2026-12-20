class_name MetricsCollector
extends RefCounted
## Evaluation metrics over a run. Call `sample(sim)` after every step; it records queue
## statistics once per `sample_interval_s`. `summary(sim)` returns the final numbers.
## Delay-style metrics also count vehicles still in the system at the end, so a
## controller cannot look good by leaving cars unserved.

var sample_interval_s: float = 1.0
var _next_sample_s: float = 0.0
var _samples: int = 0
var _queue_sum: float = 0.0
var _queue_max: int = 0
var _vehicle_sum: float = 0.0
var _speed_sum: float = 0.0


func reset() -> void:
	_next_sample_s = 0.0
	_samples = 0
	_queue_sum = 0.0
	_queue_max = 0
	_vehicle_sum = 0.0
	_speed_sum = 0.0


static func total_queue(sim: TrafficSim) -> int:
	var n: int = 0
	for a: NetApproach in sim.network.approaches:
		n += sim.queue_length(a.id)
	return n


func sample(sim: TrafficSim) -> void:
	if sim.time_s + 1e-6 < _next_sample_s:
		return
	_next_sample_s += sample_interval_s
	var q: int = total_queue(sim)
	_samples += 1
	_queue_sum += q
	_queue_max = maxi(_queue_max, q)
	_vehicle_sum += sim.vehicles.size()
	_speed_sum += sim.mean_speed_mps()


func summary(sim: TrafficSim) -> Dictionary:
	var m: Dictionary = sim.metrics()
	var in_system_stopped_s: float = 0.0
	for v: SimVehicle in sim.vehicles:
		in_system_stopped_s += v.stopped_time_s
	var served: int = int(m["exited"])
	var total_stopped_s: float = sim.total_stopped_time_s + in_system_stopped_s
	var generated: int = int(m["spawned"]) + int(m["pending_arrivals"])
	return {
		"duration_s": snappedf(sim.time_s, 0.1),
		"throughput_vph": snappedf(float(served) / maxf(sim.time_s, 1e-9) * 3600.0, 0.1),
		"vehicles_exited": served,
		"vehicles_unserved": generated - served,
		"mean_travel_time_s": snappedf(float(m["mean_travel_time_s"]), 0.01),
		"mean_stopped_time_per_exited_s": snappedf(float(m["mean_stopped_time_s"]), 0.01),
		"total_stopped_time_s": snappedf(total_stopped_s, 0.1),
		"stops_per_exited": snappedf(float(m["total_stops"]) / maxf(float(served), 1.0), 0.001),
		"mean_total_queue": snappedf(_queue_sum / maxf(float(_samples), 1.0), 0.01),
		"max_total_queue": _queue_max,
		"mean_vehicles_in_system": snappedf(_vehicle_sum / maxf(float(_samples), 1.0), 0.01),
		"mean_speed_mps": snappedf(_speed_sum / maxf(float(_samples), 1.0), 0.001),
		"collisions": int(m["collisions"]),
		"stop_line_overruns": int(m["stop_line_overruns"]),
	}
