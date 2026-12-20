extends SceneTree
## Phase 2 tests for the road-network model, loader, validator and conflict rules.
## Pure data tests: no scene, no rendering. Run:
##   godot --headless --path godot --script res://tests/test_network_model.gd
## Exits 0 if all pass. Invalid-network cases are made by mutating the valid fixture.

const FIXTURE: String = "res://tests/fixtures/four_way_basic.json"

var _failures: int = 0
var _checks: int = 0
var _fixture: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if ok:
		print("  PASS  ", what)
	else:
		_failures += 1
		print("  FAIL  ", what)


func _fresh() -> Dictionary:
	return _fixture.duplicate(true)


func _by_id(items: Array, id: String) -> Dictionary:
	for it: Variant in items:
		if (it as Dictionary).get("id") == id:
			return it as Dictionary
	push_error("test bug: no item " + id)
	return {}


func _errors_of(d: Dictionary) -> Array[String]:
	return NetworkValidator.validate(NetworkLoader.from_dict(d))


func _has_code(errs: Array[String], code: String) -> bool:
	for e: String in errs:
		if e.begins_with(code + ":"):
			return true
	return false


func _run() -> void:
	print("== METROPO test_network_model ==")
	var json := JSON.new()
	var text: String = FileAccess.get_file_as_string(NetworkLoader.resolve_path(FIXTURE))
	_check(json.parse(text) == OK, "fixture file is valid JSON")
	_fixture = json.data as Dictionary

	_test_valid_fixture()
	_test_geometry_and_conflicts()
	_test_invalid_cases()
	_test_parse_failures()
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_valid_fixture() -> void:
	var net: RoadNetwork = NetworkLoader.from_dict(_fresh())
	var errs: Array[String] = NetworkValidator.validate(net)
	_check(errs.is_empty(), "fixture validates with no errors %s" % [errs])
	_check(net.approaches.size() == 4 and net.lanes.size() == 16, "4 approaches, 16 lanes")
	_check(net.connections.size() == 16 and net.signal_groups.size() == 8 and net.signal_phases.size() == 6, "16 connections, 8 groups, 6 phases")
	var ids: Dictionary = {}
	for l: NetLane in net.lanes:
		ids[l.id] = true
	_check(ids.size() == 16, "lane ids are unique")
	var east_in: Array[NetLane] = net.lanes_of("AP_E", NetLane.DIR_IN)
	_check(east_in.size() == 2 and east_in[0].index == 0 and east_in[1].index == 1, "lanes_of returns lanes ordered by index")
	_check(east_in[0].points[0].is_equal_approx(Vector2(67.0, -1.75)) and east_in[0].end_point().is_equal_approx(Vector2(7.0, -1.75)),
			"East inner in-lane runs (67,-1.75) -> (7,-1.75): right-hand traffic puts it on -Z")
	var north_in: NetLane = net.get_lane("LN_N_in0")
	_check(north_in.start_point().y < north_in.end_point().y, "North in-lane travels towards +Z (south), i.e. into the junction")
	_check(is_equal_approx(NetGeometry.polyline_length(north_in.points), north_in.length_m), "declared lane length equals geometry length")
	_check(net.get_connection("CN_N_in0_left").movement == "left" and net.get_connection("CN_N_in0_left").to_lane_id == "LN_E_out0", "North inner lane left turn goes to East out lane 0")


func _test_geometry_and_conflicts() -> void:
	var net: RoadNetwork = NetworkLoader.from_dict(_fresh())
	var straight: NetConnection = net.get_connection("CN_N_in0_straight")
	_check(straight.path.size() == NetGeometry.BEZIER_SAMPLES + 1, "connection path has %d samples" % (NetGeometry.BEZIER_SAMPLES + 1))
	_check(is_equal_approx(straight.path_length_m(), 14.0), "straight movement across the junction is 14 m")
	var left: NetConnection = net.get_connection("CN_N_in0_left")
	var right: NetConnection = net.get_connection("CN_N_in1_right")
	_check(left.path_length_m() > 14.0 * 0.9 and right.path_length_m() < left.path_length_m(), "left turn is longer than right turn")
	_check(left.path[0].is_equal_approx(net.get_lane("LN_N_in0").end_point()) and left.path[left.path.size() - 1].is_equal_approx(net.get_lane("LN_E_out0").start_point()),
			"connection path joins the end of the in-lane to the start of the out-lane")
	_check(NetGeometry.signed_turn_deg(Vector2(0, 1), Vector2(1, 0)) < 0.0, "southbound -> eastbound is a left turn (negative angle)")
	var c := func(id: String) -> NetConnection: return net.get_connection(id)
	_check(NetConflicts.reason(c.call("CN_N_in0_left"), c.call("CN_S_in0_straight")) == "cross", "left turn crosses the opposing through movement")
	_check(NetConflicts.reason(c.call("CN_N_in0_straight"), c.call("CN_E_in0_straight")) == "cross", "perpendicular through movements cross")
	_check(NetConflicts.reason(c.call("CN_N_in1_right"), c.call("CN_E_in1_straight")) == "merge", "right turn and through movement merge into the same out lane")
	_check(NetConflicts.reason(c.call("CN_N_in0_straight"), c.call("CN_S_in0_straight")) == "", "opposing through movements do not conflict")
	_check(NetConflicts.reason(c.call("CN_N_in0_left"), c.call("CN_N_in0_straight")) == "", "movements diverging from one lane do not conflict")
	_check(NetConflicts.reason(c.call("CN_N_in0_left"), c.call("CN_S_in0_left")) == "near", "opposing left turns conflict: their paths pass closer than a vehicle width")
	_check(NetConflicts.reason(c.call("CN_N_in0_left"), c.call("CN_N_in1_straight")) == "", "a left turn and the adjacent same-approach through lane do not conflict")
	_check(NetConflicts.reason(c.call("CN_N_in0_left"), c.call("CN_N_in0_left")) == "", "a movement does not conflict with itself")


func _test_invalid_cases() -> void:
	# [description, expected error code, mutation]
	var cases: Array = [
		["duplicate lane id", "E_DUP_ID", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in1")["id"] = "LN_N_in0"],
		["duplicate approach id", "E_DUP_ID", func(d: Dictionary) -> void: _by_id(d["approaches"], "AP_E")["id"] = "AP_N"],
		["duplicate connection id", "E_DUP_ID", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in1_right")["id"] = "CN_N_in0_left"],
		["id with illegal characters", "E_BAD_ID", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in0")["id"] = "lane 1!"],
		["lane references unknown approach", "E_LANE_APPROACH", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in0")["approach"] = "AP_X"],
		["invalid lane direction", "E_LANE_DIRECTION", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in0")["direction"] = "sideways"],
		["lane too wide", "E_LANE_DIM", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in0")["width_m"] = 9.0],
		["lane length not positive", "E_LANE_DIM", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in0")["length_m"] = 0.0],
		["declared length differs from geometry", "E_LANE_GEOM", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in0")["length_m"] = 50.0],
		["lane with a single point", "E_LANE_GEOM", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in0")["points"] = [[0, 0]]],
		["two lanes with the same index", "E_LANE_INDEX", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in1")["index"] = 0],
		["lane not parallel to its approach", "E_LANE_ALIGN", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in0")["points"] = [[-1.75, -67.0], [10.0, -7.0]]],
		["in-lane flowing away from junction", "E_LANE_FLOW", func(d: Dictionary) -> void: _by_id(d["lanes"], "LN_N_in0")["points"] = [[-1.75, -7.0], [-1.75, -67.0]]],
		["approach direction not a unit vector", "E_APPROACH_DIR", func(d: Dictionary) -> void: _by_id(d["approaches"], "AP_N")["outward_dir"] = [0, -3]],
		["connection from unknown lane", "E_CONN_LANE", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in0_left")["from_lane"] = "LN_NOPE"],
		["connection to unknown lane", "E_CONN_LANE", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in0_left")["to_lane"] = "LN_NOPE"],
		["connection starts on an out lane", "E_CONN_FROM_DIR", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in0_left")["from_lane"] = "LN_N_out0"],
		["connection ends on an in lane", "E_CONN_TO_DIR", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in0_left")["to_lane"] = "LN_E_in0"],
		["connection returns to own approach (U-turn)", "E_CONN_SAME_APPROACH", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in0_left")["to_lane"] = "LN_N_out0"],
		["unsupported movement type", "E_MOVEMENT_TYPE", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in0_left")["movement"] = "uturn"],
		["straight declared as left", "E_CONN_MOVEMENT", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in0_straight")["movement"] = "left"],
		["left declared as right", "E_CONN_MOVEMENT", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in0_left")["movement"] = "right"],
		["duplicate lane pair", "E_CONN_DUP", func(d: Dictionary) -> void: _by_id(d["connections"], "CN_N_in1_right")["to_lane"] = "LN_S_out1"],
		["in lane without connection", "E_LANE_DEAD_END", func(d: Dictionary) -> void: d["lanes"].append({"id": "LN_N_in2", "approach": "AP_N", "direction": "in", "index": 2, "width_m": 3.5, "length_m": 60.0, "points": [[-8.75, -67.0], [-8.75, -7.0]]})],
		["out lane without incoming connection", "E_LANE_UNREACHABLE", func(d: Dictionary) -> void: d["lanes"].append({"id": "LN_N_out2", "approach": "AP_N", "direction": "out", "index": 2, "width_m": 3.5, "length_m": 60.0, "points": [[8.75, -7.0], [8.75, -67.0]]})],
		["group references unknown connection", "E_GROUP_CONN", func(d: Dictionary) -> void: _by_id(d["signal_groups"], "SG_N_left")["connections"] = ["CN_NOPE"]],
		["empty signal group", "E_GROUP_EMPTY", func(d: Dictionary) -> void: _by_id(d["signal_groups"], "SG_N_left")["connections"] = []],
		["connection in two groups", "E_CONN_MULTI_GROUP", func(d: Dictionary) -> void: _by_id(d["signal_groups"], "SG_N_left")["connections"] = ["CN_N_in0_left", "CN_N_in0_straight"]],
		["connection in no group", "E_CONN_NO_GROUP", func(d: Dictionary) -> void: _by_id(d["signal_groups"], "SG_N_thru")["connections"] = ["CN_N_in0_straight", "CN_N_in1_straight"]],
		["no phases", "E_NO_PHASES", func(d: Dictionary) -> void: d["signal_phases"] = []],
		["empty phase", "E_PHASE_EMPTY", func(d: Dictionary) -> void: _by_id(d["signal_phases"], "PH_N_PROTECTED")["green_groups"] = []],
		["phase references unknown group", "E_PHASE_GROUP", func(d: Dictionary) -> void: _by_id(d["signal_phases"], "PH_N_PROTECTED")["green_groups"] = ["SG_NOPE"]],
		["phase lists a group twice", "E_PHASE_DUP_GROUP", func(d: Dictionary) -> void: _by_id(d["signal_phases"], "PH_N_PROTECTED")["green_groups"] = ["SG_N_left", "SG_N_left", "SG_N_thru"]],
		["group never green", "E_GROUP_NEVER_GREEN", func(d: Dictionary) -> void: _by_id(d["signal_phases"], "PH_W_PROTECTED")["green_groups"] = ["SG_W_thru"]],
		["phase with crossing movements (left vs opposing through)", "E_PHASE_CONFLICT", func(d: Dictionary) -> void: _by_id(d["signal_phases"], "PH_N_PROTECTED")["green_groups"] = ["SG_N_left", "SG_S_thru"]],
		["phase with opposing left turns (near conflict)", "E_PHASE_CONFLICT", func(d: Dictionary) -> void: _by_id(d["signal_phases"], "PH_N_PROTECTED")["green_groups"] = ["SG_N_left", "SG_S_left"]],
		["phase with crossing movements (perpendicular through)", "E_PHASE_CONFLICT", func(d: Dictionary) -> void: _by_id(d["signal_phases"], "PH_NS_THROUGH")["green_groups"] = ["SG_N_thru", "SG_E_thru"]],
		["unsupported schema version", "E_SCHEMA_VERSION", func(d: Dictionary) -> void: d["schema_version"] = 99],
	]
	for case: Array in cases:
		var d: Dictionary = _fresh()
		(case[2] as Callable).call(d)
		var errs: Array[String] = _errors_of(d)
		_check(_has_code(errs, case[1] as String), "rejects: %s -> %s" % [case[0], case[1]])


func _test_parse_failures() -> void:
	var bad_json: RoadNetwork = NetworkLoader.from_json_text("{ not json")
	_check(_has_code(NetworkValidator.validate(bad_json), "E_PARSE"), "rejects malformed JSON")
	var not_object: RoadNetwork = NetworkLoader.from_json_text("[1, 2]")
	_check(_has_code(NetworkValidator.validate(not_object), "E_PARSE"), "rejects a non-object top level")
	var missing: RoadNetwork = NetworkLoader.load_file("res://tests/fixtures/does_not_exist.json")
	_check(_has_code(NetworkValidator.validate(missing), "E_PARSE"), "rejects a missing file")
	var d: Dictionary = _fresh()
	_by_id(d["lanes"], "LN_N_in0").erase("width_m")
	_check(_has_code(_errors_of(d), "E_PARSE"), "rejects a lane with a missing field")
	d = _fresh()
	_by_id(d["lanes"], "LN_N_in0")["width_m"] = "wide"
	_check(_has_code(_errors_of(d), "E_PARSE"), "rejects a lane with a wrongly typed field")
	d = _fresh()
	d.erase("signal_phases")
	_check(_has_code(_errors_of(d), "E_PARSE"), "rejects a network with no signal_phases section")
