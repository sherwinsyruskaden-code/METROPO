class_name AppConfig
extends RefCounted
## configs/app/app.json: what the startup screen offers and where trained policies live.

const PATH: String = "res://../configs/app/app.json"

var errors: Array[String] = []
var defaults: Dictionary = {}
var density: Dictionary = {}
var controllers: Dictionary = {}
var policies: Dictionary = {}
var camera: Dictionary = {}
var base_rate_vph: float = 300.0


static func load_file(path: String = PATH) -> AppConfig:
	var c := AppConfig.new()
	var json := JSON.new()
	var real: String = NetworkLoader.resolve_path(path)
	if not FileAccess.file_exists(real) or json.parse(FileAccess.get_file_as_string(real)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		c.errors.append("E_APP: cannot read %s" % real)
		return c
	var d: Dictionary = json.data
	if int(d.get("schema_version", 0)) != 1:
		c.errors.append("E_APP: unsupported schema_version")
		return c
	for key: String in ["defaults", "density", "controllers", "policies", "camera"]:
		if typeof(d.get(key)) != TYPE_DICTIONARY:
			c.errors.append("E_APP: '%s' is missing" % key)
			return c
	c.defaults = d["defaults"]
	c.density = d["density"]
	c.controllers = d["controllers"]
	c.policies = d["policies"]
	c.camera = d["camera"]
	c.base_rate_vph = float(d.get("base_rate_vph", 300.0))
	return c


func is_learned(controller: String) -> bool:
	return bool((controllers.get(controller, {}) as Dictionary).get("learned", false))


## Policy entry for a controller on a network, or {} when none has been trained. The entry
## "*" applies to every network without its own.
func policy_entry(controller: String, network_id: String) -> Dictionary:
	var entries: Dictionary = policies.get(controller, {})
	return entries.get(network_id, entries.get("*", {}))


## One policy file per junction, in junction order.
func policy_files(controller: String, city: CityNetwork) -> Array[String]:
	var out: Array[String] = []
	var entry: Dictionary = policy_entry(controller, city.id)
	if entry.has("files"):
		for f: Variant in entry["files"]:
			out.append("res://../" + str(f))
	elif entry.has("shared_file"):
		for j: CityNetwork.Junction in city.junctions:
			out.append("res://../" + str(entry["shared_file"]))
	elif entry.has("dir"):
		for j: CityNetwork.Junction in city.junctions:
			out.append("res://../%s/%s.json" % [entry["dir"], j.id])
	return out
