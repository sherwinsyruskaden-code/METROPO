extends SceneTree
## Screenshots of the startup screen and a running session (needs a window):
## godot --path godot --script res://tests/app_shots.gd -- --out=<dir>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0].trim_prefix("--out=")
	var app: MetropoApp = (load("res://scenes/app/app.tscn") as PackedScene).instantiate()
	root.add_child(app)
	await _shot(out, "app_start")
	app.screen.choose("controller", "mappo")
	app.screen.choose("density", "custom")
	await _shot(out, "app_start_problem")
	app.screen.choose("controller", "actuated")
	app.screen.choose("density", "medium")
	app.start_session()
	var s: CitySession = app.running
	for i: int in 1500:
		s.runner.step()
	await _shot(out, "app_overview")
	s.choose_view(CityCamera.Mode.FOLLOW)
	s.choose_controller("manual")
	for i: int in 80:
		await process_frame
	await _shot(out, "app_follow")
	quit(0)


func _shot(out: String, shot_name: String) -> void:
	for i: int in 20:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join(shot_name + ".png"))
