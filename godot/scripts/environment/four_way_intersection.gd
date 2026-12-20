class_name FourWayIntersection
extends Node3D
## Builds the junction visuals from a RoadNetwork read from a data file: the
## junction surface, four corner blocks, one road arm per approach and the
## network overlay. The network is the source of truth for lane layout and
## lengths; this node only draws it. If the network is invalid, nothing is built
## and the errors are logged.
##
## Renderer assumptions (not data-model rules): arms are straight, axis-aligned,
## have equally many equally wide lanes in each direction, lanes sit symmetrically
## either side of the arm axis, and the junction is centred on the origin.
## `renderer_problems()` reports any violation.

const ROAD_SEGMENT_SCENE: PackedScene = preload("res://scenes/environment/road_segment.tscn")
const MAT_ASPHALT: Material = preload("res://assets/materials/asphalt.tres")
const MAT_SIDEWALK: Material = preload("res://assets/materials/sidewalk.tres")

## res://../ points at the shared configs/ folder at the repository root.
@export var network_path: String = "res://../configs/networks/four_way_intersection.json"
@export var sidewalk_width_m: float = 3.0
## Tests that load a deliberately invalid network switch this off.
@export var log_errors: bool = true

var network: RoadNetwork
var _overlay: NetworkOverlay


func _ready() -> void:
	network = NetworkLoader.load_file(network_path)
	var errors: Array[String] = NetworkValidator.validate(network)
	errors.append_array(renderer_problems(network))
	if not errors.is_empty():
		for e: String in errors:
			if log_errors:
				push_error("Road network %s: %s" % [network_path, e])
		return
	_build()


func set_overlay_visible(is_visible: bool) -> void:
	if _overlay != null:
		_overlay.visible = is_visible


func is_overlay_visible() -> bool:
	return _overlay != null and _overlay.visible


## Distance from the origin to where the lanes of `approach` meet the junction.
static func junction_edge_m(net: RoadNetwork, approach: NetApproach) -> float:
	var lanes_in: Array[NetLane] = net.lanes_of(approach.id, NetLane.DIR_IN)
	return lanes_in[0].end_point().dot(approach.outward_dir)


## Reasons the network cannot be drawn by this renderer ("RENDER: ..." strings).
static func renderer_problems(net: RoadNetwork) -> Array[String]:
	var problems: Array[String] = []
	for a: NetApproach in net.approaches:
		var lanes_in: Array[NetLane] = net.lanes_of(a.id, NetLane.DIR_IN)
		var lanes_out: Array[NetLane] = net.lanes_of(a.id, NetLane.DIR_OUT)
		if lanes_in.is_empty() or lanes_in.size() != lanes_out.size():
			problems.append("RENDER: approach '%s' needs equally many 'in' and 'out' lanes" % a.id)
			continue
		if absf(a.outward_dir.x) < 0.999 and absf(a.outward_dir.y) < 0.999:
			problems.append("RENDER: approach '%s' is not axis-aligned" % a.id)
			continue
		var width: float = lanes_in[0].width_m
		for lanes: Array[NetLane] in [lanes_in, lanes_out]:
			for l: NetLane in lanes:
				var travel: Vector2 = NetGeometry.start_heading(l.points)
				var right: Vector2 = Vector2(-travel.y, travel.x)
				var offset: float = l.start_point().dot(right) - Vector2.ZERO.dot(right)
				var expected: float = width * (l.index + 0.5)
				if absf(l.width_m - width) > 0.001 or absf(offset - expected) > 0.01:
					problems.append("RENDER: lane '%s' is not laid out symmetrically from the arm axis" % l.id)
	return problems


func _build() -> void:
	var half_x: float = 0.0
	var half_z: float = 0.0
	for a: NetApproach in network.approaches:
		var edge: float = junction_edge_m(network, a)
		if absf(a.outward_dir.x) > 0.5:
			half_x = maxf(half_x, edge)
		else:
			half_z = maxf(half_z, edge)
		var lanes_in: Array[NetLane] = network.lanes_of(a.id, NetLane.DIR_IN)
		var arm := ROAD_SEGMENT_SCENE.instantiate() as RoadSegment
		arm.name = "Arm" + a.name
		arm.lane_width_m = lanes_in[0].width_m
		arm.lanes_per_direction = lanes_in.size()
		arm.sidewalk_width_m = sidewalk_width_m
		arm.start_offset_m = edge
		arm.length_m = lanes_in[0].length_m
		arm.rotation.y = atan2(-a.outward_dir.y, a.outward_dir.x)
		add_child(arm)

	var surface := MeshInstance3D.new()
	surface.name = "JunctionSurface"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.0 * half_x, 0.1, 2.0 * half_z)
	surface.mesh = mesh
	surface.material_override = MAT_ASPHALT
	add_child(surface)

	var curb_w: float = RoadSegment.CURB_WIDTH_M
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner := MeshInstance3D.new()
			corner.name = "Corner%s%s" % ["N" if sz < 0.0 else "S", "E" if sx > 0.0 else "W"]
			var cmesh := BoxMesh.new()
			cmesh.size = Vector3(sidewalk_width_m, 0.3, sidewalk_width_m)
			corner.mesh = cmesh
			corner.material_override = MAT_SIDEWALK
			corner.position = Vector3(sx * (half_x + curb_w + sidewalk_width_m * 0.5), 0.0, sz * (half_z + curb_w + sidewalk_width_m * 0.5))
			add_child(corner)

	_overlay = NetworkOverlay.new()
	_overlay.name = "NetworkOverlay"
	add_child(_overlay)
	_overlay.show_network(network)
