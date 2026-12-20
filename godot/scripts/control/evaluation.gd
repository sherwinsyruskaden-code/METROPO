class_name Evaluation
extends RefCounted
## Runs one controller on one scenario and seed, headless, and returns its metrics.
## The same function is used by the baseline tool and the tests, so reported numbers
## and tested behaviour cannot drift apart.

const BASE_CONFIG: String = "res://../configs/simulation/default.json"
const NETWORK: String = "res://../configs/networks/four_way_intersection.json"
const CONTROLLERS: String = "res://../configs/controllers/default.json"


## Returns {"ok": bool, "errors": Array[String], "metrics": Dictionary, "state_hash": int,
## "switches": int, "wall_s": float}. `controller_kind` is "fixed_time" or "actuated".
static func run_episode(controller_kind: String, scenario: Scenario, seed_value: int,
		duration_s: float = -1.0, net: RoadNetwork = null) -> Dictionary:
	var errors: Array[String] = []
	if net == null:
		net = NetworkLoader.load_file(NETWORK)
		errors.append_array(NetworkValidator.validate(net))
	var cfg: SimConfig = scenario.make_config(BASE_CONFIG)
	errors.append_array(cfg.errors)
	var ctrl: SignalController = ControllerLoader.create(controller_kind, net, CONTROLLERS, errors)
	if not errors.is_empty() or ctrl == null:
		return {"ok": false, "errors": errors}
	var sim := TrafficSim.new(net, cfg)
	sim.reset(seed_value)
	ctrl.reset()
	var collector := MetricsCollector.new()
	var steps: int = int(round((duration_s if duration_s > 0.0 else scenario.duration_s) / cfg.time_step_s))
	var t0: int = Time.get_ticks_usec()
	for i: int in steps:
		ctrl.update(sim)
		sim.step()
		collector.sample(sim)
	var wall_s: float = float(Time.get_ticks_usec() - t0) / 1e6
	return {"ok": true, "errors": errors, "metrics": collector.summary(sim), "state_hash": sim.state_hash(),
			"switches": ctrl.switches, "wall_s": wall_s}
