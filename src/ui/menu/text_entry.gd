class_name TextEntry
extends MenuPage
## Typing with a controller (E16): an on-screen keyboard page for names and join codes.
## The keyboard types straight in too (Backspace deletes, Enter is Done, Ctrl+V
## pastes), when `keyboard` is true: in game only the player whose menu it is types.

enum Kind {NAME, CODE}

## Join codes are Crockford base32 (Q21): no I, L, O or U.
const CODE_KEYS: String = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const NAME_KEYS: String = "abcdefghijklmnopqrstuvwxyz0123456789-'"
const CODE_GROUP: int = 4

var kind: Kind
var max_length: int
var text: String = ""
## (text) -> an error to show, or "" when it's fine.
var validate: Callable = Callable()
## (text) when Done is pressed and it's valid.
var on_done: Callable = Callable()
## Whether this machine's keyboard types here.
var keyboard: bool = true

var _shown: Label
var _keys: Array[Button] = []
var _upper: bool = true
var _done: Button


func _init(page_title: String, entry_kind: Kind, length: int, start_text: String = "", page_note: String = "") -> void:
	super(page_title, page_note)
	kind = entry_kind
	max_length = length
	text = start_text
	custom_minimum_size = Vector2(640.0, 0.0)
	_shown = Label.new()
	_shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shown.add_theme_font_size_override("font_size", 28)
	_shown.add_theme_color_override("font_color", MenuTheme.FOCUS)
	items.add_child(_shown)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 8 if kind == Kind.CODE else 10
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	items.add_child(grid)
	var keys: String = CODE_KEYS if kind == Kind.CODE else NAME_KEYS
	for character: String in keys:
		var key: Button = Button.new()
		key.custom_minimum_size = Vector2(48.0, 44.0)
		key.focus_mode = Control.FOCUS_ALL
		key.alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.set_meta(&"character", character)
		key.pressed.connect(func() -> void: _type(_cased(key.get_meta(&"character") as String)))
		grid.add_child(key)
		_keys.append(key)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	items.add_child(row)
	if kind == Kind.NAME:
		_row_button(row, "Space", func() -> void: _type(" "))
		_row_button(row, "Aa", func() -> void:
			_upper = not _upper
			_refresh())
	else:
		_row_button(row, "Paste", _paste).visible = not OS.has_feature("web")
	_row_button(row, "Delete", _delete)
	_done = _row_button(row, "Done", _submit)
	_refresh()


func _row_button(row: HBoxContainer, label: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_ALL
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	row.add_child(button)
	return button


func _cased(character: String) -> String:
	return character.to_upper() if _upper else character


func _type(character: String) -> void:
	if text.length() >= max_length:
		return
	if kind == Kind.CODE:
		character = character.to_upper()
		if not CODE_KEYS.contains(character):
			return
	elif character == " " and (text.is_empty() or text.ends_with(" ")):
		return
	text += character
	if kind == Kind.NAME:
		_upper = character == " "
	_refresh()


func _delete() -> void:
	text = text.left(-1)
	if kind == Kind.NAME:
		_upper = text.is_empty() or text.ends_with(" ")
	_refresh()


func _paste() -> void:
	for character: String in DisplayServer.clipboard_get():
		_type(character)


## The text as typed; a code comes back in its groups, as codes are shown.
func value() -> String:
	if kind == Kind.NAME:
		return text.strip_edges()
	var groups: PackedStringArray = PackedStringArray()
	for i: int in range(0, text.length(), CODE_GROUP):
		groups.append(text.substr(i, CODE_GROUP))
	return "-".join(groups)


func _submit() -> void:
	var problem: String = validate.call(value()) if validate.is_valid() else ""
	if value().is_empty():
		problem = "Type something first"
	if not problem.is_empty():
		set_note(problem)
		return
	if on_done.is_valid():
		on_done.call(value())


func _refresh() -> void:
	_shown.text = (value() if not text.is_empty() else "") + ("_" if text.length() < max_length else "")
	for key: Button in _keys:
		key.text = _cased(key.get_meta(&"character") as String)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not keyboard or not is_visible_in_tree() or key == null or not key.pressed:
		return
	if key.keycode == KEY_V and key.is_command_or_control_pressed():
		_paste()
	elif key.keycode == KEY_BACKSPACE:
		_delete()
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		_submit()
	elif key.unicode >= 32 and key.unicode != 127 and not key.is_command_or_control_pressed():
		var character: String = String.chr(key.unicode)
		var allowed: String = CODE_KEYS if kind == Kind.CODE else NAME_KEYS + NAME_KEYS.to_upper() + " "
		if not allowed.contains(character.to_upper() if kind == Kind.CODE else character):
			return
		_type(character.to_upper() if kind == Kind.NAME and _upper else character)
	else:
		return
	get_viewport().set_input_as_handled()
