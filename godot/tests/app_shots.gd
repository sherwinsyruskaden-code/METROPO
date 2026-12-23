extends SceneTree
## Screenshots of a running session (needs a window):
## godot --path godot --script res://tests/app_shots.gd -- --out=<dir> --name=<prefix>
## [session options] [--views=start,overview,intersection,street,top,follow] [--warm=150]
## The README images: --out=<repo>/docs/images --jpg (names: see docs/REPRODUCE.md)

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = ""
	var prefix: String = "app"
	var warm: float = 150.0
	var jpg: bool = false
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
		elif a == "--jpg":
			jpg = true
	var config: SessionConfig = SessionConfig.create(AppConfig.load_file())
	var errors: Array[String] = []
	config.apply_arguments(OS.get_cmdline_user_args(), errors)
	if views[0] == "start":
		var app: MetropoApp = (load("res://scenes/app/app.tscn") as PackedScene).instantiate()
		root.add_child(app)
		if app.screen == null:
			print("--views=start takes no session options: they skip the startup screen")
			quit(1)
			return
		app.screen.choose("controller", "shared_ppo")
		await create_timer(1.0).timeout
		_save(out, prefix, "start", jpg)
		quit(0)
		return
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
		_save(out, prefix, v, jpg)
	quit(0)


func _save(out: String, prefix: String, view: String, jpg: bool) -> void:
	var image: Image = root.get_texture().get_image()
	var path: String = out.path_join("%s_%s" % [prefix, view])
	if jpg:
		image.save_jpg(path + ".jpg", 0.85)
	else:
		image.save_png(path + ".png")
