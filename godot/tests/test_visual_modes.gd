extends SceneTree
## Automated check of the visual app's controller cycling (key C): loads the real main
## scene, sends the `sim_next_controller` input action through the normal input path, and
## drives the runner. It cannot judge how the app LOOKS or feels: that stays a manual check.
##   godot --headless --path godot --script res://tests/test_visual_modes.gd

const MAIN_SCENE: String = "res://scenes/main/main.tscn"
const POLICY: String = "res://../experiments/policies/ppo_policy.json"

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


func _press_c() -> void:
	var ev := InputEventAction.new()
	ev.action = &"sim_next_controller"
	ev.pressed = true
	Input.parse_input_event(ev)


func _drive(runner: SimulationRunner, seconds: float) -> void:
	var t_end: float = runner.sim.time_s + seconds
	while runner.sim.time_s < t_end:
		runner._process(0.5)


func _run() -> void:
	print("== METROPO test_visual_modes ==")
	var main: Node = (load(MAIN_SCENE) as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var runner: SimulationRunner = main.get_node("SimulationRunner") as SimulationRunner
	_check(runner != null and runner.sim != null, "main scene starts a simulation")
	_check(runner.controller == null, "starts in manual mode")
	var has_policy: bool = FileAccess.file_exists(ProjectSettings.globalize_path(POLICY))
	var expected: Array[String] = ["FixedTimeController", "ActuatedController"]
	expected.append("PolicyController" if has_policy else "(none: policy file missing)")
	var seen: Array[String] = []
	for i: int in 3:
		_press_c()
		await process_frame
		await process_frame
		seen.append(runner.controller.get_class() if runner.controller == null else str(runner.controller.get_script().get_global_name()))
		if runner.controller != null:
			var before: int = runner.sim.exited
			_drive(runner, 240.0)
			_check(runner.sim.exited > before, "mode %d (%s) moves vehicles through the junction" % [i + 1, seen[i]])
	_check(seen[0] == "FixedTimeController" and seen[1] == "ActuatedController", "C cycles manual -> fixed_time -> actuated")
	if has_policy:
		_check(seen[2] == "PolicyController", "third press selects the trained policy (policy file present)")
	else:
		_check(runner.controller == null, "no policy file: third press falls back to manual (policy mode NOT exercised)")
		print("  NOTE  experiments/policies/ppo_policy.json missing: policy mode untested here")
	_press_c()
	await process_frame
	_check(runner.sim.collisions == 0, "no collisions while cycling modes")
	print("== %d checks, %d failed ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
