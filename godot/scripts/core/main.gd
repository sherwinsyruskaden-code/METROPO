extends Node3D
## Main scene orchestration only: wires the camera rig, simulation runner and vehicle
## view to the HUD and routes keyboard commands. No simulation or rendering logic here.
## Environment construction and camera logic live in their own scenes/scripts.

@onready var _camera_rig: CameraRig = $CameraRig
@onready var _hud: Hud = $Hud
@onready var _intersection: FourWayIntersection = $InitialEnvironment/FourWayIntersection
@onready var _runner: SimulationRunner = $SimulationRunner
@onready var _vehicles: VehicleView = $VehicleView


func _ready() -> void:
	_camera_rig.viewpoint_changed.connect(_hud.show_viewpoint)
	_hud.show_viewpoint(_camera_rig.current_viewpoint_name())
	if _intersection.network != null and _runner.setup(_intersection.network):
		_runner.status_changed.connect(_hud.show_sim_status)
		_vehicles.show_simulation(_runner.sim)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"quit_app"):
		get_tree().quit()
	elif event.is_action_pressed(&"toggle_overlay"):
		_intersection.set_overlay_visible(not _intersection.is_overlay_visible())
	elif event.is_action_pressed(&"sim_next_phase"):
		_runner.next_phase()
	elif event.is_action_pressed(&"sim_next_controller"):
		_runner.next_controller()
	elif event.is_action_pressed(&"sim_pause"):
		_runner.toggle_pause()
	elif event.is_action_pressed(&"sim_speed_up"):
		_runner.change_speed(1)
	elif event.is_action_pressed(&"sim_speed_down"):
		_runner.change_speed(-1)
