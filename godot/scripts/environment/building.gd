class_name Building
extends Node3D
## A primitive building: a box body with a slightly wider dark roof slab.
## Origin is at ground level, centred on the footprint.

const MAT_ROOF: Material = preload("res://assets/materials/roof_dark.tres")

@export var footprint_m: Vector2 = Vector2(14.0, 14.0)
@export var height_m: float = 20.0
@export var wall_material: Material


func _ready() -> void:
	var body := MeshInstance3D.new()
	body.name = "Body"
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(footprint_m.x, height_m, footprint_m.y)
	body.mesh = body_mesh
	body.material_override = wall_material
	body.position = Vector3(0.0, height_m * 0.5, 0.0)
	add_child(body)

	var roof := MeshInstance3D.new()
	roof.name = "Roof"
	var roof_mesh := BoxMesh.new()
	roof_mesh.size = Vector3(footprint_m.x + 0.6, 0.5, footprint_m.y + 0.6)
	roof.mesh = roof_mesh
	roof.material_override = MAT_ROOF
	roof.position = Vector3(0.0, height_m + 0.25, 0.0)
	add_child(roof)
