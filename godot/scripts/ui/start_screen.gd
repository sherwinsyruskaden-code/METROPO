class_name StartScreen
extends Control
## Choose network, controller and traffic, then start. Every option changes what is
## loaded; a choice that cannot run says why and how to fix it.

signal start_pressed
signal quit_pressed

var _session: SessionConfig
var _settings: Dictionary
var _networks: Dictionary = {}       # id -> CityNetwork
var _groups: Dictionary = {}         # "network" / "controller" / "density" -> {id: Button}
var _map: NetworkMap
var _about: Label
var _controller_text: Label
var _density_text: Label
var _rates: Control
var _message: Label
var _start: Button


func setup(session: SessionConfig, settings: Dictionary) -> void:
	_session = session
	_settings = settings
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Color(0.045, 0.048, 0.054)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	for id: String in CityNetwork.list_ids():
		_networks[id] = CityNetwork.load_id(id)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var centre := CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(centre)
	var left: BoxContainer = UiKit.line([_heading(), _network_part(), _controller_part(), _density_part()], 30, true)
	left.custom_minimum_size.x = 640
	centre.add_child(UiKit.line([left, _right_part()], 56))
	_refresh()


func _heading() -> Control:
	return UiKit.line([UiKit.label("METROPO", 46, UiKit.PAINT, 700), UiKit.label("Choose a city, who runs its signals, and how much traffic arrives.", 17, UiKit.MUTED)], 0, true)


func _options(group_name: String, items: Array) -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	var buttons := ButtonGroup.new()
	_groups[group_name] = {}
	for item: Array in items:
		var id: String = item[0]
		var b: Button = UiKit.button(item[1], _choose.bind(group_name, id))
		b.toggle_mode = true
		b.button_group = buttons
		b.add_theme_font_size_override("font_size", 17)
		flow.add_child(b)
		_groups[group_name][id] = b
	return flow


func _part(title: String, children: Array) -> Control:
	var all: Array = [UiKit.label(title, 20, UiKit.PAINT, 600)]
	all.append_array(children)
	return UiKit.line(all, 10, true)


func _note() -> Label:
	var l: Label = UiKit.label("", 15, UiKit.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(640, 42)
	return l


func _network_part() -> Control:
	var items: Array = []
	for id: String in ["single", "corridor3", "grid2x2", "custom"]:
		if _networks.has(id):
			items.append([id, {"single": "Single intersection", "corridor3": "Three-junction corridor", "grid2x2": "2 × 2 grid", "custom": "Custom"}[id]])
	for id: String in _networks:
		if not id in ["single", "corridor3", "grid2x2", "custom"]:
			items.append([id, (_networks[id] as CityNetwork).title])
	return _part("Network", [_options("network", items)])


func _controller_part() -> Control:
	var items: Array = []
	for id: String in _session.app.controllers:
		items.append([id, _session.app.controllers[id]["title"]])
	_controller_text = _note()
	return _part("Signal controller", [_options("controller", items), _controller_text])


func _density_part() -> Control:
	var items: Array = []
	for id: String in _session.app.density:
		items.append([id, _session.app.density[id]["title"]])
	_density_text = _note()
	_density_text.custom_minimum_size.y = 0
	var row: BoxContainer = UiKit.line([], 14)
	for side: Array in [["AP_N", "North"], ["AP_E", "East"], ["AP_S", "South"], ["AP_W", "West"]]:
		var key: String = side[0]
		var box := SpinBox.new()
		box.max_value = 1500
		box.step = 10
		box.value = _session.custom_rates[key]
		box.value_changed.connect(func(v: float) -> void:
			_session.custom_rates[key] = v
			_refresh())
		row.add_child(UiKit.line([UiKit.label(side[1], 14, UiKit.MUTED), box], 4, true))
	_rates = row
	return _part("Traffic", [_options("density", items), _density_text, _rates])


func _right_part() -> Control:
	_map = NetworkMap.new()
	_map.custom_minimum_size = Vector2(400, 300)
	_about = UiKit.label("", 15, UiKit.MUTED)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size = Vector2(400, 64)
	var seed_box := SpinBox.new()
	seed_box.max_value = 99999
	seed_box.value = _session.seed_value
	seed_box.value_changed.connect(func(v: float) -> void: _session.seed_value = int(v))
	seed_box.tooltip_text = "The same seed gives exactly the same arrivals"
	var time_box := OptionButton.new()
	for n: String in SkyView.NAMES:
		time_box.add_item(n)
	time_box.select(_session.time_of_day)
	time_box.item_selected.connect(func(i: int) -> void: _session.time_of_day = i)
	var quality := OptionButton.new()
	quality.add_item("Balanced")
	quality.add_item("High")
	quality.select(int(_settings.get("high_quality", 1)))
	quality.item_selected.connect(func(i: int) -> void: _settings["high_quality"] = i)
	quality.tooltip_text = "High adds bounced light, evening haze and smoother edges"
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 8)
	for row: Array in [["Random seed", seed_box], ["Time of day", time_box], ["Graphics", quality],
			["Mouse sensitivity", _setting("mouse_sensitivity", 0.04, 0.6, 0.02)], ["Flying speed", _setting("fly_speed_mps", 5.0, 100.0, 5.0)]]:
		grid.add_child(UiKit.label(row[0], 15, UiKit.MUTED))
		(row[1] as Control).custom_minimum_size.x = 190
		grid.add_child(row[1])
	_message = UiKit.label("", 15, UiKit.RED)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(400, 0)
	_start = UiKit.button("Start simulation", func() -> void: start_pressed.emit())
	_start.add_theme_font_size_override("font_size", 20)
	for s: String in ["normal", "hover"]:
		_start.add_theme_stylebox_override(s, UiKit.box(UiKit.YELLOW if s == "normal" else UiKit.YELLOW.lightened(0.15), 4, Vector2(26, 12)))
	for c: String in ["font_color", "font_hover_color", "font_focus_color"]:
		_start.add_theme_color_override(c, Color(0.09, 0.08, 0.02))
	return UiKit.line([_map, _about, grid, _message, UiKit.line([_start, UiKit.button("Quit", func() -> void: quit_pressed.emit())], 10)], 20, true)


func _setting(key: String, low: float, high: float, step_value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step_value
	s.value = float(_settings.get(key, low))
	s.custom_minimum_size.y = 24
	s.value_changed.connect(func(v: float) -> void: _settings[key] = v)
	return s


func _choose(group_name: String, id: String) -> void:
	match group_name:
		"network":
			_session.network_id = id
		"controller":
			_session.controller = id
		"density":
			_session.density = id
	_refresh()


## Shows further problems (a failed start) below the options.
func show_errors(errors: Array[String]) -> void:
	_message.text = "\n".join(errors)


func start_enabled() -> bool:
	return not _start.disabled


func message() -> String:
	return _message.text


func choose(group_name: String, id: String) -> void:
	(_groups[group_name][id] as Button).button_pressed = true
	_choose(group_name, id)


func _refresh() -> void:
	if _start == null:
		return
	for pair: Array in [["network", _session.network_id], ["controller", _session.controller], ["density", _session.density]]:
		if (_groups[pair[0]] as Dictionary).has(pair[1]):
			(_groups[pair[0]][pair[1]] as Button).set_pressed_no_signal(true)
	var city: CityNetwork = _networks.get(_session.network_id) as CityNetwork
	if city != null and city.errors.is_empty():
		_map.show_city(city)
		_about.text = city.description
	var app: AppConfig = _session.app
	if app.controllers.has(_session.controller):
		_controller_text.text = app.controllers[_session.controller]["text"]
		var entry: Dictionary = app.policy_entry(_session.controller, _session.network_id)
		if entry.has("note"):
			_controller_text.text += " " + str(entry["note"])
	if app.density.has(_session.density):
		_density_text.text = app.density[_session.density]["text"]
	_rates.visible = _session.density == "custom"
	var problems: Array[String] = _session.problems()
	_message.text = "\n".join(problems)
	_start.disabled = not problems.is_empty()
