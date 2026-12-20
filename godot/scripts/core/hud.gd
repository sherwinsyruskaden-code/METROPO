class_name Hud
extends CanvasLayer
## Minimal on-screen text: current view, FPS (refreshed twice a second) and controls.

const CONTROLS_TEXT: String = "[1] City Overview   [2] Intersection   [3] Inspection   [Tab] Next view   [O] Lane overlay   [Esc] Quit"
const LEGEND_TEXT: String = "Overlay: green = straight, orange = left turn, blue = right turn, grey = lane centre line"

var _view_name: String = ""

@onready var _label: Label = $Label
@onready var _timer: Timer = $FpsTimer


func _ready() -> void:
	_timer.timeout.connect(_refresh)
	_refresh()


func show_viewpoint(view_name: String) -> void:
	_view_name = view_name
	_refresh()


func _refresh() -> void:
	_label.text = "METROPO  |  View: %s  |  %d FPS\n%s\n%s" % [
			_view_name, int(Engine.get_frames_per_second()), CONTROLS_TEXT, LEGEND_TEXT]
