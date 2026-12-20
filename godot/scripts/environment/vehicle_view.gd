class_name VehicleView
extends MultiMeshInstance3D
## Draws every simulated vehicle as one box instance of a single MultiMesh (one draw
## call). Read-only: it copies positions from the simulation each frame and never
## changes simulation state. Colour: red = standing, green = at speed.

const MAX_VEHICLES: int = 512
const HEIGHT_M: float = 1.4
const BODY_Y_M: float = 0.05 + HEIGHT_M * 0.5 + 0.1

var sim: TrafficSim
var _stopped_color := Color(0.9, 0.2, 0.15)
var _moving_color := Color(0.25, 0.75, 0.35)


func show_simulation(simulation: TrafficSim) -> void:
	sim = simulation
	var mesh := BoxMesh.new()
	mesh.size = Vector3(sim.config.vehicle_width_m, HEIGHT_M, sim.config.vehicle_length_m)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = MAX_VEHICLES
	mm.visible_instance_count = 0
	multimesh = mm


func _process(_delta: float) -> void:
	if sim == null:
		return
	var count: int = mini(sim.vehicles.size(), MAX_VEHICLES)
	multimesh.visible_instance_count = count
	for i: int in count:
		var v: SimVehicle = sim.vehicles[i]
		var pose: Dictionary = sim.vehicle_pose(v)
		var pos: Vector2 = pose["position"]
		var heading: Vector2 = pose["heading"]
		var yaw: float = atan2(-heading.x, -heading.y)
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, BODY_Y_M, pos.y)))
		multimesh.set_instance_color(i, _stopped_color.lerp(_moving_color, clampf(v.v / 6.0, 0.0, 1.0)))
