extends SceneTree
## Tests for the linked multi-intersection environment (CorridorEnvironment) and the
## TrafficSim hooks it relies on (exit_events, inject_arrival). Run:
##   godot --headless --path godot --script res://tests/test_corridor.gd

const NETWORK: String = "res://../configs/networks/four_way_intersection.json"
const BASE: String = "res://../configs/simulation/default.json"
const CORRIDOR: String = "res://../configs/rl/corridor3.json"

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if ok:
		print("  PASS  ", what)
	else:
		_failures += 1
		print("  FAIL  ", what)


func _run_steps(c: CorridorEnvironment, n: int, action: int) -> Array[float]:
	var rewards: Array[float] = []
	for k: int in n:
		var actions: Dictionary = {}
		for id: String in c.ids:
			actions[id] = action if (k / 6) % 2 == 0 else 0
		var r: Dictionary = c.step(actions)
		if r.has("error"):
			rewards.append(NAN)
			continue
		for id: String in c.ids:
			rewards.append(float((r["reward"] as Dictionary)[id]))
	return rewards


func _run() -> void:
	print("== METROPO test_corridor ==")
	# -- sim hooks
	var net: RoadNetwork = NetworkLoader.load_file(NETWORK)
	var sc: Scenario = Scenario.load_file("res://../configs/scenarios/light_balanced.json")
	var cfg: SimConfig = sc.make_config(BASE)
	var entry: Dictionary = (cfg.demand["AP_W"] as Dictionary).duplicate()
	entry["left"] = 0.0
	entry["right"] = 0.0
	entry["straight"] = 1.0
	cfg.demand.clear()
	var sim := TrafficSim.new(net, cfg)
	sim.reset(1)
	sim.set_phase("PH_EW_THROUGH")
	for i: int in 3:
		sim.inject_arrival("AP_W", entry)
	_check(sim.pending_arrivals_of("AP_W") == 3 and sim.pending_arrivals() == 3, "injected arrivals are pending")
	for i: int in 1200:
		sim.step()
	_check(sim.spawned == 3 and sim.pending_arrivals() == 0, "injected vehicles enter the network (spawned %d)" % sim.spawned)
	_check(sim.exited == 3 and sim.exit_events.size() == 3, "they leave again and are recorded as exit events (exited %d)" % sim.exited)
	var approaches_ok: bool = true
	for ev: Dictionary in sim.exit_events:
		approaches_ok = approaches_ok and str(ev["approach"]) == "AP_E"
	_check(approaches_ok, "westbound-entering straight vehicles exit through the east approach")
	_check(sim.collisions == 0, "no collisions with injected traffic")

	# -- corridor
	var c: CorridorEnvironment = CorridorEnvironment.create(CORRIDOR)
	_check(c.errors.is_empty() and c.ids.size() == 3 and c.ids[0] == "I0" and c.ids[2] == "I2", "corridor3 builds three intersections I0..I2")
	_check(c.reset(5, "medium_balanced"), "reset works")
	_check(not c.envs[0].dropped_entries.has("AP_W") and c.envs[0].dropped_entries.has("AP_E"), "I0: east approach is link-fed, west is demand-fed")
	_check(c.envs[1].dropped_entries.has("AP_W") and c.envs[1].dropped_entries.has("AP_E"), "I1: both E and W approaches are link-fed")
	_check(c.envs[2].dropped_entries.has("AP_W") and not c.envs[2].dropped_entries.has("AP_E"), "I2: west approach is link-fed, east is demand-fed")
	var r1: Array[float] = _run_steps(c, 120, 1)
	var coll: int = 0
	var spawned_mid: int = c.envs[1].sim.spawned
	for e: RlEnvironment in c.envs:
		coll += e.sim.collisions
	_check(not r1.has(NAN) and coll == 0, "120 decisions (600 s) run without error or collision")
	# I1 has only link-fed east/west traffic plus its own N/S demand: more than N+S alone
	# would give (2 * 300 vph * 600 s = 100 vehicles) once the link traffic arrives.
	_check(spawned_mid > 105, "middle intersection receives link traffic (spawned %d > 105)" % spawned_mid)
	var h1: Array[int] = []
	for e: RlEnvironment in c.envs:
		h1.append(e.sim.state_hash())
	c.reset(5, "medium_balanced")
	var r2: Array[float] = _run_steps(c, 120, 1)
	var same_hash: bool = true
	for k: int in c.envs.size():
		same_hash = same_hash and c.envs[k].sim.state_hash() == h1[k]
	_check(r1 == r2 and same_hash, "same seed gives identical rewards and simulation state")
	var bad: Dictionary = c.step({"I0": 0, "I1": 0})
	_check(bad.has("error"), "missing action for an intersection is rejected")

	# -- one intersection behaves exactly like RlEnvironment
	var one: CorridorEnvironment = CorridorEnvironment.create()
	var single: RlEnvironment = RlEnvironment.create()
	one.reset(7, "heavy_balanced")
	single.reset(7, "heavy_balanced")
	var same: bool = one.ids.size() == 1 and one.ids[0] == "I0"
	for k: int in 40:
		var a: int = (k / 5) % 3
		var ra: Dictionary = one.step({"I0": a})
		var rb: Dictionary = single.step(a)
		same = same and float((ra["reward"] as Dictionary)["I0"]) == float(rb["reward"])
	_check(same, "n = 1 corridor reproduces the single-intersection environment (40 decisions)")

	# -- spill-back
	sim.reset(2)
	sim.set_phase("PH_EW_THROUGH")
	sim.blocked_exits["AP_E"] = true
	for i: int in 3:
		sim.inject_arrival("AP_W", entry)
	for i: int in 1500:
		sim.step()
	_check(sim.exited == 0 and sim.vehicles.size() == 3, "blocked exit holds vehicles on the exit lane (exited %d, on road %d)" % [sim.exited, sim.vehicles.size()])
	var all_stopped: bool = true
	for v: SimVehicle in sim.vehicles:
		all_stopped = all_stopped and v.v < 0.2
	_check(all_stopped and sim.collisions == 0, "they queue up standing, without collisions")
	sim.blocked_exits.erase("AP_E")
	for i: int in 600:
		sim.step()
	_check(sim.exited == 3 and sim.collisions == 0, "they leave once the exit is released")

	var sp: CorridorEnvironment = CorridorEnvironment.create("res://../configs/rl/corridor3_spill.json")
	_check(sp.errors.is_empty() and sp.spillback and not c.spillback, "corridor3_spill enables spill-back, corridor3 does not (Phase 8 unchanged)")
	sp.reset(3, "ew_corridor_heavy")
	var blocked_seen: int = 0
	var spill_coll: int = 0
	var last: Dictionary = {}
	for k: int in 150:
		last = sp.step({"I0": (k / 3) % 2, "I1": (k / 3) % 2, "I2": (k / 3) % 2})
	for id: String in sp.ids:
		blocked_seen += int(float(((last["info"] as Dictionary)[id] as Dictionary)["blocked_exit_s"]))
	for e: RlEnvironment in sp.envs:
		spill_coll += e.sim.collisions
	_check(spill_coll == 0, "750 s of heavy east-west traffic with spill-back: no collisions")
	_check(blocked_seen > 0, "links block under overload and the time is reported (blocked exit-seconds: %d)" % blocked_seen)

	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
