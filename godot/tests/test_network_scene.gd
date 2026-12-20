extends SceneTree
## Phase 2 integration test: the Godot scene must be built from the road network and
## stay consistent with it. Headless (no rendering). Run:
##   godot --headless --path godot --script res://tests/test_network_scene.gd

const CONFIG_PATH: String = "res://../configs/networks/four_way_intersection.json"

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if ok:
		print("  PASS  ", what)
	else:
		_failures += 1
		print("  FAIL  ", what)


func _run() -> void:
	print("== METROPO test_network_scene ==")
	var cfg: RoadNetwork = NetworkLoader.load_file(CONFIG_PATH)
	var cfg_errors: Array[String] = NetworkValidator.validate(cfg)
	_check(cfg_errors.is_empty(), "configs/networks/four_way_intersection.json validates %s" % [cfg_errors])
	_check(FourWayIntersection.renderer_problems(cfg).is_empty(), "network satisfies the renderer's layout assumptions")

	var main: Node = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var junction := main.get_node_or_null("InitialEnvironment/FourWayIntersection") as FourWayIntersection
	_check(junction != null and junction.network != null, "intersection loaded a network")
	if junction == null or junction.network == null:
		quit(1)
		return
	var net: RoadNetwork = junction.network
	_check(NetworkValidator.validate(net).is_empty(), "the network used by the scene is valid")
	_check(net.id == cfg.id and net.lanes.size() == cfg.lanes.size(), "scene network matches the config file")

	for a: NetApproach in net.approaches:
		var arm := junction.get_node_or_null("Arm" + a.name) as RoadSegment
		_check(arm != null, "arm node 'Arm%s' built for approach %s" % [a.name, a.id])
		if arm == null:
			continue
		var surface := arm.get_node("RoadSurface") as MeshInstance3D
		var size: Vector3 = (surface.mesh as BoxMesh).size
		var lanes_in: Array[NetLane] = net.lanes_of(a.id, NetLane.DIR_IN)
		var expected_width: float = 2.0 * lanes_in.size() * lanes_in[0].width_m
		_check(is_equal_approx(size.z, expected_width) and is_equal_approx(size.x, lanes_in[0].length_m),
				"%s road surface is %.1f m wide x %.1f m long as the lanes require" % [a.name, expected_width, lanes_in[0].length_m])
		for l: NetLane in net.lanes:
			if l.approach_id != a.id:
				continue
			var ok: bool = true
			for p: Vector2 in l.points:
				var local: Vector3 = arm.to_local(Vector3(p.x, 0.0, p.y))
				var on_right_side: bool = local.z < 0.0 if l.direction == NetLane.DIR_IN else local.z > 0.0
				var inside: bool = absf(local.z) <= expected_width * 0.5 and local.x >= arm.start_offset_m - 0.01 \
						and local.x <= arm.start_offset_m + arm.length_m + 0.01
				ok = ok and on_right_side and inside
			_check(ok, "lane %s lies on the correct side, inside the drawn road" % l.id)

	_check(junction.get_node_or_null("JunctionSurface") != null, "junction surface built")
	for corner: String in ["CornerNE", "CornerNW", "CornerSE", "CornerSW"]:
		_check(junction.get_node_or_null(corner) != null, corner + " built")

	var overlay := junction.get_node_or_null("NetworkOverlay") as NetworkOverlay
	_check(overlay != null and overlay.get_child_count() == 4, "network overlay has 4 meshes (lane guides + 3 movement types)")
	var meshes_ok: bool = overlay != null
	if overlay != null:
		for child: Node in overlay.get_children():
			meshes_ok = meshes_ok and (child as MeshInstance3D).mesh != null and (child as MeshInstance3D).mesh.get_surface_count() > 0
	_check(meshes_ok, "every overlay mesh has geometry")
	_check(junction.is_overlay_visible(), "overlay is visible by default")
	await _press(KEY_O)
	_check(not junction.is_overlay_visible(), "key [O] hides the overlay")
	await _press(KEY_O)
	_check(junction.is_overlay_visible(), "key [O] shows the overlay again")

	var rig := main.get_node("CameraRig") as CameraRig
	await _press(KEY_3)
	_check(rig.current_index() == 2, "camera key [3] still works (Phase 1 regression)")

	# An invalid network must not be drawn.
	var bad := FourWayIntersection.new()
	bad.log_errors = false
	bad.network_path = "res://tests/fixtures/does_not_exist.json"
	root.add_child(bad)
	await process_frame
	_check(bad.get_child_count() == 0, "invalid/missing network builds nothing")
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _press(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	await process_frame
