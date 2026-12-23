extends SceneTree
## Connected city networks (Phase 14, ADR-0016): generated geometry, real roads between
## junctions, routing, spill-back, safety and reproducibility. Headless. Run:
##   godot --headless --path godot --script res://tests/test_city.gd [-- --part=<name>]
## Parts are independent, so the runner starts them side by side.

const CITY_CONFIG: String = "res://../configs/simulation/city.json"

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


func _make(network_id: String, scenario: String, seed_value: int) -> Array:
	var city: CityNetwork = CityNetwork.load_id(network_id)
	var cfg: SimConfig = Scenario.load_file("res://../configs/scenarios/%s.json" % scenario).make_config(CITY_CONFIG)
	cfg.demand = city.expand_demand(cfg.demand)
	var sim: TrafficSim = TrafficSim.for_city(city, cfg)
	sim.reset(seed_value)
	return [city, sim]


func _run() -> void:
	print("== METROPO test_city ==")
	var parts: Dictionary = {
		"networks": func() -> void:
			_test_networks()
			_test_invalid_networks()
			_test_long_vehicle_tail()
			_test_reproducible(),
		"legacy": _test_legacy_equivalence,
		"medium": _test_grid_traffic.bind("actuated", "medium_balanced", 900.0),
		"heavy": _test_grid_traffic.bind("fixed_time", "heavy_balanced", 1200.0),
		"spillback": _test_spillback,
	}
	var only: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			only = arg.substr(7)
	for part: String in parts:
		if only == "" or only == part:
			(parts[part] as Callable).call()
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_networks() -> void:
	var expected: Dictionary = {"single": [1, 4], "corridor3": [3, 8], "grid2x2": [4, 8], "custom": [6, 10]}
	for id: String in expected:
		var city: CityNetwork = CityNetwork.load_id(id)
		_check(city.errors.is_empty(), "%s loads %s" % [id, city.errors])
		if not city.errors.is_empty():
			continue
		_check(city.junctions.size() == expected[id][0] and city.entry_approaches().size() == expected[id][1],
				"%s has %d junctions and %d entry roads" % [id, expected[id][0], expected[id][1]])
		var joined: bool = true
		for c: NetConnection in city.full.connections:
			var from: NetLane = city.full.get_lane(c.from_lane_id)
			var to: NetLane = city.full.get_lane(c.to_lane_id)
			joined = joined and from != null and to != null and c.path.size() > 2 \
					and c.path[0].distance_to(from.end_point()) < 0.01 \
					and c.path[c.path.size() - 1].distance_to(to.start_point()) < 0.01
		_check(joined and city.full.connections.size() == 16 * city.junctions.size(), "%s: every connection joins two lanes end to end" % id)
	var single: CityNetwork = CityNetwork.load_id("single")
	var problems: Array[String] = NetworkValidator.validate(single.junctions[0].network)
	_check(problems.is_empty(), "generated junction passes the Phase 2 validator %s" % [problems])
	var grid: CityNetwork = CityNetwork.load_id("grid2x2")
	var shared: int = 0
	for l: NetLane in grid.full.lanes:
		var used_from: Dictionary = {}
		for c: NetConnection in grid.full.connections:
			if c.to_lane_id == l.id:
				used_from[grid.junction_of[c.id]] = true
		if l.direction == NetLane.DIR_IN and not used_from.is_empty():
			shared += 1
	_check(shared == 16, "grid: 4 roads x 2 directions x 2 lanes are shared by two junctions (%d)" % shared)


## The one-junction engine must still give the exact recorded Phase 4 results.
func _test_legacy_equivalence() -> void:
	var path: String = NetworkLoader.resolve_path("res://../experiments/phase4-baselines/results.json")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var checked: int = 0
	var same: int = 0
	for row: Dictionary in data["episodes"]:
		if int(row["seed"]) != 1:
			continue
		var r: Dictionary = Evaluation.run_episode(str(row["controller"]), Scenario.load_file("res://../configs/scenarios/%s.json" % row["scenario"]), 1)
		checked += 1
		same += int(int(r["state_hash"]) == int(row["state_hash"]))
	_check(checked >= 4 and same == checked, "one-junction runs reproduce the recorded Phase 4 state hashes (%d/%d)" % [same, checked])


func _test_invalid_networks() -> void:
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NetworkLoader.resolve_path(CityNetwork.DIRECTORY + "grid2x2.json")))
	var crooked: Dictionary = base.duplicate(true)
	crooked["junctions"][1]["position"] = [85, -60]
	_check(not CityNetwork.from_dict(crooked).errors.is_empty(), "a link that is not straight is rejected")
	var unlinked: Dictionary = base.duplicate(true)
	unlinked["links"].remove_at(0)
	_check(not CityNetwork.from_dict(unlinked).errors.is_empty(), "a road that runs into another junction is rejected")
	var twin: Dictionary = base.duplicate(true)
	twin["junctions"][1]["id"] = "I0"
	_check(not CityNetwork.from_dict(twin).errors.is_empty(), "duplicate junction ids are rejected")
	_check(not CityNetwork.load_id("does_not_exist").errors.is_empty(), "a missing network file is reported")


func _test_grid_traffic(kind: String, scenario: String, seconds: float) -> void:
	var made: Array = _make("grid2x2", scenario, 7)
	var city: CityNetwork = made[0]
	var sim: TrafficSim = made[1]
	var errors: Array[String] = []
	var ctrls: Array[SignalController] = CityControllers.baseline(kind, city, errors)
	_check(errors.is_empty() and ctrls.size() == 4, "%s: four separate controllers" % kind)
	var hops: Dictionary = {}
	var types: Dictionary = {}
	var phases_differ: bool = false
	var t0: int = Time.get_ticks_msec()
	while sim.time_s < seconds:
		for c: SignalController in ctrls:
			c.update(sim)
		sim.step()
		for v: SimVehicle in sim.vehicles:
			hops[v.id] = v.route.size() / 2
			types[v.type] = true
		phases_differ = phases_differ or sim.junction_signals[0].current_phase_id != sim.junction_signals[3].current_phase_id
	var multi: int = hops.values().filter(func(n: int) -> bool: return n >= 2).size()
	print("    %s/%s: %d exited, %d in the city, %d outside, %.0fx real time" % [kind, scenario, sim.exited,
			sim.vehicles.size(), sim.pending_arrivals(), seconds * 1000.0 / maxf(1.0, Time.get_ticks_msec() - t0)])
	_check(sim.collisions == 0, "%s/%s: no collisions %s" % [kind, scenario, sim.collision_log.slice(0, 3)])
	_check(sim.stop_line_overruns == 0, "no stop line overruns (%d)" % sim.stop_line_overruns)
	_check(sim.exited > 100 and sim.spawned == sim.exited + sim.vehicles.size(), "traffic flows and no vehicle is lost")
	_check(multi > hops.size() / 3, "many vehicles cross several junctions (%d of %d)" % [multi, hops.size()])
	_check(types.size() == sim.config.vehicle_types.size(), "all %d vehicle types appear" % types.size())
	_check(sim.crossed[0] > 0 and sim.crossed[1] > 0 and sim.crossed[2] > 0 and sim.crossed[3] > 0, "every junction serves traffic %s" % [sim.crossed])
	if kind == "actuated":
		_check(phases_differ, "junctions choose their phases independently")


## Hold I1 at red: the road from I0 must fill, I0 must stop feeding it, and the box stays free.
func _test_spillback() -> void:
	var made: Array = _make("grid2x2", "heavy_balanced", 3)
	var city: CityNetwork = made[0]
	var sim: TrafficSim = made[1]
	var errors: Array[String] = []
	var ctrls: Array[SignalController] = CityControllers.baseline("fixed_time", city, errors)
	var link: SimSegment = sim.lane_segment("I1_LN_W_in0")
	var held_back: bool = false
	while sim.time_s < 900.0:
		for c: SignalController in ctrls:
			if c.junction_index != 1:
				c.update(sim)
		sim.step()
		var front: SimVehicle = sim.lane_segment("I0_LN_W_in0").vehicles.back() if not sim.lane_segment("I0_LN_W_in0").vehicles.is_empty() else null
		if front != null and front.v < 0.1 and not front.has_claim and front.route[1].id == "I0_CN_W_in0_straight" \
				and sim.junction_signals[0].is_green(front.route[1].id) and link.vehicles.size() > 12:
			held_back = true
	_check(link.vehicles.size() > 12, "the road to the closed junction fills up (%d vehicles on one lane)" % link.vehicles.size())
	_check(held_back, "a vehicle with green waits at I0 because the road ahead is full (spill-back)")
	var standing_in_box: int = 0
	for v: SimVehicle in sim.vehicles:
		if v.route_index % 2 == 1 and v.v < 0.1:
			standing_in_box += 1
	_check(standing_in_box == 0, "no vehicle stands inside a junction (%d)" % standing_in_box)
	_check(sim.collisions == 0, "no collisions while the network is jammed %s" % [sim.collision_log.slice(0, 3)])


func _test_reproducible() -> void:
	var hashes: Array[int] = []
	for run: int in 3:
		var made: Array = _make("grid2x2", "medium_balanced", 11 if run < 2 else 12)
		var errors: Array[String] = []
		var ctrls: Array[SignalController] = CityControllers.baseline("actuated", made[0], errors)
		var sim: TrafficSim = made[1]
		while sim.time_s < 200.0:
			for c: SignalController in ctrls:
				c.update(sim)
			sim.step()
		hashes.append(sim.state_hash())
	_check(hashes[0] == hashes[1], "same seed, same result")
	_check(hashes[0] != hashes[2], "another seed, another result")


## A bus is longer than the right-turn connection: with its front already on the next road
## its tail still covers the start of the turn. A follower going straight must wait for it.
## (Regression: found as 1 collision in the 594 Phase 15 evaluation episodes.)
func _test_long_vehicle_tail() -> void:
	var made: Array = _make("grid2x2", "light_balanced", 1)
	var sim: TrafficSim = made[1]
	sim._sources.clear()   # no other traffic
	var turn: SimSegment = sim.segment("I0_CN_W_in1_right")
	var through: SimSegment = sim.segment("I0_CN_W_in1_straight")
	var bus: SimVehicle = _place(sim, turn, "bus", 85.0)
	var car: SimVehicle = _place(sim, through, "suv", 70.0)
	sim.set_phase("PH_EW_THROUGH", 0)
	var tail_seen: bool = false
	var car_entered: bool = false
	for i: int in 300:
		if bus.segment() == turn.to_segment:
			bus.s = minf(bus.s, 5.0)   # stuck in a queue with the tail on the connection
			bus.v = 0.0
			tail_seen = true
		sim.step()
		car_entered = car_entered or car.route_index > 0
	_check(tail_seen and bus.s < bus.length_m, "a stopped bus leaves its tail on the right turn")
	_check(not car_entered and car.v < 0.1, "the follower going straight waits behind the tail")
	_check(sim.collisions == 0, "no collision with the tail of a turning bus %s" % [sim.collision_log])


func _place(sim: TrafficSim, conn: SimSegment, type: String, s_front: float) -> SimVehicle:
	var arrival := TrafficSim.Arrival.new()
	arrival.type = type
	arrival.length_m = float(sim.config.vehicle_types[type]["length_m"])
	arrival.route = [sim.segment(conn.connection.from_lane_id), conn, conn.to_segment]
	return sim._create_vehicle(arrival, s_front, 0.0, sim.config.desired_speed_mps, false)
