class_name CameraRig
extends Node3D
## Owns the single Camera3D and moves it between named viewpoints.
## Transitions blend position (lerp), rotation (quaternion slerp) and FOV with
## one tween; no per-frame polling and no physics.

signal viewpoint_changed(viewpoint_name: String)

@export var viewpoints: Array[CameraViewpoint] = []
@export var transition_time_s: float = 0.8

var _index: int = -1
var _tween: Tween

@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	if viewpoints.is_empty():
		push_error("CameraRig has no viewpoints configured.")
		return
	go_to(0, true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"camera_next"):
		go_to((_index + 1) % viewpoints.size())
		return
	for i: int in mini(viewpoints.size(), 3):
		if event.is_action_pressed(StringName("camera_view_%d" % (i + 1))):
			go_to(i)
			return


func current_viewpoint_name() -> String:
	return viewpoints[_index].display_name if _index >= 0 else ""


func current_index() -> int:
	return _index


func get_camera() -> Camera3D:
	return _camera


## Switch to viewpoint `index`. `instant` skips the transition.
func go_to(index: int, instant: bool = false) -> void:
	if index < 0 or index >= viewpoints.size():
		push_warning("CameraRig: no viewpoint %d" % index)
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_index = index
	var target: CameraViewpoint = viewpoints[index]
	var to_xform: Transform3D = target.get_camera_transform()
	if instant or transition_time_s <= 0.0:
		_camera.transform = to_xform
		_camera.fov = target.fov_deg
	else:
		var from_xform: Transform3D = _camera.transform
		var from_fov: float = _camera.fov
		_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_tween.tween_method(_blend.bind(from_xform, to_xform, from_fov, target.fov_deg),
				0.0, 1.0, transition_time_s)
	viewpoint_changed.emit(target.display_name)


func _blend(weight: float, from_x: Transform3D, to_x: Transform3D, from_fov: float, to_fov: float) -> void:
	var rot: Quaternion = from_x.basis.get_rotation_quaternion().slerp(to_x.basis.get_rotation_quaternion(), weight)
	_camera.transform = Transform3D(Basis(rot), from_x.origin.lerp(to_x.origin, weight))
	_camera.fov = lerpf(from_fov, to_fov, weight)
