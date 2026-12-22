extends SceneTree
## Renders every vehicle model side by side to PNG files (needs a window), to judge how
## they look: godot --path godot --script res://tests/vehicle_gallery.gd -- --out=<dir>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = "user://"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var cfg: SimConfig = SimConfig.load_file("res://../configs/simulation/city.json")
	var env := WorldEnvironment.new()
	env.environment = (load("res://resources/environment/default_environment.tres") as Environment).duplicate()
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 215, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	floor_mesh.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.16, 0.16, 0.17)
	floor_mesh.material_override = fm
	root.add_child(floor_mesh)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/vehicle.gdshader")
	var x: float = 0.0
	var i: int = 0
	var spots: Dictionary = {}
	for type: String in cfg.vehicle_types:
		var t: Dictionary = cfg.vehicle_types[type]
		var t0: int = Time.get_ticks_msec()
		var mesh: ArrayMesh = VehicleMeshes.build(type, t["length_m"], t["width_m"])
		print("%s: %d triangles, %d ms" % [type, mesh.surface_get_array_len(0) / 3, Time.get_ticks_msec() - t0])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis(), Vector3(x, 0, 0)))
		mm.set_instance_color(0, VehicleMeshes.paint_for(type, [6, 1, 8, 0, 0, 1, 0, 4, 2][i]))
		mm.set_instance_custom_data(0, Color(0.3, 0.25 if i % 2 == 0 else 0.0, 3.0 if i % 2 == 0 else 0.0, 1.0))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		root.add_child(mi)
		spots[type] = Vector3(x, 0, 0)
		x += float(t["width_m"]) + 1.6
		i += 1
	var cam := Camera3D.new()
	cam.fov = 32
	root.add_child(cam)
	var shots: Dictionary = {
		"cars_front": [Vector3(-6.0, 3.2, -13), Vector3(6.6, 0.7, 0)], "cars_rear": [Vector3(20, 3.2, 13), Vector3(7.0, 0.7, 0)],
		"sedan": [Vector3(-5.6, 1.7, -5.6), Vector3(0, 0.62, 0)], "suv": [Vector3(4.6, 1.8, -7.4), Vector3(6.8, 0.8, 0)],
		"big_front": [Vector3(9, 4, -19), Vector3(21.5, 1.2, 0)], "bikes": [Vector3(30.5, 1.8, -5.0), Vector3(28.2, 0.75, 0)]}
	for s: String in shots:
		cam.position = shots[s][0]
		cam.look_at(shots[s][1])
		for n: int in 8:
			await process_frame
		root.get_texture().get_image().save_png(out.path_join("veh_%s.png" % s))
	quit(0)
