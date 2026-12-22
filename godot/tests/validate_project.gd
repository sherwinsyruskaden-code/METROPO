extends SceneTree
## Headless validation of the METROPO Godot project (no rendering required).
## Run: godot --headless --path godot --script res://tests/validate_project.gd
## Exits 0 if every check passes, 1 otherwise. Checks structure and camera
## behaviour only; it does NOT prove the scene renders correctly.

const MAIN_SCENE: String = "res://scenes/main/main.tscn"
const ARM_NAMES: Array[String] = ["ArmEast", "ArmNorth", "ArmWest", "ArmSouth"]
const ARM_PARTS: Array[String] = ["RoadSurface", "SidewalkLeft", "SidewalkRight", "CurbLeft",
		"CurbRight", "LaneMarkings", "CenterLine", "StopLine", "Crosswalk"]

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
	print("== METROPO validate_project ==")
	# The app shell is the startup scene since ADR-0018; the Phase 1 scene below stays as a
	# regression scene and is still checked in full.
	var startup: String = str(ProjectSettings.get_setting("application/run/main_scene"))
	_check(startup == "res://scenes/app/app.tscn", "startup scene is the app shell (%s)" % startup)
	_check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "forward_plus", "renderer is Forward+ (ADR-0017)")

	var files: Array[String] = []
	_collect("res://", files)
	var unloadable: int = 0
	for f: String in files:
		if load(f) == null:
			unloadable += 1
			print("    cannot load: ", f)
	_check(unloadable == 0, "all %d scripts/scenes/resources load" % files.size())

	var packed: PackedScene = load(MAIN_SCENE)
	var main: Node = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	_check_environment(main)
	await _check_cameras(main)
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _collect(dir_path: String, out: Array[String]) -> void:
	for d: String in DirAccess.get_directories_at(dir_path):
		if not d.begins_with("."):
			_collect(dir_path.path_join(d), out)
	for f: String in DirAccess.get_files_at(dir_path):
		if f.get_extension() in ["gd", "tscn", "tres"]:
			out.append(dir_path.path_join(f))


func _check_environment(main: Node) -> void:
	var env: Node = main.get_node_or_null("InitialEnvironment")
	_check(env != null, "InitialEnvironment present")
	if env == null:
		return
	_check(env.get_node_or_null("Ground") is MeshInstance3D, "Ground mesh present")
	_check(env.get_node_or_null("WorldLighting/Sun") is DirectionalLight3D, "Sun light present")
	_check(env.get_node_or_null("WorldLighting/WorldEnvironment") is WorldEnvironment, "WorldEnvironment present")
	var junction: Node = env.get_node_or_null("FourWayIntersection")
	_check(junction != null and junction.get_node_or_null("JunctionSurface") != null, "junction surface present")
	for corner: String in ["CornerNE", "CornerNW", "CornerSE", "CornerSW"]:
		_check(junction != null and junction.get_node_or_null(corner) != null, "corner block " + corner)
	for arm_name: String in ARM_NAMES:
		var arm: Node = junction.get_node_or_null(arm_name) if junction != null else null
		_check(arm != null, "%s present" % arm_name)
		if arm == null:
			continue
		var missing: Array[String] = []
		for part: String in ARM_PARTS:
			var mi := arm.get_node_or_null(part) as MeshInstance3D
			if mi == null or mi.mesh == null:
				missing.append(part)
		_check(missing.is_empty(), "%s has road, sidewalks, curbs, markings, stop line (missing: %s)" % [arm_name, missing])
	var buildings: Node = env.get_node_or_null("Buildings")
	_check(buildings != null and buildings.get_child_count() >= 3, "buildings present (%d)" % (buildings.get_child_count() if buildings != null else 0))
	var lights: Node = env.get_node_or_null("StreetLights")
	_check(lights != null and lights.get_child_count() >= 1, "streetlights present (%d)" % (lights.get_child_count() if lights != null else 0))


func _check_cameras(main: Node) -> void:
	var rig := main.get_node_or_null("CameraRig") as CameraRig
	_check(rig != null, "CameraRig present")
	if rig == null:
		return
	_check(rig.viewpoints.size() == 3, "three viewpoints configured")
	_check(rig.get_camera().current, "camera is current")
	var seen: Array[String] = []
	rig.viewpoint_changed.connect(func(n: String) -> void: seen.append(n))
	for i: int in rig.viewpoints.size():
		rig.go_to(i)
		await create_timer(rig.transition_time_s + 0.3).timeout
		var vp: CameraViewpoint = rig.viewpoints[i]
		var want: Transform3D = vp.get_camera_transform()
		var cam: Camera3D = rig.get_camera()
		_check(cam.transform.origin.distance_to(want.origin) < 0.01, "view %d (%s): position reached" % [i + 1, vp.display_name])
		_check(cam.transform.basis.get_rotation_quaternion().angle_to(want.basis.get_rotation_quaternion()) < 0.01, "view %d: orientation reached" % (i + 1))
		_check(is_equal_approx(cam.fov, vp.fov_deg), "view %d: FOV reached" % (i + 1))
	_check(seen.size() == 3, "viewpoint_changed emitted for each switch")
	# Keyboard path: simulate pressing 1 then Tab.
	for keycode: Key in [KEY_1, KEY_TAB]:
		var ev := InputEventKey.new()
		ev.physical_keycode = keycode
		ev.pressed = true
		Input.parse_input_event(ev)
		await process_frame
		await process_frame
		if keycode == KEY_1:
			_check(rig.current_index() == 0, "key [1] selects City Overview")
		else:
			_check(rig.current_index() == 1, "key [Tab] advances to next view")
	await create_timer(rig.transition_time_s + 0.2).timeout
