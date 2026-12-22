class_name CityControllers
extends RefCounted
## Creates one signal controller per junction of a city. Each controller only sees and sets
## its own junction (`junction_index`); nothing is shared between them.
##
## Learned controllers come from a policy set: a folder with one exported actor per
## junction, `policies/<set>/<network id>/<junction id>.json` (see PolicySets).

const TIMING_CONFIG: String = "res://../configs/controllers/default.json"
const RL_CONFIG: String = "res://../configs/rl/default.json"


## `kind`: "fixed_time" or "actuated". Returns [] and fills `errors` on failure.
static func baseline(kind: String, city: CityNetwork, errors: Array[String]) -> Array[SignalController]:
	var out: Array[SignalController] = []
	for j: CityNetwork.Junction in city.junctions:
		var c: SignalController = ControllerLoader.create(kind, j.network, TIMING_CONFIG, errors)
		if c == null:
			return []
		c.junction_index = j.index
		c.reset()
		out.append(c)
	return out


## One trained actor per junction. `files` has one policy file per junction, in order.
static func learned(files: Array[String], city: CityNetwork, errors: Array[String]) -> Array[SignalController]:
	var out: Array[SignalController] = []
	var env: RlEnvironment = RlEnvironment.create(RL_CONFIG)
	errors.append_array(env.errors)
	if files.size() != city.junctions.size():
		errors.append("E_POLICY: %d policy files for %d junctions" % [files.size(), city.junctions.size()])
	if not errors.is_empty():
		return []
	for j: CityNetwork.Junction in city.junctions:
		var policy: PolicyNet = PolicyNet.load_file(files[j.index])
		if not policy.errors.is_empty():
			errors.append_array(policy.errors)
			return []
		var obs := RlObservation.new()
		obs.setup(j.network, env.phase_cycle, env.detector_range_m, env.queue_cap)
		var c := PolicyController.new()
		if not c.attach(j.network, policy, obs, env.min_green_s, env.intergreen_s, env.decision_interval_s):
			errors.append_array(c.errors)
			return []
		c.junction_index = j.index
		c.reset()
		out.append(c)
	return out
