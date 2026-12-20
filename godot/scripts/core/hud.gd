class_name Hud
extends CanvasLayer
## Minimal on-screen text: current view, FPS (refreshed twice a second) and controls.

const CONTROLS_TEXT: String = "[1][2][3] Views  [Tab] Next view  [O] Overlay  [C] Controller (manual/fixed/actuated/ppo)  [P] Next phase (manual)  [Space] Pause  [ [ ] ] Sim speed  [Esc] Quit"
const LEGEND_TEXT: String = "Overlay: green = straight, orange = left turn, blue = right turn, grey = lane centre line"

var _view_name: String = ""
var _sim_status: String = ""

@onready var _label: Label = $Label
@onready var _timer: Timer = $FpsTimer


func _ready() -> void:
	_timer.timeout.connect(_refresh)
	_refresh()


func show_sim_status(text: String) -> void:
	_sim_status = text
	_refresh()


func show_viewpoint(view_name: String) -> void:
	_view_name = view_name
	_refresh()


func _refresh() -> void:
	_label.text = "METROPO  |  View: %s  |  %d FPS\n%s\n%s\n%s" % [
			_view_name, int(Engine.get_frames_per_second()), _sim_status, CONTROLS_TEXT, LEGEND_TEXT]
