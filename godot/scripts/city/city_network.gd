class_name CityNetwork
extends RefCounted
## One or more signalised four-arm junctions joined by real roads (ADR-0016).
##
## Reads a short description (configs/networks/city/*.json: junction positions + links) and
## generates every lane, connection and signal group. A road between two junctions is ONE
## lane object per lane: it leaves junction A and is the approach lane of junction B, so
## queues on it are physical and shared.
##
## `full` holds the lanes and connections of the whole city (used by TrafficSim).
## `junctions[k].network` is the view of one junction (its approaches, lanes, signal groups
## and phases), which controllers and observations use exactly like a stand-alone network.
## Phase ids are the same at every junction; all other ids carry the junction id as prefix.

const DIRECTORY: String = "res://../configs/networks/city/"
const LANES_PER_DIRECTION: int = 2
const MIN_LINK_M: float = 60.0
const MAX_JUNCTIONS: int = 16
const SIDES: Array[String] = ["N", "E", "S", "W"]
const SIDE_NAMES: Dictionary = {"N": "North", "E": "East", "S": "South", "W": "West"}
const OUTWARD: Dictionary = {
	"N": Vector2(0, -1), "E": Vector2(1, 0), "S": Vector2(0, 1), "W": Vector2(-1, 0)}
const OPPOSITE: Dictionary = {"N": "S", "S": "N", "E": "W", "W": "E"}


class Junction:
	extends RefCounted
	var id: String = ""
	var index: int = 0
	var position: Vector2 = Vector2.ZERO
	## View of this junction only; passed to controllers and observations.
	var network: RoadNetwork
	## side ("N"...) -> neighbouring junction index; missing = the road leaves the city.
	var neighbours: Dictionary = {}


var errors: Array[String] = []
var id: String = ""
var title: String = ""
var description: String = ""
var lane_width_m: float = 3.5
## Distance from a junction centre to where its lanes end.
var junction_half_m: float = 12.0
## Length of the roads that enter or leave the city.
var arm_length_m: float = 90.0
var full: RoadNetwork
var junctions: Array[Junction] = []
## Junction index of every connection and of every "in" lane (the junction it leads to).
var junction_of: Dictionary = {}


static func list_ids() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(NetworkLoader.resolve_path(DIRECTORY))
	if dir != null:
		for f: String in dir.get_files():
			if f.ends_with(".json"):
				out.append(f.trim_suffix(".json"))
	out.sort()
	return out


static func load_id(network_id: String) -> CityNetwork:
	return load_file(DIRECTORY + network_id.get_file().get_basename() + ".json")


static func load_file(path: String) -> CityNetwork:
	var real_path: String = NetworkLoader.resolve_path(path)
	var json := JSON.new()
	if not FileAccess.file_exists(real_path):
		return _failed("E_CITY: file not found: %s" % real_path)
	if json.parse(FileAccess.get_file_as_string(real_path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return _failed("E_CITY: invalid JSON in %s (line %d)" % [real_path, json.get_error_line()])
	return from_dict(json.data as Dictionary)


static func _failed(message: String) -> CityNetwork:
	var c := CityNetwork.new()
	c.errors.append(message)
	return c


static func from_dict(d: Dictionary) -> CityNetwork:
	var c := CityNetwork.new()
	if int(d.get("schema_version", 0)) != 1:
		return _failed("E_CITY: unsupported schema_version")
	c.id = str(d.get("id", ""))
	c.title = str(d.get("title", c.id))
	c.description = str(d.get("description", ""))
	c.lane_width_m = float(d.get("lane_width_m", c.lane_width_m))
	c.junction_half_m = float(d.get("junction_half_m", c.junction_half_m))
	c.arm_length_m = float(d.get("arm_length_m", c.arm_length_m))
	c._read_junctions(d)
	if c.errors.is_empty():
		c._read_links(d)
	if c.errors.is_empty():
		c._build()
	return c


func junction_networks() -> Array[RoadNetwork]:
	var out: Array[RoadNetwork] = []
	for j: Junction in junctions:
		out.append(j.network)
	return out


## Ids of approaches where vehicles enter the city.
func entry_approaches() -> Array[String]:
	var out: Array[String] = []
	for j: Junction in junctions:
		for side: String in SIDES:
			if not j.neighbours.has(side):
				out.append("%s_AP_%s" % [j.id, side])
	return out


## Turn a scenario's demand (per side "AP_N"... and optional overrides per entry road such
## as "I0_AP_N") into one entry per road that enters the city. Unknown keys are errors.
func expand_demand(demand: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var entries: Array[String] = entry_approaches()
	for key: String in demand:
		if not entries.has(key) and not ["AP_N", "AP_E", "AP_S", "AP_W"].has(key):
			errors.append("E_CITY: demand for '%s', which is not an entry road of %s" % [key, id])
	for ap: String in entries:
		var side_key: String = ap.substr(ap.length() - 4)
		if demand.has(ap):
			out[ap] = (demand[ap] as Dictionary).duplicate()
		elif demand.has(side_key):
			out[ap] = (demand[side_key] as Dictionary).duplicate()
	return out


## Ground rectangle containing all lanes.
func bounds() -> Rect2:
	var r := Rect2(junctions[0].position, Vector2.ZERO)
	for l: NetLane in full.lanes:
		r = r.expand(l.start_point()).expand(l.end_point())
	return r


# ------------------------------------------------------------------ reading

func _read_junctions(d: Dictionary) -> void:
	var raw: Variant = d.get("junctions", [])
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty() or (raw as Array).size() > MAX_JUNCTIONS:
		errors.append("E_CITY: 'junctions' must list 1 to %d junctions" % MAX_JUNCTIONS)
		return
	if lane_width_m < 2.5 or junction_half_m < LANES_PER_DIRECTION * lane_width_m or arm_length_m < 40.0:
		errors.append("E_CITY: need lane_width_m >= 2.5, junction_half_m >= road half width, arm_length_m >= 40")
	var pattern: RegEx = RegEx.create_from_string("^[A-Za-z][A-Za-z0-9]*$")
	var seen: Dictionary = {}
	for item: Variant in raw as Array:
		var o: Dictionary = item as Dictionary if typeof(item) == TYPE_DICTIONARY else {}
		var j := Junction.new()
		j.id = str(o.get("id", ""))
		j.index = junctions.size()
		var pos: Variant = o.get("position")
		if pattern.search(j.id) == null or seen.has(j.id) or typeof(pos) != TYPE_ARRAY or (pos as Array).size() != 2:
			errors.append("E_CITY: every junction needs a unique alphanumeric id and position [x, z] (got '%s')" % j.id)
			return
		seen[j.id] = true
		j.position = Vector2(float((pos as Array)[0]), float((pos as Array)[1]))
		junctions.append(j)


func _find(junction_id: String) -> Junction:
	for j: Junction in junctions:
		if j.id == junction_id:
			return j
	return null


func _read_links(d: Dictionary) -> void:
	for item: Variant in d.get("links", []) as Array:
		var o: Dictionary = item as Dictionary
		var a: Junction = _find(str(o.get("from", "")))
		var b: Junction = _find(str(o.get("to", "")))
		var side: String = str(o.get("side", ""))
		var label: String = "%s-%s" % [o.get("from", "?"), o.get("to", "?")]
		if a == null or b == null or a == b or not SIDES.has(side):
			errors.append("E_CITY: link %s needs two different known junctions and a side N/E/S/W" % label)
			continue
		var delta: Vector2 = b.position - a.position
		var dir: Vector2 = OUTWARD[side]
		if absf(delta.cross(dir)) > 0.01 or delta.dot(dir) - 2.0 * junction_half_m < MIN_LINK_M:
			errors.append("E_CITY: link %s must run straight to the %s and leave at least %d m of road" % [label, SIDE_NAMES[side], int(MIN_LINK_M)])
			continue
		if a.neighbours.has(side) or b.neighbours.has(OPPOSITE[side]):
			errors.append("E_CITY: link %s uses a side that is already linked" % label)
			continue
		a.neighbours[side] = b.index
		b.neighbours[OPPOSITE[side]] = a.index
	# Roads that leave the city must not run into another junction.
	for a: Junction in junctions:
		for side: String in SIDES:
			if a.neighbours.has(side):
				continue
			for b: Junction in junctions:
				var delta: Vector2 = b.position - a.position
				var dir: Vector2 = OUTWARD[side]
				if a != b and delta.dot(dir) > 0.0 and absf(delta.cross(dir)) < 2.0 * junction_half_m \
						and delta.dot(dir) < 2.0 * (arm_length_m + junction_half_m):
					errors.append("E_CITY: the %s road of %s runs into %s; add a link" % [SIDE_NAMES[side], a.id, b.id])


# ------------------------------------------------------------------ building

func _build() -> void:
	full = RoadNetwork.new()
	full.id = id
	full.schema_version = NetworkLoader.SUPPORTED_SCHEMA_VERSION
	for j: Junction in junctions:
		j.network = RoadNetwork.new()
		j.network.id = j.id
		j.network.schema_version = NetworkLoader.SUPPORTED_SCHEMA_VERSION
		for side: String in SIDES:
			_add_approach(j, side)
	for j: Junction in junctions:
		for side: String in SIDES:
			_add_connections(j, side)
		_add_signals(j)
	full.finalize()
	for j: Junction in junctions:
		j.network.finalize()   # connection paths into a neighbour's lane come from `full`
		for c: NetConnection in j.network.connections:
			if c.path.is_empty():
				full._derive_path(c)


func _add_approach(j: Junction, side: String) -> void:
	var a := NetApproach.new()
	a.id = "%s_AP_%s" % [j.id, side]
	a.name = "%s %s" % [j.id, SIDE_NAMES[side]]
	a.outward_dir = OUTWARD[side]
	full.approaches.append(a)
	j.network.approaches.append(a)
	var far: float = junction_half_m + arm_length_m
	if j.neighbours.has(side):
		far = j.position.distance_to(junctions[int(j.neighbours[side])].position) - junction_half_m
	for i: int in LANES_PER_DIRECTION:
		_add_lane(j, a, side, NetLane.DIR_IN, i, far, junction_half_m)
		if not j.neighbours.has(side):
			_add_lane(j, a, side, NetLane.DIR_OUT, i, junction_half_m, far)


func _add_lane(j: Junction, a: NetApproach, side: String, direction: String, index: int, d0: float, d1: float) -> void:
	var travel: Vector2 = a.outward_dir if direction == NetLane.DIR_OUT else -a.outward_dir
	var offset: Vector2 = Vector2(-travel.y, travel.x) * lane_width_m * (index + 0.5)   # right-hand traffic
	var l := NetLane.new()
	l.id = "%s_LN_%s_%s%d" % [j.id, side, direction, index]
	l.approach_id = a.id
	l.direction = direction
	l.index = index
	l.width_m = lane_width_m
	l.length_m = absf(d1 - d0)
	l.points = PackedVector2Array([j.position + a.outward_dir * d0 + offset, j.position + a.outward_dir * d1 + offset])
	full.lanes.append(l)
	j.network.lanes.append(l)
	if direction == NetLane.DIR_IN:
		junction_of[l.id] = j.index


## Lane that carries traffic away from `j` on `side`: its own exit lane, or the approach
## lane of the neighbour.
func _exit_lane_id(j: Junction, side: String, index: int) -> String:
	if j.neighbours.has(side):
		return "%s_LN_%s_in%d" % [junctions[int(j.neighbours[side])].id, OPPOSITE[side], index]
	return "%s_LN_%s_out%d" % [j.id, side, index]


func _add_connections(j: Junction, side: String) -> void:
	var travel: Vector2 = -(OUTWARD[side] as Vector2)
	var target: Dictionary = {
		NetConnection.STRAIGHT: _side_of(travel),
		NetConnection.LEFT: _side_of(Vector2(travel.y, -travel.x)),
		NetConnection.RIGHT: _side_of(Vector2(-travel.y, travel.x)),
	}
	var last: int = LANES_PER_DIRECTION - 1
	for i: int in LANES_PER_DIRECTION:
		var moves: Array[String] = []
		if i == 0:
			moves.append(NetConnection.LEFT)
		moves.append(NetConnection.STRAIGHT)
		if i == last:
			moves.append(NetConnection.RIGHT)
		for m: String in moves:
			var c := NetConnection.new()
			c.id = "%s_CN_%s_in%d_%s" % [j.id, side, i, m]
			c.from_lane_id = "%s_LN_%s_in%d" % [j.id, side, i]
			c.to_lane_id = _exit_lane_id(j, target[m], i)
			c.movement = m
			full.connections.append(c)
			j.network.connections.append(c)
			junction_of[c.id] = j.index


static func _side_of(dir: Vector2) -> String:
	for side: String in SIDES:
		if (OUTWARD[side] as Vector2).dot(dir) > 0.5:
			return side
	return ""


func _add_signals(j: Junction) -> void:
	for side: String in SIDES:
		var through := NetSignalGroup.new()
		through.id = "%s_SG_%s_thru" % [j.id, side]
		var left := NetSignalGroup.new()
		left.id = "%s_SG_%s_left" % [j.id, side]
		for c: NetConnection in j.network.connections:
			if c.from_lane_id.begins_with("%s_LN_%s_" % [j.id, side]):
				(left if c.movement == NetConnection.LEFT else through).connection_ids.append(c.id)
		j.network.signal_groups.append(through)
		j.network.signal_groups.append(left)
	_add_phase(j, "PH_NS_THROUGH", "North-South through and right", ["N_thru", "S_thru"])
	_add_phase(j, "PH_EW_THROUGH", "East-West through and right", ["E_thru", "W_thru"])
	for side: String in ["N", "S", "E", "W"]:
		_add_phase(j, "PH_%s_PROTECTED" % side, "%s all movements" % SIDE_NAMES[side], [side + "_thru", side + "_left"])


func _add_phase(j: Junction, phase_id: String, phase_name: String, groups: Array) -> void:
	var p := NetSignalPhase.new()
	p.id = phase_id
	p.name = phase_name
	for g: String in groups:
		p.green_group_ids.append("%s_SG_%s" % [j.id, g])
	j.network.signal_phases.append(p)
