class_name CorridorEnvironment
extends RefCounted
## One or more signalised intersections in a row (west to east), each an RlEnvironment
## with its own agent, advanced in lock-step. With n = 1 it is exactly the
## single-intersection environment. With n > 1 the intersections are coupled by
## links: a vehicle leaving I_k through its east exit re-enters I_{k+1} at its west
## approach `link_delay_s` later (and westbound likewise). Approaches fed by a link
## have no demand of their own; every other approach follows the scenario.
## This is a deliberately light model of a road network (ADR-0013): no shared geometry,
## queue spill-back does not propagate upstream, link travel is a fixed delay.
## Config: configs/rl/*.json, optional "corridor": {"intersections": n, "link_delay_s": s}.

const EAST: String = "AP_E"
const WEST: String = "AP_W"

var errors: Array[String] = []
var envs: Array[RlEnvironment] = []
var link_delay_s: float = 25.0
var ids: Array[String] = []

var _in_transit: Array[Dictionary] = []   # {due_s, to (index), approach}


static func create(config_path: String = "res://../configs/rl/default.json") -> CorridorEnvironment:
	var c := CorridorEnvironment.new()
	var real_path: String = NetworkLoader.resolve_path(config_path)
	var n: int = 1
	if FileAccess.file_exists(real_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(real_path))
		if typeof(parsed) == TYPE_DICTIONARY:
			var corr: Dictionary = (parsed as Dictionary).get("corridor", {}) as Dictionary
			n = int(corr.get("intersections", 1))
			c.link_delay_s = float(corr.get("link_delay_s", c.link_delay_s))
	if n < 1 or n > 8 or c.link_delay_s < 0.0:
		c.errors.append("E_CORRIDOR: intersections must be 1..8 and link_delay_s >= 0")
		return c
	for k: int in n:
		var e: RlEnvironment = RlEnvironment.create(config_path)
		c.errors.append_array(e.errors)
		if n > 1:
			e.intersection_id = "I%d" % k
		c.envs.append(e)
		c.ids.append(e.intersection_id)
	return c


func spec() -> Dictionary:
	var d: Dictionary = {}
	for e: RlEnvironment in envs:
		d[e.intersection_id] = e.spec()
	return d


## Seeds are seed_value + k so that intersections get different but reproducible demand.
func reset(seed_value: int, scenario: String = "", baseline: String = "") -> bool:
	_in_transit.clear()
	for k: int in envs.size():
		var drop: Array[String] = []
		if k > 0:
			drop.append(WEST)
		if k < envs.size() - 1:
			drop.append(EAST)
		if not envs[k].reset(seed_value + k, scenario, baseline, drop):
			errors = envs[k].errors
			return false
	return true


func observations() -> Dictionary:
	var d: Dictionary = {}
	for e: RlEnvironment in envs:
		d[e.intersection_id] = e.observation()
	return d


func reset_info() -> Dictionary:
	var d: Dictionary = {}
	for e: RlEnvironment in envs:
		d[e.intersection_id] = e.reset_info()
	return d


## `actions`: intersection id -> phase action. Returns per-id dictionaries
## {"obs", "reward", "info"} plus "truncated"/"terminated", or {"error": text}.
func step(actions: Dictionary) -> Dictionary:
	var before: Array[String] = []
	for e: RlEnvironment in envs:
		if not actions.has(e.intersection_id):
			return {"error": "actions must contain key '%s'" % e.intersection_id}
		var a: int = int(actions[e.intersection_id])
		if e.sim == null or a < 0 or a >= e.spec()["n_actions"]:
			return {"error": "invalid action %d for %s (or step before reset)" % [a, e.intersection_id]}
	for e: RlEnvironment in envs:
		before.append(e.begin_decision(int(actions[e.intersection_id])))
	var n_ticks: int = envs[0].decision_steps()
	for i: int in n_ticks:
		for e: RlEnvironment in envs:
			e.tick()
		_transfer()
	var obs: Dictionary = {}
	var reward: Dictionary = {}
	var info: Dictionary = {}
	var truncated: bool = false
	for k: int in envs.size():
		var r: Dictionary = envs[k].end_decision(before[k])
		if r.has("error"):
			return r
		var id: String = envs[k].intersection_id
		obs[id] = r["obs"]
		reward[id] = r["reward"]
		info[id] = r["info"]
		truncated = truncated or bool(r["truncated"])
	return {"obs": obs, "reward": reward, "info": info, "terminated": false, "truncated": truncated}


func _transfer() -> void:
	var now_s: float = envs[0].sim.time_s
	for k: int in envs.size():
		var sim: TrafficSim = envs[k].sim
		for ev: Dictionary in sim.exit_events:
			if ev["approach"] == EAST and k < envs.size() - 1:
				_in_transit.append({"due_s": now_s + link_delay_s, "to": k + 1, "approach": WEST})
			elif ev["approach"] == WEST and k > 0:
				_in_transit.append({"due_s": now_s + link_delay_s, "to": k - 1, "approach": EAST})
		sim.exit_events.clear()
	var waiting: Array[Dictionary] = []
	for t: Dictionary in _in_transit:
		if float(t["due_s"]) <= now_s + 1e-6:
			var target: RlEnvironment = envs[int(t["to"])]
			if target.dropped_entries.has(t["approach"]):
				target.sim.inject_arrival(str(t["approach"]), target.dropped_entries[t["approach"]] as Dictionary)
		else:
			waiting.append(t)
	_in_transit = waiting
