class_name MenuTheme
extends RefCounted
## The menus' look (E16), built in code: dark translucent panels and buttons, and a
## bright frame on whichever control has focus, since menus are driven by controllers
## first and the player must always see where they are. Placeholder styling until the
## art direction reaches the UI.

const TEXT: Color = Color(0.93, 0.92, 0.88)
const DIM: Color = Color(0.62, 0.62, 0.6)
const FOCUS: Color = Color(1.0, 0.82, 0.35)
const PANEL: Color = Color(0.05, 0.06, 0.07, 0.88)
const BUTTON: Color = Color(0.14, 0.15, 0.17, 0.95)
const BUTTON_HOVER: Color = Color(0.2, 0.21, 0.24, 0.95)

static var _theme: Theme = null


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _make()
	return _theme


static func _make() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font_size = 20
	theme.set_stylebox(&"panel", &"PanelContainer", _box(PANEL, Color.TRANSPARENT, 0, 24))
	for type: StringName in [&"Button", &"CheckButton"]:
		theme.set_stylebox(&"normal", type, _box(BUTTON, Color.TRANSPARENT, 2, 10))
		theme.set_stylebox(&"hover", type, _box(BUTTON_HOVER, Color.TRANSPARENT, 2, 10))
		theme.set_stylebox(&"pressed", type, _box(BUTTON_HOVER, FOCUS, 2, 10))
		theme.set_stylebox(&"hover_pressed", type, _box(BUTTON_HOVER, FOCUS, 2, 10))
		theme.set_stylebox(&"disabled", type, _box(Color(BUTTON, 0.5), Color.TRANSPARENT, 2, 10))
		theme.set_stylebox(&"focus", type, _box(Color.TRANSPARENT, FOCUS, 3, 10))
		theme.set_color(&"font_color", type, TEXT)
		theme.set_color(&"font_hover_color", type, TEXT)
		theme.set_color(&"font_focus_color", type, FOCUS)
		theme.set_color(&"font_pressed_color", type, FOCUS)
		theme.set_color(&"font_hover_pressed_color", type, FOCUS)
		theme.set_color(&"font_disabled_color", type, Color(DIM, 0.6))
	theme.set_stylebox(&"slider", &"HSlider", _box(BUTTON, Color.TRANSPARENT, 0, 0, 6))
	theme.set_stylebox(&"grabber_area", &"HSlider", _box(FOCUS.darkened(0.3), Color.TRANSPARENT, 0, 0, 6))
	theme.set_stylebox(&"grabber_area_highlight", &"HSlider", _box(FOCUS, Color.TRANSPARENT, 0, 0, 6))
	theme.set_stylebox(&"focus", &"HSlider", _box(Color.TRANSPARENT, FOCUS, 3, 4))
	theme.set_color(&"font_color", &"Label", TEXT)
	return theme


static func _box(fill: Color, border: Color, border_width: int, margin: int, height: int = 0) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(4)
	box.content_margin_left = margin * 1.6
	box.content_margin_right = margin * 1.6
	box.content_margin_top = margin * 0.6
	box.content_margin_bottom = margin * 0.6
	if height > 0:
		box.content_margin_top = height / 2.0
		box.content_margin_bottom = height / 2.0
	return box
