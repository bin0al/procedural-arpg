class_name MenuStack
extends Control
## Shows menu pages one at a time, centred over a dimmed screen (E16). push() opens a
## page and focuses its first control; Cancel (B, Esc) goes back a page and puts focus
## back where it was. Popping the last page emits `emptied`. Focus never gets lost: a
## direction pressed with nothing focused focuses the page again.

signal emptied

var dim: ColorRect
var _pages: Array[MenuPage] = []
var _holder: CenterContainer


func _init() -> void:
	name = "Menus"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = MenuTheme.get_theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	dim = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_holder = CenterContainer.new()
	_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_holder)
	visible = false


func top() -> MenuPage:
	return null if _pages.is_empty() else _pages.back()


func depth() -> int:
	return _pages.size()


func push(page: MenuPage) -> void:
	var current: MenuPage = top()
	if current != null:
		var focused: Control = get_viewport().gui_get_focus_owner()
		current.last_focus = focused if focused != null and current.is_ancestor_of(focused) else null
		current.visible = false
	_pages.append(page)
	_holder.add_child(page)
	visible = true
	page.focus.call_deferred()


## Goes back a page; the last one empties the stack.
func pop() -> void:
	var page: MenuPage = _pages.pop_back() as MenuPage
	if page != null:
		page.queue_free()
	var current: MenuPage = top()
	if current == null:
		visible = false
		emptied.emit()
		return
	current.visible = true
	current.focus.call_deferred()


## Replaces the top page (a step that shouldn't be gone back to).
func replace(page: MenuPage) -> void:
	var old: MenuPage = _pages.pop_back() as MenuPage
	if old != null:
		old.queue_free()
	push(page)


## Back to the first page.
func pop_to_root() -> void:
	while _pages.size() > 1:
		(_pages.pop_back() as MenuPage).queue_free()
	if top() != null:
		top().visible = true
		top().focus.call_deferred()


func clear() -> void:
	for page: MenuPage in _pages:
		page.queue_free()
	_pages.clear()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible or top() == null or event.is_echo() or not event.is_pressed():
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		var page: MenuPage = top()
		if page.on_cancel.is_valid():
			page.on_cancel.call()
		else:
			Sfx.play("ui.press")
			pop()
		return
	var lost: bool = get_viewport().gui_get_focus_owner() == null
	for action: StringName in [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_accept"]:
		if lost and event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			top().focus()
			return
