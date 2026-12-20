class_name NetworkLoader
extends RefCounted
## Reads the JSON network format (docs/architecture/ROAD_NETWORK.md) into a
## RoadNetwork. Reading never throws: anything malformed becomes an "E_PARSE"
## entry in `parse_errors`, which NetworkValidator reports with the other errors.

const SUPPORTED_SCHEMA_VERSION: int = 1


## Accepts res://, user:// or plain filesystem paths. "res://../x" is allowed so
## the shared data in the repository's configs/ folder can be read.
static func resolve_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path).simplify_path()
	return path


static func load_file(path: String) -> RoadNetwork:
	var real_path: String = resolve_path(path)
	if not FileAccess.file_exists(real_path):
		var missing := RoadNetwork.new()
		missing.parse_errors.append("E_PARSE: file not found: %s" % real_path)
		return missing
	return from_json_text(FileAccess.get_file_as_string(real_path))


static func from_json_text(text: String) -> RoadNetwork:
	var json := JSON.new()
	if json.parse(text) != OK:
		var bad := RoadNetwork.new()
		bad.parse_errors.append("E_PARSE: invalid JSON (line %d): %s" % [json.get_error_line(), json.get_error_message()])
		return bad
	if typeof(json.data) != TYPE_DICTIONARY:
		var wrong := RoadNetwork.new()
		wrong.parse_errors.append("E_PARSE: top level must be an object")
		return wrong
	return from_dict(json.data as Dictionary)


static func from_dict(d: Dictionary) -> RoadNetwork:
	var net := RoadNetwork.new()
	var errs: Array[String] = net.parse_errors
	net.id = _str(d, "id", "network", errs)
	net.schema_version = int(_num(d, "schema_version", "network", errs))

	for item: Variant in _list(d, "approaches", errs):
		var o: Dictionary = _obj(item, "approach", errs)
		var a := NetApproach.new()
		a.id = _str(o, "id", "approach", errs)
		a.name = _str(o, "name", "approach " + a.id, errs)
		a.outward_dir = _vec2(o.get("outward_dir"), "approach %s outward_dir" % a.id, errs)
		net.approaches.append(a)

	for item: Variant in _list(d, "lanes", errs):
		var o: Dictionary = _obj(item, "lane", errs)
		var l := NetLane.new()
		l.id = _str(o, "id", "lane", errs)
		var ctx: String = "lane " + l.id
		l.approach_id = _str(o, "approach", ctx, errs)
		l.direction = _str(o, "direction", ctx, errs)
		l.index = int(_num(o, "index", ctx, errs))
		l.width_m = _num(o, "width_m", ctx, errs)
		l.length_m = _num(o, "length_m", ctx, errs)
		var raw_points: Variant = o.get("points")
		if typeof(raw_points) != TYPE_ARRAY:
			errs.append("E_PARSE: %s: 'points' must be an array" % ctx)
		else:
			for p: Variant in raw_points as Array:
				l.points.append(_vec2(p, ctx + " point", errs))
		net.lanes.append(l)

	for item: Variant in _list(d, "connections", errs):
		var o: Dictionary = _obj(item, "connection", errs)
		var c := NetConnection.new()
		c.id = _str(o, "id", "connection", errs)
		var ctx: String = "connection " + c.id
		c.from_lane_id = _str(o, "from_lane", ctx, errs)
		c.to_lane_id = _str(o, "to_lane", ctx, errs)
		c.movement = _str(o, "movement", ctx, errs)
		net.connections.append(c)

	for item: Variant in _list(d, "signal_groups", errs):
		var o: Dictionary = _obj(item, "signal group", errs)
		var g := NetSignalGroup.new()
		g.id = _str(o, "id", "signal group", errs)
		g.connection_ids = _str_list(o, "connections", "signal group " + g.id, errs)
		net.signal_groups.append(g)

	for item: Variant in _list(d, "signal_phases", errs):
		var o: Dictionary = _obj(item, "signal phase", errs)
		var p := NetSignalPhase.new()
		p.id = _str(o, "id", "signal phase", errs)
		p.name = _str(o, "name", "signal phase " + p.id, errs)
		p.green_group_ids = _str_list(o, "green_groups", "signal phase " + p.id, errs)
		net.signal_phases.append(p)

	net.finalize()
	return net


static func _str(d: Dictionary, key: String, ctx: String, errs: Array[String]) -> String:
	var v: Variant = d.get(key)
	if typeof(v) != TYPE_STRING:
		errs.append("E_PARSE: %s: '%s' must be a string" % [ctx, key])
		return ""
	return v as String


static func _num(d: Dictionary, key: String, ctx: String, errs: Array[String]) -> float:
	var v: Variant = d.get(key)
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		errs.append("E_PARSE: %s: '%s' must be a number" % [ctx, key])
		return 0.0
	return float(v)


static func _list(d: Dictionary, key: String, errs: Array[String]) -> Array:
	var v: Variant = d.get(key)
	if typeof(v) != TYPE_ARRAY:
		errs.append("E_PARSE: network: '%s' must be an array" % key)
		return []
	return v as Array


static func _obj(item: Variant, ctx: String, errs: Array[String]) -> Dictionary:
	if typeof(item) != TYPE_DICTIONARY:
		errs.append("E_PARSE: %s entry must be an object" % ctx)
		return {}
	return item as Dictionary


static func _str_list(d: Dictionary, key: String, ctx: String, errs: Array[String]) -> Array[String]:
	var out: Array[String] = []
	var v: Variant = d.get(key)
	if typeof(v) != TYPE_ARRAY:
		errs.append("E_PARSE: %s: '%s' must be an array of strings" % [ctx, key])
		return out
	for s: Variant in v as Array:
		if typeof(s) != TYPE_STRING:
			errs.append("E_PARSE: %s: '%s' must contain only strings" % [ctx, key])
		else:
			out.append(s as String)
	return out


static func _vec2(v: Variant, ctx: String, errs: Array[String]) -> Vector2:
	if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2:
		errs.append("E_PARSE: %s must be [x, z]" % ctx)
		return Vector2.ZERO
	var arr: Array = v as Array
	for n: Variant in arr:
		if typeof(n) != TYPE_FLOAT and typeof(n) != TYPE_INT:
			errs.append("E_PARSE: %s must contain numbers" % ctx)
			return Vector2.ZERO
	return Vector2(float(arr[0]), float(arr[1]))
