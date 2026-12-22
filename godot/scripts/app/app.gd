class_name MetropoApp
extends Node
## Application shell: startup screen <-> running session. Options after `--` on the command
## line (see SessionConfig.apply_arguments) start a session directly.

const SETTINGS: String = "user://settings.cfg"
const SAVED: Array[String] = ["mouse_sensitivity", "fly_speed_mps", "high_quality"]

var config: AppConfig
var session: SessionConfig
var settings: Dictionary = {}
var screen: StartScreen
var running: CitySession


func _ready() -> void:
	config = AppConfig.load_file()
	if not config.errors.is_empty():
		push_error("; ".join(config.errors))
		get_tree().quit(1)
		return
	session = SessionConfig.create(config)
	settings = config.camera.duplicate()
	var stored := ConfigFile.new()
	if stored.load(SETTINGS) == OK:
		for key: String in SAVED:
			settings[key] = stored.get_value("camera", key, settings[key])
	var errors: Array[String] = []
	var direct: bool = session.apply_arguments(OS.get_cmdline_user_args(), errors)
	show_start_screen()
	if direct:
		if errors.is_empty():
			start_session()
		else:
			screen.show_errors(errors)


func show_start_screen() -> void:
	if running != null:
		remove_child(running)
		running.queue_free()
		running = null
	screen = StartScreen.new()
	screen.name = "StartScreen"
	add_child(screen)
	screen.setup(session, settings)
	screen.start_pressed.connect(start_session)
	screen.quit_pressed.connect(get_tree().quit)


func start_session() -> void:
	_save_settings()
	var s := CitySession.new()
	s.name = "Session"
	add_child(s)
	var errors: Array[String] = s.start(session, settings)
	if not errors.is_empty():
		remove_child(s)
		s.free()
		screen.show_errors(errors)
		return
	running = s
	s.leave_requested.connect(show_start_screen)
	screen.queue_free()
	screen = null


func _save_settings() -> void:
	var f := ConfigFile.new()
	for key: String in SAVED:
		f.set_value("camera", key, settings[key])
	f.save(SETTINGS)
