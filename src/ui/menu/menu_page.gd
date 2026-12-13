class_name MenuPage
extends PanelContainer
## One page of a menu (E16): a title, an optional note and a column of controls,
## scrolling when it's long. Every control is reachable by focus, so a controller (or
## the arrow keys) drives it; MenuStack shows one page at a time and goes back on
## Cancel (B, Esc).

## Called instead of going back a page when Cancel is pressed, if set.
var on_cancel: Callable = Callable()
## The control focused when the page was left, to come back to.
var last_focus: Control = null

var title: Label
var note: Label
var items: VBoxContainer
var _scroll: ScrollContainer


func _init(page_title: String = "", page_note: String = "") -> void:
	name = page_title.to_pascal_case() if not page_title.is_empty() else "Page"
	theme = MenuTheme.get_theme()
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2(600.0, 0.0)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	title = Label.new()
	title.text = page_title
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	note = Label.new()
	note.text = page_note
	note.visible = not page_note.is_empty()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_color_override("font_color", MenuTheme.DIM)
	note.add_theme_font_size_override("font_size", 17)
	column.add_child(note)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.custom_minimum_size = Vector2(0.0, 0.0)
	column.add_child(_scroll)
	items = VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", 8)
	_scroll.add_child(items)


func set_note(text: String) -> void:
	note.text = text
	note.visible = not text.is_empty()


func add_button(text: String, on_press: Callable, enabled: bool = true) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.disabled = not enabled
	button.focus_mode = Control.FOCUS_ALL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.pressed.connect(on_press)
	items.add_child(button)
	return button


func add_label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", MenuTheme.DIM)
	items.add_child(label)
	return label


## A 0-100% slider; `on_change` gets 0 to 1.
func add_slider(text: String, value: float, on_change: Callable) -> HSlider:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var label: Label = Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(150.0, 0.0)
	row.add_child(label)
	var slider: HSlider = HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 5.0
	slider.value = roundf(value * 100.0)
	slider.focus_mode = Control.FOCUS_ALL
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(0.0, 28.0)
	row.add_child(slider)
	var shown: Label = Label.new()
	shown.custom_minimum_size = Vector2(64.0, 0.0)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shown.text = "%d%%" % roundi(slider.value)
	row.add_child(shown)
	slider.value_changed.connect(func(v: float) -> void:
		shown.text = "%d%%" % roundi(v)
		on_change.call(v / 100.0))
	items.add_child(row)
	return slider


func add_toggle(text: String, on: bool, on_toggle: Callable) -> CheckButton:
	var toggle: CheckButton = CheckButton.new()
	toggle.text = text
	toggle.button_pressed = on
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.toggled.connect(on_toggle)
	items.add_child(toggle)
	return toggle


## The first enabled control, where focus starts.
func first_focus() -> Control:
	return _first_focusable(items)


func focus() -> void:
	_wrap_focus()
	var target: Control = last_focus if last_focus != null and is_instance_valid(last_focus) and last_focus.is_visible_in_tree() else first_focus()
	if target != null:
		target.grab_focus()


## Up from the first control goes to the last, and down from the last to the first.
func _wrap_focus() -> void:
	var column: Array[Control] = []
	for child: Node in items.get_children():
		var control: Control = child as Control
		if control != null and control.visible and control.focus_mode == Control.FOCUS_ALL:
			column.append(control)
	if column.size() < 2:
		return
	column[0].focus_neighbor_top = column[0].get_path_to(column[-1])
	column[-1].focus_neighbor_bottom = column[-1].get_path_to(column[0])


func _first_focusable(node: Node) -> Control:
	for child: Node in node.get_children():
		var control: Control = child as Control
		if control == null or not control.visible:
			continue
		var button: BaseButton = control as BaseButton
		if control.focus_mode == Control.FOCUS_ALL and (button == null or not button.disabled):
			return control
		var inner: Control = _first_focusable(control)
		if inner != null:
			return inner
	return null


func _process(_delta: float) -> void:
	# Lists grow to the screen, then scroll.
	var room: float = get_viewport_rect().size.y * 0.62
	_scroll.custom_minimum_size.y = minf(items.get_combined_minimum_size().y, room)
