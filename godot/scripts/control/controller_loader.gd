class_name ControllerLoader
extends RefCounted
## Builds a controller from configs/controllers/*.json. Returns null (and fills `errors`)
## for unknown kinds or unreadable files; a controller with `errors` must not be used.

const KINDS: Array[String] = ["fixed_time", "actuated"]


static func create(kind: String, net: RoadNetwork, path: String, errors: Array[String]) -> SignalController:
	var real_path: String = NetworkLoader.resolve_path(path)
	if not FileAccess.file_exists(real_path):
		errors.append("E_CTRL: file not found: %s" % real_path)
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(real_path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		errors.append("E_CTRL: invalid JSON in %s" % real_path)
		return null
	var d: Dictionary = json.data as Dictionary
	if int(d.get("schema_version", 0)) != 1:
		errors.append("E_CTRL: unsupported schema_version")
		return null
	var intergreen: float = float(d.get("intergreen_s", 3.0))
	var section: Variant = d.get(kind, null)
	if not KINDS.has(kind) or typeof(section) != TYPE_DICTIONARY:
		errors.append("E_CTRL: unknown or missing controller '%s'" % kind)
		return null
	var c: SignalController
	if kind == "fixed_time":
		c = FixedTimeController.from_dict(net, section as Dictionary, intergreen)
	else:
		c = ActuatedController.from_dict(net, section as Dictionary, intergreen)
	errors.append_array(c.errors)
	return c if c.errors.is_empty() else null
