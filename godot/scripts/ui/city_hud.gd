class_name CityHud
extends CanvasLayer
## Heads-up display of a running session. Shows what the runner reports and emits one
## signal per command; it changes neither the simulation nor the camera itself.

signal pause_pressed
signal speed_pressed(direction: int)
signal restart_pressed
signal menu_pressed
signal controller_chosen(kind: String)
signal density_changed(scale: float)
signal view_chosen(mode: int)
signal junction_step(step: int)
signal follow_step(step: int)
signal phase_pressed
signal time_pressed

const REFRESH_S: float = 0.25
const HELP: String = "Move  W A S D, Space up, Ctrl down (fast), Shift faster\nLook  hold right mouse button\nWheel  flying speed, or distance when following\nFollow  click a vehicle, , and . for others, F for free\nViews  1 overview, 2 junction, 3 street, 4 top, Tab next junction\nK  pause      [ and ]  speed      R  restart\nC  next controller      P  next phase (manual)\n- and =  density      T  time of day      B  signal bars\nH  hide this display      Esc  startup screen"

var _values: Dictionary = {}
var _title: Label
var _controller: OptionButton
var _controller_ids: Array[String] = []
var _pause: Button
var _speed: Label
var _density: HSlider
var _density_text: Label
var _views: Array[Button] = []
var _map: NetworkMap
var _map_text: Label
var _phase: Button
var _toast: PanelContainer
var _toast_text: Label
var _toast_left_s: float = 0.0
var _follow: PanelContainer
var _follow_text: Label
var _help: PanelContainer
var _timer_s: float = 0.0
var _root: Control


func build(session: SessionConfig, city: CityNetwork) -> void:
	_root = Control.new()
	_root.theme = UiKit.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_status(city)
	_build_map(city)
	_build_bar(session)
	_build_messages()
	_no_focus(_root)


func _place(c: Control, preset: int, offset: Vector2) -> void:
	_root.add_child(c)
	c.set_anchors_and_offsets_preset(preset)
	c.grow_horizontal = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN][int(c.anchor_left * 2.0)]
	c.grow_vertical = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN][int(c.anchor_top * 2.0)]
	c.position += offset


func _build_status(city: CityNetwork) -> void:
	var panel := PanelContainer.new()
	_title = UiKit.label("", 26, UiKit.PAINT, 600)
	_values["clock"] = _title
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 3)
	for row: Array in [["vehicles", "Vehicles"], ["waiting", "Waiting"], ["queue", "Average queue"], ["throughput", "Throughput"],
			["travel", "Average travel time"], ["collisions", "Collisions"], ["fps", "Frames per second"]]:
		grid.add_child(UiKit.label(row[1], 14, UiKit.MUTED))
		var v: Label = UiKit.label("", 15, UiKit.PAINT, 600)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.custom_minimum_size.x = 96
		grid.add_child(v)
		_values[row[0]] = v
	panel.add_child(UiKit.line([UiKit.label(city.title, 14, UiKit.YELLOW), _title, grid], 6, true))
	panel.tooltip_text = "Throughput and travel time cover the last 5 minutes. A vehicle is waiting below 0.5 m/s."
	_place(panel, Control.PRESET_TOP_LEFT, Vector2(16, 16))


func _build_map(city: CityNetwork) -> void:
	var panel := PanelContainer.new()
	_map = NetworkMap.new()
	_map.show_city(city)
	var b: Rect2 = city.bounds()
	_map.custom_minimum_size = Vector2(250, clampf(250.0 * b.size.y / b.size.x, 110.0, 250.0))
	_map_text = UiKit.label("", 14)
	_phase = UiKit.button("Next phase", func() -> void: phase_pressed.emit(), "Manual signals (P)")
	panel.add_child(UiKit.line([_map, _map_text, _phase], 8, true))
	panel.tooltip_text = "Bars show the queue on each approach, green to red. The mark on a junction shows who has green. The blue arrow is you."
	_place(panel, Control.PRESET_TOP_RIGHT, Vector2(-16, 16))


func _build_bar(session: SessionConfig) -> void:
	_pause = UiKit.button("Pause", func() -> void: pause_pressed.emit(), "K")
	_pause.custom_minimum_size.x = 78
	_speed = UiKit.label("1x", 16, UiKit.PAINT, 600)
	_speed.custom_minimum_size.x = 40
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controller = OptionButton.new()
	for id: String in session.app.controllers:
		var entry: Dictionary = session.app.controllers[id]
		if session.app.is_learned(id) and session.app.policy_entry(id, session.network_id).is_empty():
			continue
		_controller.add_item(entry["title"])
		_controller_ids.append(id)
	_controller.tooltip_text = "Signal controller of every junction (C)"
	_controller.item_selected.connect(func(i: int) -> void: controller_chosen.emit(_controller_ids[i]))
	_density = HSlider.new()
	_density.min_value = 0.0
	_density.max_value = 3.0
	_density.step = 0.1
	_density.custom_minimum_size = Vector2(120, 20)
	_density.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_density.tooltip_text = "Traffic arriving, relative to Medium (- and =)"
	_density.value_changed.connect(func(v: float) -> void: density_changed.emit(v))
	_density_text = UiKit.label("", 15)
	_density_text.custom_minimum_size.x = 92
	var row1: BoxContainer = UiKit.line([_pause,
			UiKit.button("−", func() -> void: speed_pressed.emit(-1), "Slower ("+"[)"), _speed,
			UiKit.button("+", func() -> void: speed_pressed.emit(1), "Faster (])"),
			UiKit.button("Restart", func() -> void: restart_pressed.emit(), "Same traffic from the start (R)"),
			UiKit.spacer(10), _controller, UiKit.spacer(10), _density_text, _density, UiKit.spacer(10),
			UiKit.button("Time of day", func() -> void: time_pressed.emit(), "Day, sunset, night (T)"),
			UiKit.button("Keys", toggle_help), UiKit.button("Menu", func() -> void: menu_pressed.emit(), "Startup screen (Esc)")])
	var row2: BoxContainer = UiKit.line([])
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	for m: Array in [[CityCamera.Mode.OVERVIEW, "Overview"], [CityCamera.Mode.INTERSECTION, "Intersection"], [CityCamera.Mode.STREET, "Street"],
			[CityCamera.Mode.TOP, "Top-down"], [CityCamera.Mode.FREE, "Free"], [CityCamera.Mode.FOLLOW, "Follow a vehicle"]]:
		var mode: int = m[0]
		var b: Button = UiKit.button(m[1], func() -> void: view_chosen.emit(mode))
		b.toggle_mode = true
		b.set_meta("mode", mode)
		_views.append(b)
		row2.add_child(b)
	row2.add_child(UiKit.button("Next junction", func() -> void: junction_step.emit(1), "Tab"))
	var panel := PanelContainer.new()
	panel.add_child(UiKit.line([row2, row1], 8, true))
	_place(panel, Control.PRESET_CENTER_BOTTOM, Vector2(0, -16))


func _build_messages() -> void:
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", UiKit.box(UiKit.YELLOW, 6, Vector2(18, 10)))
	_toast_text = UiKit.label("", 17, Color(0.09, 0.08, 0.02), 600)
	_toast_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_child(_toast_text)
	_toast.visible = false
	_place(_toast, Control.PRESET_CENTER_TOP, Vector2(0, 22))
	_follow = PanelContainer.new()
	_follow_text = UiKit.label("", 15)
	_follow_text.custom_minimum_size.x = 230
	_follow.add_child(UiKit.line([_follow_text, UiKit.line([UiKit.button("Previous", func() -> void: follow_step.emit(-1), "Comma"),
			UiKit.button("Next", func() -> void: follow_step.emit(1), "Full stop"),
			UiKit.button("Release", func() -> void: view_chosen.emit(CityCamera.Mode.FREE), "F")])], 8, true))
	_follow.visible = false
	_place(_follow, Control.PRESET_CENTER_LEFT, Vector2(16, 60))
	_help = PanelContainer.new()
	_help.add_child(UiKit.label(HELP, 15))
	_help.visible = false
	_place(_help, Control.PRESET_CENTER_RIGHT, Vector2(-16, 60))


## Buttons must not swallow keys such as Space (fly up), so nothing in the HUD takes focus.
func _no_focus(c: Control) -> void:
	c.focus_mode = Control.FOCUS_NONE
	for k: Node in c.get_children():
		if k is Control:
			_no_focus(k as Control)


# -------------------------------------------------------------------------- updates

func toggle_help() -> void:
	_help.visible = not _help.visible


func toggle_visible() -> void:
	_root.visible = not _root.visible


func toast(text: String, bad: bool = false) -> void:
	(_toast.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = UiKit.RED if bad else UiKit.YELLOW
	_toast_text.text = text
	_toast.reset_size()
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_left_s = 6.0 if bad else 3.0


func show_mode(mode: int) -> void:
	for b: Button in _views:
		b.set_pressed_no_signal(int(b.get_meta("mode")) == mode)
	_follow.visible = mode == CityCamera.Mode.FOLLOW


func show_controller(kind: String) -> void:
	_controller.select(_controller_ids.find(kind))
	_phase.visible = kind == "manual"


func controller_ids() -> Array[String]:
	return _controller_ids


func value(key: String) -> String:
	return (_values[key] as Label).text


## Called every frame; the texts themselves change four times a second.
func update(runner: CityRunner, camera: CityCamera, delta: float) -> void:
	_map.show_viewer(camera.global_transform)
	if _toast.visible:
		_toast_left_s -= delta
		_toast.modulate.a = clampf(_toast_left_s * 2.0, 0.0, 1.0)
		_toast.visible = _toast_left_s > 0.0
	_timer_s -= delta
	if _timer_s <= 0.0:
		_timer_s = REFRESH_S
		refresh(runner, camera)


func refresh(runner: CityRunner, camera: CityCamera) -> void:
	var s: Dictionary = runner.stats()
	var t: int = int(s["time_s"])
	(_values["clock"] as Label).text = "%d:%02d:%02d%s" % [t / 3600, t / 60 % 60, t % 60, "  paused" if runner.paused else ""]
	(_values["vehicles"] as Label).text = str(s["vehicles"])
	(_values["waiting"] as Label).text = "%d" % s["waiting"] + (" + %d outside" % s["outside"] if int(s["outside"]) > 0 else "")
	(_values["queue"] as Label).text = "%.1f per road" % s["mean_queue"]
	(_values["throughput"] as Label).text = "%d veh/h" % roundi(s["throughput_vph"])
	(_values["travel"] as Label).text = "%.0f s" % s["mean_travel_s"] if float(s["mean_travel_s"]) >= 0.0 else "no exits yet"
	(_values["collisions"] as Label).text = str(s["collisions"])
	(_values["fps"] as Label).text = str(int(Engine.get_frames_per_second()))
	_pause.text = "Resume" if runner.paused else "Pause"
	_speed.text = "%sx" % str(runner.speed()).trim_suffix(".0")
	_speed.add_theme_color_override("font_color", UiKit.PAINT if runner.keeping_up else UiKit.RED)
	_speed.tooltip_text = "" if runner.keeping_up else "This computer cannot simulate that fast, so time runs slower."
	_density.set_value_no_signal(runner.sim.demand_scale)
	_density_text.text = "Density %.1fx" % runner.sim.demand_scale
	var k: int = camera.nearest_junction()
	var js: Array[Dictionary] = runner.junction_stats()
	_map.show_state(js, k)
	var queues: Dictionary = js[k]["queues"]
	_map_text.text = "%s: %s, %d s\nQueues  N %d   E %d   S %d   W %d" % [js[k]["id"], CityRunner.phase_title(js[k]["phase"]),
			int(js[k]["seconds"]), queues["N"], queues["E"], queues["S"], queues["W"]]


func show_vehicle(v: SimVehicle) -> void:
	if v == null:
		return
	var doing: String = "Waiting" if v.v < TrafficSim.MOVING_SPEED_MPS else ("Braking" if v.a < -0.7 else ("Accelerating" if v.a > 0.4 else "Driving"))
	var left: int = 0
	var next: String = "leaving the city"
	for i: int in range(v.route_index, v.route.size()):
		if i % 2 == 1:
			if left == 0:
				next = "straight on" if v.route[i].connection.movement == "straight" else "turning %s" % v.route[i].connection.movement
			left += 1
	_follow_text.text = "%s %d\n%s at %d km/h\nNext: %s\nJunctions ahead: %d" % [v.type.capitalize(), v.id, doing, roundi(v.v * 3.6), next, left]
