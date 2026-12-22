class_name SessionConfig
extends RefCounted
## One choice of network, controller, traffic density and seed. It alone decides what a
## session loads; the startup screen and the command line only fill it in.

const SIM_CONFIG: String = "res://../configs/simulation/city.json"

var app: AppConfig
var network_id: String
var controller: String
var density: String
var seed_value: int = 1
var time_of_day: int = 0
## Custom density: vehicles per hour on every entry road of a side.
var custom_rates: Dictionary = {"AP_N": 300.0, "AP_E": 300.0, "AP_S": 300.0, "AP_W": 300.0}


static func create(app_config: AppConfig) -> SessionConfig:
	var s := SessionConfig.new()
	s.app = app_config
	s.network_id = str(app_config.defaults.get("network", "single"))
	s.controller = str(app_config.defaults.get("controller", "actuated"))
	s.density = str(app_config.defaults.get("density", "medium"))
	s.seed_value = int(app_config.defaults.get("seed", 1))
	s.time_of_day = int(app_config.defaults.get("time_of_day", 0))
	return s


## Options: --network= --controller= --density= --seed= --time= --rates=N,E,S,W.
## Returns true when at least one of them was given.
func apply_arguments(args: PackedStringArray, errors: Array[String]) -> bool:
	var any: bool = false
	for a: String in args:
		var kv: PackedStringArray = a.split("=", true, 1)
		if kv.size() != 2:
			continue
		any = true
		match kv[0]:
			"--network":
				network_id = kv[1]
			"--controller":
				controller = kv[1]
			"--density":
				density = kv[1]
			"--seed":
				if not kv[1].is_valid_int():
					errors.append("The seed must be a whole number, not '%s'." % kv[1])
				seed_value = int(kv[1])
			"--time":
				time_of_day = int(kv[1])
			"--rates":
				var r: PackedStringArray = kv[1].split(",")
				if r.size() != 4:
					errors.append("--rates needs four numbers: north,east,south,west.")
					continue
				density = "custom"
				for i: int in 4:
					custom_rates[["AP_N", "AP_E", "AP_S", "AP_W"][i]] = float(r[i])
			_:
				any = false
	return any


## Every reason why this session cannot start, in words for the user. Empty = ready.
func problems() -> Array[String]:
	var out: Array[String] = []
	if not CityNetwork.list_ids().has(network_id):
		out.append("There is no network called '%s'. Available: %s." % [network_id, ", ".join(CityNetwork.list_ids())])
	if not app.controllers.has(controller):
		out.append("There is no controller called '%s'. Available: %s." % [controller, ", ".join(app.controllers.keys())])
	if not app.density.has(density):
		out.append("There is no density called '%s'. Available: %s." % [density, ", ".join(app.density.keys())])
	if density == "custom":
		var total: float = 0.0
		for k: String in custom_rates:
			total += float(custom_rates[k])
			if float(custom_rates[k]) < 0.0 or float(custom_rates[k]) > 1500.0:
				out.append("Custom demand must be between 0 and 1500 vehicles per hour per road.")
				break
		if total <= 0.0:
			out.append("Custom demand is zero on every side, so no vehicle would ever arrive.")
	if not out.is_empty():
		return out
	var city: CityNetwork = CityNetwork.load_id(network_id)
	if not city.errors.is_empty():
		out.append("The network file configs/networks/city/%s.json has errors: %s" % [network_id, "; ".join(city.errors)])
		return out
	if app.is_learned(controller):
		var problem: String = policy_problem(city)
		if problem != "":
			out.append(problem)
	return out


## "" when a complete set of trained policies exists for this network.
func policy_problem(city: CityNetwork) -> String:
	var title: String = app.controllers[controller]["title"]
	var entry: Dictionary = app.policy_entry(controller, network_id)
	if entry.is_empty():
		if city.junctions.size() == 1:
			return "%s needs at least two junctions, because its agents learn to cooperate. Choose another network or controller." % title
		return "No %s agents have been trained for this network. Choose another controller, or train them first." % title
	for f: String in app.policy_files(controller, city):
		var policy: PolicyNet = PolicyNet.load_file(f)
		if not policy.errors.is_empty():
			return "The trained %s agents are not on this computer (%s). Create them with:\n%s" % [
					title, f.trim_prefix("res://../"), entry.get("create", "")]
	return ""


## Simulation settings with this session's demand for `city`.
func sim_config(city: CityNetwork) -> SimConfig:
	var cfg: SimConfig = SimConfig.load_file(SIM_CONFIG)
	if density == "custom":
		for side: String in custom_rates:
			(cfg.demand[side] as Dictionary)["rate_vph"] = custom_rates[side]
	else:
		for side: String in cfg.demand:
			(cfg.demand[side] as Dictionary)["rate_vph"] = app.base_rate_vph
	cfg.demand = city.expand_demand(cfg.demand)
	cfg.profile = [Vector2(0.0, 1.0)]
	var profile: Array = (app.density[density] as Dictionary).get("profile", [])
	if not profile.is_empty():
		cfg.profile.clear()
		for p: Array in profile:
			cfg.profile.append(Vector2(p[0], p[1]))
	return cfg


func demand_scale() -> float:
	return float((app.density[density] as Dictionary).get("scale", 1.0))


## One controller per junction; [] with `errors` filled when that is impossible.
func make_controllers(kind: String, city: CityNetwork, errors: Array[String]) -> Array[SignalController]:
	if kind == "manual":
		var out: Array[SignalController] = []
		for j: CityNetwork.Junction in city.junctions:
			var c := ManualController.new()
			c.setup(j.network)
			c.junction_index = j.index
			out.append(c)
		return out
	if app.is_learned(kind):
		var files: Array[String] = app.policy_files(kind, city)
		if files.is_empty():
			errors.append("No trained %s agents for this network." % app.controllers[kind]["title"])
			return []
		return CityControllers.learned(files, city, errors)
	return CityControllers.baseline(kind, city, errors)
