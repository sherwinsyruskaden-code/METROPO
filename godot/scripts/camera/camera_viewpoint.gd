class_name CameraViewpoint
extends Resource
## Data describing one named camera viewpoint (editable in the Inspector).

@export var display_name: String = "Viewpoint"
@export var position_m: Vector3 = Vector3(0.0, 10.0, 20.0)
@export var look_at_m: Vector3 = Vector3.ZERO
@export_range(20.0, 100.0) var fov_deg: float = 60.0


func get_camera_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, position_m).looking_at(look_at_m, Vector3.UP)
