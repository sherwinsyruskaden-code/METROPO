class_name SignalView
extends Node3D
## Traffic-light masts showing the signal state the simulation really uses. The engine
## has no amber: for the first AMBER_S of the all-red clearance the lamps show amber,
## because during the clearance no vehicle may enter although the junction still empties.

const AMBER_S: float = 2.0
const RED := Color(1.0, 0.05, 0.03)
const AMBER := Color(1.0, 0.45, 0.02)
const GREEN := Color(0.05, 1.0, 0.35)
enum State { STOP, CLEARING, GO }

var _sim: TrafficSim
var _groups: Array[Dictionary] = []   # {junction, connection, lamps: Array[int], bars, state, since}
var _lamps: MultiMesh
var _bars: MultiMesh
var _bar_node: MultiMeshInstance3D


func build(city: CityNetwork, sim: TrafficSim) -> void:
	_sim = sim
	var masts := MeshKit.new()
	var lamp_spots: Array[Transform3D] = []
	var bar_spots: Array[Transform3D] = []
	var half: float = CityNetwork.LANES_PER_DIRECTION * city.lane_width_m
	var lw: float = city.lane_width_m
	for j: CityNetwork.Junction in city.junctions:
		for side: String in CityNetwork.SIDES:
			var travel: Vector2 = -(CityNetwork.OUTWARD[side] as Vector2)
			var right := Vector2(-travel.y, travel.x)
			var yaw: float = atan2(-travel.x, -travel.y)   # local +Z looks back at the driver
			var thru: Dictionary = {"junction": j.index, "connection": "%s_CN_%s_in0_straight" % [j.id, side], "lamps": [], "bars": [], "state": -1, "since": -100.0}
			var left: Dictionary = {"junction": j.index, "connection": "%s_CN_%s_in0_left" % [j.id, side], "lamps": [], "bars": [], "state": -1, "since": -100.0}
			var far: Vector2 = j.position + travel * (city.junction_half_m + 0.4) + right * (half + 1.0)
			var frame := Transform3D(Basis(Vector3.UP, yaw), Vector3(far.x, RoadView.KERB_H, far.y))
			# local +X is the driver's right, so the arm reaches to -X
			_mast(masts, frame, half + 0.6)
			for head: Array in [[-(1.0 + lw * 0.5), thru], [-(1.0 + lw * 1.35), thru], [-(1.0 + lw * 1.85), left]]:
				_head(masts, frame * Transform3D(Basis(), Vector3(head[0], 5.55, 0.18)), lamp_spots, head[1])
			var near: Vector2 = j.position - travel * (city.junction_half_m + 4.6) + right * (half + 0.9)
			var post := Transform3D(Basis(Vector3.UP, yaw), Vector3(near.x, RoadView.KERB_H, near.y))
			masts.use(MeshKit.Mat.METAL, Color(0.09, 0.10, 0.11))
			_tube(masts, post, Vector3.ZERO, Vector3(0, 3.9, 0), 0.06)
			_head(masts, post * Transform3D(Basis(), Vector3(0, 3.35, 0.16)), lamp_spots, thru)
			for lane: int in 2:   # coloured bar on the road at the stop line
				var c: Vector2 = j.position - travel * (city.junction_half_m + sim.config.stop_line_offset_m + 0.05) + right * lw * (lane + 0.5)
				var target: Dictionary = thru
				var width: float = lw - 0.35
				if lane == 0:
					for part: int in 2:
						var o: Vector2 = c + right * lw * (0.25 if part == 0 else -0.23)
						((thru if part == 0 else left)["bars"] as Array).append(bar_spots.size())
						bar_spots.append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(lw * 0.5 - 0.2, 1, 1)), Vector3(o.x, 0.02, o.y)))
					continue
				(target["bars"] as Array).append(bar_spots.size())
				bar_spots.append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(width, 1, 1)), Vector3(c.x, 0.02, c.y)))
			_groups.append(thru)
			_groups.append(left)
	var mi := MeshInstance3D.new()
	mi.name = "Masts"
	mi.mesh = masts.commit()
	mi.material_override = VisualMaterials.shader("furniture")
	add_child(mi)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.125
	disc.bottom_radius = 0.125
	disc.height = 0.03
	disc.radial_segments = 14
	disc.rings = 0
	_lamps = _lamp_mesh(disc, lamp_spots, "Lamps")
	var bar := BoxMesh.new()
	bar.size = Vector3(1, 0.012, 0.28)
	_bars = _lamp_mesh(bar, bar_spots, "StopBars")
	_bar_node = get_node("StopBars") as MultiMeshInstance3D
	update_signals()


func set_bars_visible(on: bool) -> void:
	_bar_node.visible = on


func _lamp_mesh(mesh: Mesh, spots: Array[Transform3D], node_name: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i: int in spots.size():
		mm.set_instance_transform(i, spots[i])
		mm.set_instance_color(i, RED)
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = VisualMaterials.shader("lamp")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm


static func _tube(k: MeshKit, f: Transform3D, a: Vector3, b: Vector3, r0: float, r1: float = -1.0) -> void:
	k.tube(f * a, f * b, r0, r1, 8)


func _mast(k: MeshKit, f: Transform3D, reach: float) -> void:
	k.use(MeshKit.Mat.METAL, Color(0.09, 0.10, 0.11))
	_tube(k, f, Vector3.ZERO, Vector3(0, 0.5, 0), 0.20, 0.16)
	_tube(k, f, Vector3(0, 0.5, 0), Vector3(0, 6.5, 0), 0.115, 0.09)
	_tube(k, f, Vector3(0, 6.15, 0), Vector3(-reach - 0.4, 6.35, 0), 0.075, 0.045)


## Housing with three lamps; registers the lamps (red, amber, green) with `group`.
func _head(k: MeshKit, f: Transform3D, spots: Array[Transform3D], group: Dictionary) -> void:
	k.use(MeshKit.Mat.PLASTIC, Color(0.012, 0.012, 0.014))
	_oriented_box(k, f, Vector3(0, 0, -0.09), Vector3(0.52, 1.22, 0.03))
	_oriented_box(k, f, Vector3.ZERO, Vector3(0.36, 1.06, 0.18))
	for i: int in 3:
		var y: float = 0.34 - 0.34 * i
		for s: float in [-1.0, 1.0]:   # visor
			_oriented_box(k, f, Vector3(s * 0.145, y + 0.03, 0.17), Vector3(0.012, 0.20, 0.17))
		_oriented_box(k, f, Vector3(0, y + 0.135, 0.17), Vector3(0.29, 0.012, 0.17))
		(group["lamps"] as Array).append(spots.size())
		spots.append(f * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, y, 0.10)))


static func _oriented_box(k: MeshKit, f: Transform3D, c: Vector3, size: Vector3) -> void:
	var rings: Array[PackedVector3Array] = []
	for sz: float in [-0.5, 0.5]:
		var ring := PackedVector3Array()
		for p: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			ring.append(f * (c + Vector3(p.x * size.x, p.y * size.y, sz * size.z)))
		rings.append(ring)
	k.loft(rings)


## Copies the engine's signal state to the lamps. Cheap: only changes are written.
func update_signals() -> void:
	for g: Dictionary in _groups:
		var green: bool = _sim.junction_signals[g["junction"]].is_green(g["connection"])
		var state: int = State.GO if green else State.STOP
		if not green:
			if int(g["state"]) == State.GO:
				g["since"] = _sim.time_s
			if _sim.time_s >= float(g["since"]) and _sim.time_s - float(g["since"]) < AMBER_S:
				state = State.CLEARING
		if state == int(g["state"]):
			continue
		g["state"] = state
		var lamps: Array = g["lamps"]
		for i: int in lamps.size():
			var lamp: int = i % 3   # red, amber, green
			var lit: bool = lamp == [0, 1, 2][state]
			_lamps.set_instance_color(lamps[i], [RED, AMBER, GREEN][lamp])
			_lamps.set_instance_custom_data(lamps[i], Color(1.0 if lit else 0.0, 0, 0, 0))
		for b: int in g["bars"]:
			_bars.set_instance_color(b, [RED, AMBER, GREEN][state])
			_bars.set_instance_custom_data(b, Color(0.16, 0, 0, 0))


## Shown state of a group (tests): connection id -> State.
func shown_states() -> Dictionary:
	var out: Dictionary = {}
	for g: Dictionary in _groups:
		out[g["connection"]] = g["state"]
	return out
