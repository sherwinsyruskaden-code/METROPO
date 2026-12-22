extends SceneTree
## Screenshots of a running session (needs a window):
## godot --path godot --script res://tests/app_shots.gd -- --out=<dir> --name=<prefix>
## [session options] [--views=overview,intersection,street,top,follow] [--warm=150]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = ""
	var prefix: String = "app"
	var warm: float = 150.0
	var views: PackedStringArray = ["overview", "intersection", "street", "top", "follow"]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--name="):
			prefix = a.substr(7)
		elif a.begins_with("--warm="):
			warm = float(a.substr(7))
		elif a.begins_with("--views="):
			views = a.substr(8).split(",")
	var config: SessionConfig = SessionConfig.create(AppConfig.load_file())
	var errors: Array[String] = []
	config.apply_arguments(OS.get_cmdline_user_args(), errors)
	var s := CitySession.new()
	root.add_child(s)
	errors.append_array(s.start(config, config.app.camera))
	if not errors.is_empty():
		print(errors)
		quit(1)
		return
	while s.runner.sim.time_s < warm:
		s.runner.step()
	for v: String in views:
		s.choose_view({"overview": 1, "intersection": 2, "street": 3, "top": 4, "follow": 5}[v])
		await create_timer(CityCamera.TRANSITION_S + 0.6).timeout
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [prefix, v]))
	quit(0)
