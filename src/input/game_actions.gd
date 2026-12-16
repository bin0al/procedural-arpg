class_name GameActions
extends RefCounted
## Gameplay actions and their default bindings: the D1 control scheme
## (docs/systems/combat.md, Controls). Gamepad actions are named by button position, not
## label, so a Nintendo-layout pad keeps the same physical layout; ControlScheme gives
## them meaning. Installed from code so the defaults read in one place and tests install
## the same set. Player rebinding comes later (docs/systems/ui.md).
##
## Keyboard+mouse is a draft (Proposed): WASD move, mouse aims, left and right mouse
## for the weapon functions, Q swaps, Shift is the modifier, 1/2 are skills 1-2 (3-6 on
## their own keys or Shift+1/2/E/M), E interacts, M opens the map, R/F/C/V are the
## D-pad items, Tab and Escape are Start and Select.

const MOVE_LEFT: StringName = &"move_left"
const MOVE_RIGHT: StringName = &"move_right"
const MOVE_UP: StringName = &"move_up"
const MOVE_DOWN: StringName = &"move_down"
const AIM_LEFT: StringName = &"aim_left"
const AIM_RIGHT: StringName = &"aim_right"
const AIM_UP: StringName = &"aim_up"
const AIM_DOWN: StringName = &"aim_down"
## R2.
const PRIMARY: StringName = &"weapon_primary"
## L2.
const SECONDARY: StringName = &"weapon_secondary"
## R1.
const SWAP_WEAPON: StringName = &"swap_weapon"
## L1, held.
const MODIFIER: StringName = &"modifier"
## Face buttons by position (X, Y, A, B on an Xbox pad).
const FACE_WEST: StringName = &"face_west"
const FACE_NORTH: StringName = &"face_north"
const FACE_SOUTH: StringName = &"face_south"
const FACE_EAST: StringName = &"face_east"
const DPAD_UP: StringName = &"dpad_up"
const DPAD_LEFT: StringName = &"dpad_left"
const DPAD_DOWN: StringName = &"dpad_down"
const DPAD_RIGHT: StringName = &"dpad_right"
## Start.
const MENU: StringName = &"menu"
## Select.
const VIEW: StringName = &"view"
## R3 and L3: pressing the sticks in.
const RIGHT_STICK_PRESS: StringName = &"right_stick_press"
const LEFT_STICK_PRESS: StringName = &"left_stick_press"
## Keyboard-only keys for skills 3-6; a gamepad reaches them through the modifier.
const SKILL_3_KEY: StringName = &"skill_3_key"
const SKILL_4_KEY: StringName = &"skill_4_key"
const SKILL_5_KEY: StringName = &"skill_5_key"
const SKILL_6_KEY: StringName = &"skill_6_key"

const STICK_DEADZONE: float = 0.2
## Low on purpose: ControlScheme applies the aim stick's real deadzone radially.
const AIM_DEADZONE: float = 0.05
const TRIGGER_DEADZONE: float = 0.25
const BUTTON_DEADZONE: float = 0.5
## InputMap device value meaning "any device".
const ALL_DEVICES: int = -1


static func all() -> Array[StringName]:
	return [
		MOVE_LEFT, MOVE_RIGHT, MOVE_UP, MOVE_DOWN,
		AIM_LEFT, AIM_RIGHT, AIM_UP, AIM_DOWN,
		PRIMARY, SECONDARY, SWAP_WEAPON, MODIFIER,
		FACE_WEST, FACE_NORTH, FACE_SOUTH, FACE_EAST,
		DPAD_UP, DPAD_LEFT, DPAD_DOWN, DPAD_RIGHT,
		MENU, VIEW, RIGHT_STICK_PRESS, LEFT_STICK_PRESS,
		SKILL_3_KEY, SKILL_4_KEY, SKILL_5_KEY, SKILL_6_KEY,
	]


## Adds every action that isn't already in the InputMap, and the menus' gamepad
## buttons (install_ui). Safe to call repeatedly.
static func install() -> void:
	install_ui()
	_add(MOVE_LEFT, STICK_DEADZONE, [_axis(JOY_AXIS_LEFT_X, -1.0), _key(KEY_A)])
	_add(MOVE_RIGHT, STICK_DEADZONE, [_axis(JOY_AXIS_LEFT_X, 1.0), _key(KEY_D)])
	_add(MOVE_UP, STICK_DEADZONE, [_axis(JOY_AXIS_LEFT_Y, -1.0), _key(KEY_W)])
	_add(MOVE_DOWN, STICK_DEADZONE, [_axis(JOY_AXIS_LEFT_Y, 1.0), _key(KEY_S)])
	_add(AIM_LEFT, AIM_DEADZONE, [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add(AIM_RIGHT, AIM_DEADZONE, [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add(AIM_UP, AIM_DEADZONE, [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add(AIM_DOWN, AIM_DEADZONE, [_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_add(PRIMARY, TRIGGER_DEADZONE, [_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0), _mouse(MOUSE_BUTTON_LEFT)])
	_add(SECONDARY, TRIGGER_DEADZONE, [_axis(JOY_AXIS_TRIGGER_LEFT, 1.0), _mouse(MOUSE_BUTTON_RIGHT)])
	_add(SWAP_WEAPON, BUTTON_DEADZONE, [_button(JOY_BUTTON_RIGHT_SHOULDER), _key(KEY_Q)])
	_add(MODIFIER, BUTTON_DEADZONE, [_button(JOY_BUTTON_LEFT_SHOULDER), _key(KEY_SHIFT)])
	_add(FACE_WEST, BUTTON_DEADZONE, [_button(JOY_BUTTON_X), _key(KEY_1)])
	_add(FACE_NORTH, BUTTON_DEADZONE, [_button(JOY_BUTTON_Y), _key(KEY_2)])
	_add(FACE_SOUTH, BUTTON_DEADZONE, [_button(JOY_BUTTON_A), _key(KEY_E)])
	_add(FACE_EAST, BUTTON_DEADZONE, [_button(JOY_BUTTON_B), _key(KEY_M)])
	_add(DPAD_UP, BUTTON_DEADZONE, [_button(JOY_BUTTON_DPAD_UP), _key(KEY_R)])
	_add(DPAD_LEFT, BUTTON_DEADZONE, [_button(JOY_BUTTON_DPAD_LEFT), _key(KEY_F)])
	_add(DPAD_DOWN, BUTTON_DEADZONE, [_button(JOY_BUTTON_DPAD_DOWN), _key(KEY_C)])
	_add(DPAD_RIGHT, BUTTON_DEADZONE, [_button(JOY_BUTTON_DPAD_RIGHT), _key(KEY_V)])
	_add(MENU, BUTTON_DEADZONE, [_button(JOY_BUTTON_START), _key(KEY_TAB)])
	_add(VIEW, BUTTON_DEADZONE, [_button(JOY_BUTTON_BACK), _key(KEY_ESCAPE)])
	_add(RIGHT_STICK_PRESS, BUTTON_DEADZONE, [_button(JOY_BUTTON_RIGHT_STICK)])
	_add(LEFT_STICK_PRESS, BUTTON_DEADZONE, [_button(JOY_BUTTON_LEFT_STICK)])
	_add(SKILL_3_KEY, BUTTON_DEADZONE, [_key(KEY_3)])
	_add(SKILL_4_KEY, BUTTON_DEADZONE, [_key(KEY_4)])
	_add(SKILL_5_KEY, BUTTON_DEADZONE, [_key(KEY_5)])
	_add(SKILL_6_KEY, BUTTON_DEADZONE, [_key(KEY_6)])


## Gives Godot's built-in menu actions their gamepad buttons: its defaults let a pad move
## focus (D-pad, left stick) but not choose or go back, since ui_accept and ui_cancel
## are keyboard only. By position, as the game binds: the bottom face button (A on an
## Xbox pad, the same as Interact) chooses and the right one (B) goes back. The menus
## need this before any game starts. Safe to call repeatedly.
static func install_ui() -> void:
	_bind(&"ui_accept", _button(JOY_BUTTON_A))
	_bind(&"ui_cancel", _button(JOY_BUTTON_B))


static func _bind(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for existing: InputEvent in InputMap.action_get_events(action):
		if existing.is_match(event):
			return
	InputMap.action_add_event(action, event)


static func _add(action: StringName, deadzone: float, events: Array[InputEvent]) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, deadzone)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)


static func _axis(axis: JoyAxis, direction: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.device = ALL_DEVICES
	event.axis = axis
	event.axis_value = direction
	return event


static func _button(button: JoyButton) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.device = ALL_DEVICES
	event.button_index = button
	return event


static func _key(keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	return event


static func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	return event
