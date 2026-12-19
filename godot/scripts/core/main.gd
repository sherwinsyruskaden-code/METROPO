extends Node3D
## Main scene orchestration only: wires the camera rig to the HUD and handles quit.
## Environment construction and camera logic live in their own scenes/scripts.

@onready var _camera_rig: CameraRig = $CameraRig
@onready var _hud: Hud = $Hud


func _ready() -> void:
	_camera_rig.viewpoint_changed.connect(_hud.show_viewpoint)
	_hud.show_viewpoint(_camera_rig.current_viewpoint_name())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"quit_app"):
		get_tree().quit()
