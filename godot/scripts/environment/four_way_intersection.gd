class_name FourWayIntersection
extends Node3D
## Four-way junction centred on the origin: the junction surface, four corner
## blocks and four road arms (North = -Z, East = +X, South = +Z, West = -X).
## This node is the single source of truth for the road dimensions and pushes
## them down to the arms. Geometry only; no signals or traffic logic.

const MAT_ASPHALT: Material = preload("res://assets/materials/asphalt.tres")
const MAT_SIDEWALK: Material = preload("res://assets/materials/sidewalk.tres")

@export var road_width_m: float = 14.0
@export var sidewalk_width_m: float = 3.0
@export var arm_length_m: float = 60.0


func _ready() -> void:
	var half: float = road_width_m * 0.5
	var surface := MeshInstance3D.new()
	surface.name = "JunctionSurface"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(road_width_m, 0.1, road_width_m)
	surface.mesh = mesh
	surface.material_override = MAT_ASPHALT
	add_child(surface)

	# Corner blocks sit between the curbs of two neighbouring arms.
	var curb_w: float = RoadSegment.CURB_WIDTH_M
	var block_c: float = half + curb_w + sidewalk_width_m * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner := MeshInstance3D.new()
			corner.name = "Corner%s%s" % ["N" if sz < 0.0 else "S", "E" if sx > 0.0 else "W"]
			var cmesh := BoxMesh.new()
			cmesh.size = Vector3(sidewalk_width_m, 0.3, sidewalk_width_m)
			corner.mesh = cmesh
			corner.material_override = MAT_SIDEWALK
			corner.position = Vector3(sx * block_c, 0.0, sz * block_c)
			add_child(corner)

	for arm_name: String in ["ArmEast", "ArmNorth", "ArmWest", "ArmSouth"]:
		var arm := get_node(arm_name) as RoadSegment
		arm.road_width_m = road_width_m
		arm.sidewalk_width_m = sidewalk_width_m
		arm.start_offset_m = half
		arm.length_m = arm_length_m
		arm.build()
