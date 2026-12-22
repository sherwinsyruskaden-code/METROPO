class_name SimConfig
extends RefCounted
## Simulation parameters read from configs/simulation/*.json (SI units).
## Reading never throws: problems are collected in `errors` ("E_SIMCFG: ...").

var errors: Array[String] = []
var time_step_s: float = 0.1
var seed_value: int = 1

var vehicle_length_m: float = 4.5
var vehicle_width_m: float = 1.8
var min_gap_m: float = 2.0
var max_accel_mps2: float = 2.0
var comfort_decel_mps2: float = 3.0
var max_decel_mps2: float = 9.0
var time_headway_s: float = 1.5
var desired_speed_mps: float = 13.9
var desired_speed_variation: float = 0.1

var limit_lane_mps: float = 13.9
var limit_straight_mps: float = 11.0
var limit_left_mps: float = 6.0
var limit_right_mps: float = 5.0

var stop_line_offset_m: float = 5.0
var spawn_gap_m: float = 6.0

## Optional vehicle types: name -> {share, length_m, width_m, max_accel_mps2,
## comfort_decel_mps2, speed_factor}. Empty = every vehicle uses the values above.
var vehicle_types: Dictionary = {}

## approach id -> {"rate_vph": float, "straight": float, "left": float, "right": float}
var demand: Dictionary = {}
## Piecewise-constant demand multiplier: Array of Vector2(time_s, multiplier), sorted by time.
var profile: Array[Vector2] = []


static func load_file(path: String) -> SimConfig:
	var cfg := SimConfig.new()
	var real_path: String = NetworkLoader.resolve_path(path)
	if not FileAccess.file_exists(real_path):
		cfg.errors.append("E_SIMCFG: file not found: %s" % real_path)
		return cfg
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(real_path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		cfg.errors.append("E_SIMCFG: invalid JSON in %s" % real_path)
		return cfg
	return from_dict(json.data as Dictionary)


static func from_dict(d: Dictionary) -> SimConfig:
	var c := SimConfig.new()
	if int(d.get("schema_version", 0)) != 1:
		c.errors.append("E_SIMCFG: unsupported schema_version")
	c.time_step_s = c._num(d, "time_step_s", c.time_step_s)
	c.seed_value = int(c._num(d, "seed", float(c.seed_value)))
	var v: Dictionary = c._dict(d, "vehicle")
	c.vehicle_length_m = c._num(v, "length_m", c.vehicle_length_m)
	c.vehicle_width_m = c._num(v, "width_m", c.vehicle_width_m)
	c.min_gap_m = c._num(v, "min_gap_m", c.min_gap_m)
	c.max_accel_mps2 = c._num(v, "max_accel_mps2", c.max_accel_mps2)
	c.comfort_decel_mps2 = c._num(v, "comfort_decel_mps2", c.comfort_decel_mps2)
	c.max_decel_mps2 = c._num(v, "max_decel_mps2", c.max_decel_mps2)
	c.time_headway_s = c._num(v, "time_headway_s", c.time_headway_s)
	c.desired_speed_mps = c._num(v, "desired_speed_mps", c.desired_speed_mps)
	c.desired_speed_variation = c._num(v, "desired_speed_variation", c.desired_speed_variation)
	var lim: Dictionary = c._dict(d, "speed_limits_mps")
	c.limit_lane_mps = c._num(lim, "lane", c.limit_lane_mps)
	c.limit_straight_mps = c._num(lim, "straight", c.limit_straight_mps)
	c.limit_left_mps = c._num(lim, "left", c.limit_left_mps)
	c.limit_right_mps = c._num(lim, "right", c.limit_right_mps)
	c.stop_line_offset_m = c._num(d, "stop_line_offset_m", c.stop_line_offset_m)
	c.spawn_gap_m = c._num(d, "spawn_gap_m", c.spawn_gap_m)

	c._read_vehicle_types(c._dict(d, "vehicle_types"))

	var dem: Dictionary = c._dict(d, "demand")
	var approaches: Dictionary = c._dict(dem, "approaches")
	for ap_id: Variant in approaches:
		var a: Dictionary = c._dict(approaches, str(ap_id))
		var split: Dictionary = c._dict(a, "turn_split")
		var entry: Dictionary = {
			"rate_vph": c._num(a, "rate_vph", 0.0),
			"straight": c._num(split, "straight", 0.0),
			"left": c._num(split, "left", 0.0),
			"right": c._num(split, "right", 0.0),
		}
		var total: float = float(entry["straight"]) + float(entry["left"]) + float(entry["right"])
		if float(entry["rate_vph"]) < 0.0 or absf(total - 1.0) > 0.001:
			c.errors.append("E_SIMCFG: demand for %s needs rate_vph >= 0 and turn_split summing to 1" % ap_id)
		c.demand[str(ap_id)] = entry
	var prof: Variant = dem.get("profile", [[0, 1.0]])
	if typeof(prof) == TYPE_ARRAY:
		for p: Variant in prof as Array:
			if typeof(p) == TYPE_ARRAY and (p as Array).size() == 2:
				c.profile.append(Vector2(float((p as Array)[0]), float((p as Array)[1])))
			else:
				c.errors.append("E_SIMCFG: demand profile entries must be [time_s, multiplier]")
	if c.profile.is_empty():
		c.profile.append(Vector2(0.0, 1.0))
	c._validate_ranges()
	return c


func _read_vehicle_types(raw: Dictionary) -> void:
	for type_name: Variant in raw:
		var o: Dictionary = _dict(raw, str(type_name))
		var t: Dictionary = {
			"share": _num(o, "share", 1.0), "length_m": _num(o, "length_m", vehicle_length_m),
			"width_m": _num(o, "width_m", vehicle_width_m),
			"max_accel_mps2": _num(o, "max_accel_mps2", max_accel_mps2),
			"comfort_decel_mps2": _num(o, "comfort_decel_mps2", comfort_decel_mps2),
			"speed_factor": _num(o, "speed_factor", 1.0),
		}
		for key: String in t:
			if float(t[key]) <= 0.0:
				errors.append("E_SIMCFG: vehicle type '%s': %s must be > 0" % [type_name, key])
		vehicle_types[str(type_name)] = t


## Demand multiplier at simulation time `t_s` (piecewise constant).
func demand_multiplier(t_s: float) -> float:
	var m: float = profile[0].y
	for p: Vector2 in profile:
		if p.x <= t_s:
			m = p.y
	return m


func max_demand_multiplier() -> float:
	var m: float = 0.0
	for p: Vector2 in profile:
		m = maxf(m, p.y)
	return m


func _validate_ranges() -> void:
	var positives: Dictionary = {
		"time_step_s": time_step_s, "length_m": vehicle_length_m, "width_m": vehicle_width_m,
		"max_accel_mps2": max_accel_mps2, "comfort_decel_mps2": comfort_decel_mps2,
		"max_decel_mps2": max_decel_mps2, "desired_speed_mps": desired_speed_mps,
		"limit_lane": limit_lane_mps, "limit_straight": limit_straight_mps,
		"limit_left": limit_left_mps, "limit_right": limit_right_mps,
	}
	for k: String in positives:
		if float(positives[k]) <= 0.0:
			errors.append("E_SIMCFG: %s must be > 0" % k)
	if time_step_s > 0.5:
		errors.append("E_SIMCFG: time_step_s above 0.5 s is too coarse for stable car following")
	if max_decel_mps2 < comfort_decel_mps2:
		errors.append("E_SIMCFG: max_decel_mps2 must be >= comfort_decel_mps2")
	if min_gap_m < 0.0 or time_headway_s < 0.0 or spawn_gap_m < 0.0 or stop_line_offset_m < 0.0:
		errors.append("E_SIMCFG: gaps, headway and offsets must be >= 0")
	if desired_speed_variation < 0.0 or desired_speed_variation >= 1.0:
		errors.append("E_SIMCFG: desired_speed_variation must be in [0, 1)")


func _num(d: Dictionary, key: String, default_value: float) -> float:
	if not d.has(key):
		return default_value
	var v: Variant = d[key]
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		errors.append("E_SIMCFG: '%s' must be a number" % key)
		return default_value
	return float(v)


func _dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, {})
	if typeof(v) != TYPE_DICTIONARY:
		errors.append("E_SIMCFG: '%s' must be an object" % key)
		return {}
	return v as Dictionary
