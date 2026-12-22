class_name UiKit
extends RefCounted
## Colours, fonts and small builders shared by the startup screen and the HUD. The look is
## taken from the road: asphalt panels, paint white text, lane-marking yellow as accent.

const ASPHALT := Color(0.075, 0.080, 0.088, 0.90)
const RAISED := Color(0.150, 0.158, 0.172)
const HOVER := Color(0.205, 0.215, 0.235)
const PAINT := Color(0.94, 0.94, 0.92)
const MUTED := Color(0.64, 0.66, 0.69)
const YELLOW := Color(0.98, 0.76, 0.10)
const RED := Color(1.0, 0.36, 0.30)
const GREEN := Color(0.30, 0.86, 0.50)

static var _theme: Theme


static func box(color: Color, radius: int = 4, pad: Vector2 = Vector2(12, 8)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s


static func font(weight: int = 400) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Noto Sans", "sans-serif"])
	f.font_weight = weight
	return f


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 15
	t.set_color("font_color", "Label", PAINT)
	t.set_stylebox("panel", "PanelContainer", box(ASPHALT, 6, Vector2(14, 12)))
	for type: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, box(RAISED))
		t.set_stylebox("hover", type, box(HOVER))
		t.set_stylebox("pressed", type, box(YELLOW))
		t.set_stylebox("hover_pressed", type, box(YELLOW.lightened(0.15)))
		t.set_stylebox("disabled", type, box(Color(RAISED, 0.35)))
		var focus: StyleBoxFlat = box(Color.TRANSPARENT)
		focus.set_border_width_all(2)
		focus.border_color = YELLOW
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, PAINT)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, Color(0.09, 0.08, 0.02))
		t.set_color("font_hover_pressed_color", type, Color(0.09, 0.08, 0.02))
		t.set_color("font_focus_color", type, PAINT)
		t.set_color("font_disabled_color", type, Color(MUTED, 0.6))
	t.set_stylebox("panel", "PopupMenu", box(Color(0.11, 0.115, 0.125), 4, Vector2(8, 8)))
	t.set_stylebox("hover", "PopupMenu", box(HOVER, 3, Vector2(6, 4)))
	t.set_constant("v_separation", "PopupMenu", 8)
	var groove: StyleBoxFlat = box(Color(0.30, 0.31, 0.33), 2, Vector2(0, 2))
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", box(YELLOW.darkened(0.25), 2, Vector2(0, 2)))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(YELLOW, 2, Vector2(0, 2)))
	t.set_stylebox("normal", "LineEdit", box(RAISED))
	t.set_color("font_color", "LineEdit", PAINT)
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.03, 0.03, 0.035, 0.96), 4, Vector2(10, 6)))
	_theme = t
	return t


static func label(text: String, size: int = 15, color: Color = PAINT, weight: int = 400) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if weight != 400:
		l.add_theme_font_override("font", font(weight))
	return l


static func button(text: String, action: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(action)
	return b


## Row (or column) of children with a gap.
static func line(children: Array, gap: int = 8, vertical: bool = false) -> BoxContainer:
	var c: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	c.add_theme_constant_override("separation", gap)
	for k: Control in children:
		c.add_child(k)
	return c


static func spacer(width: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.x = width
	return c
