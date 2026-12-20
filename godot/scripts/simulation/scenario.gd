class_name Scenario
extends RefCounted
## An evaluation scenario: a named demand pattern and duration, applied on top of the
## base simulation config. File format: configs/scenarios/*.json (schema_version 1).

var errors: Array[String] = []
var name: String = ""
var description: String = ""
var duration_s: float = 1800.0
var demand: Dictionary = {}   # same shape as the "demand" block of simulation configs


static func load_file(path: String) -> Scenario:
	var s := Scenario.new()
	var real_path: String = NetworkLoader.resolve_path(path)
	if not FileAccess.file_exists(real_path):
		s.errors.append("E_SCEN: file not found: %s" % real_path)
		return s
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(real_path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		s.errors.append("E_SCEN: invalid JSON in %s" % real_path)
		return s
	var d: Dictionary = json.data as Dictionary
	if int(d.get("schema_version", 0)) != 1:
		s.errors.append("E_SCEN: unsupported schema_version")
	s.name = str(d.get("name", ""))
	s.description = str(d.get("description", ""))
	s.duration_s = float(d.get("duration_s", s.duration_s))
	if s.name == "" or s.duration_s <= 0.0 or typeof(d.get("demand", null)) != TYPE_DICTIONARY:
		s.errors.append("E_SCEN: needs name, duration_s > 0 and a demand object")
	else:
		s.demand = d["demand"] as Dictionary
	return s


## Simulation config = the base file with this scenario's demand swapped in.
func make_config(base_path: String) -> SimConfig:
	var real_path: String = NetworkLoader.resolve_path(base_path)
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(real_path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		var bad := SimConfig.new()
		bad.errors.append("E_SIMCFG: cannot read base config %s" % real_path)
		return bad
	var base: Dictionary = json.data as Dictionary
	base["demand"] = demand
	return SimConfig.from_dict(base)
