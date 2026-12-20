class_name NetworkOverlay
extends Node3D
## Debug-style visualisation of a RoadNetwork: lane centre lines (grey-blue) and the
## movement paths through the junction (green = straight, orange = left, blue = right).
## Read-only consumer of the network; it never changes it.

const MAT_GUIDE: Material = preload("res://assets/materials/net_lane_guide.tres")
const MAT_STRAIGHT: Material = preload("res://assets/materials/net_straight.tres")
const MAT_LEFT: Material = preload("res://assets/materials/net_left.tres")
const MAT_RIGHT: Material = preload("res://assets/materials/net_right.tres")

const GUIDE_WIDTH_M: float = 0.12
const PATH_WIDTH_M: float = 0.3


func show_network(net: RoadNetwork) -> void:
	for child: Node in get_children():
		child.queue_free()
	var guides: Array[PackedVector2Array] = []
	for lane: NetLane in net.lanes:
		guides.append(lane.points)
	_add_mesh("LaneCenterlines", MeshBuilder.ribbons(guides, GUIDE_WIDTH_M, 0.075), MAT_GUIDE)
	var by_movement: Dictionary = {
		NetConnection.STRAIGHT: [] as Array[PackedVector2Array],
		NetConnection.LEFT: [] as Array[PackedVector2Array],
		NetConnection.RIGHT: [] as Array[PackedVector2Array],
	}
	for c: NetConnection in net.connections:
		(by_movement[c.movement] as Array[PackedVector2Array]).append(c.path)
	_add_mesh("MovementsStraight", MeshBuilder.ribbons(by_movement[NetConnection.STRAIGHT], PATH_WIDTH_M, 0.085), MAT_STRAIGHT)
	_add_mesh("MovementsLeft", MeshBuilder.ribbons(by_movement[NetConnection.LEFT], PATH_WIDTH_M, 0.095), MAT_LEFT)
	_add_mesh("MovementsRight", MeshBuilder.ribbons(by_movement[NetConnection.RIGHT], PATH_WIDTH_M, 0.105), MAT_RIGHT)


func _add_mesh(node_name: String, mesh: ArrayMesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
