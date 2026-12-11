extends GutTest

const LEFT: StringName = &"test_move_left"
const RIGHT: StringName = &"test_move_right"
const ATTACK: StringName = &"test_attack"
const DEADZONE: float = 0.2
## Device value InputMap bindings use for "any device" (not exposed to scripts).
const ALL_DEVICES: int = -1

var players: LocalPlayers


func before_each() -> void:
	_add_action(LEFT, [_axis(JOY_AXIS_LEFT_X, -1.0), _key(KEY_A)])
	_add_action(RIGHT, [_axis(JOY_AXIS_LEFT_X, 1.0), _key(KEY_D)])
	_add_action(ATTACK, [_button(JOY_BUTTON_A), _key(KEY_J)])
	players = LocalPlayers.new([LEFT, RIGHT, ATTACK], 3)


func after_each() -> void:
	for action: StringName in [LEFT, RIGHT, ATTACK]:
		InputMap.erase_action(action)


func test_join_uses_lowest_free_slot_and_rejects_duplicates() -> void:
	var pad: PlayerInput = players.join(1, "guid-a")
	var keyboard: PlayerInput = players.join(LocalPlayers.KEYBOARD_MOUSE)
	assert_eq(pad.slot, 0)
	assert_eq(keyboard.slot, 1)
	assert_null(players.join(1, "guid-a"), "same device can't join twice")
	assert_null(players.join(LocalPlayers.NO_DEVICE), "no-device can't join")
	players.leave(pad)
	assert_eq(players.join(4).slot, 0, "freed slot is reused")


func test_respects_player_limit() -> void:
	for device: int in 3:
		assert_not_null(players.join(device))
	assert_null(players.join(3))
	assert_eq(players.player_count(), 3)


func test_events_only_reach_their_device_owner() -> void:
	var pad_a: PlayerInput = players.join(0)
	var pad_b: PlayerInput = players.join(1)
	var keyboard: PlayerInput = players.join(LocalPlayers.KEYBOARD_MOUSE)
	assert_eq(players.handle_event(_button_event(1, JOY_BUTTON_A, true)), pad_b)
	assert_true(pad_b.is_pressed(ATTACK))
	assert_false(pad_a.is_pressed(ATTACK))
	assert_false(keyboard.is_pressed(ATTACK))
	players.handle_event(_key_event(KEY_D, true))
	assert_eq(keyboard.strength(RIGHT), 1.0)
	assert_eq(pad_a.strength(RIGHT), 0.0)


func test_unowned_device_events_return_null() -> void:
	players.join(0)
	assert_null(players.handle_event(_button_event(5, JOY_BUTTON_A, true)))


func test_stick_crossing_releases_opposite_direction() -> void:
	var pad: PlayerInput = players.join(0)
	players.handle_event(_motion_event(0, JOY_AXIS_LEFT_X, -0.8))
	assert_almost_eq(pad.strength(LEFT), 0.75, 0.001, "deadzone 0.2 rescales 0.8 to 0.75")
	players.handle_event(_motion_event(0, JOY_AXIS_LEFT_X, 0.6))
	assert_eq(pad.strength(LEFT), 0.0)
	assert_almost_eq(pad.strength(RIGHT), 0.5, 0.001)
	assert_almost_eq(pad.vector(LEFT, RIGHT, LEFT, LEFT).x, 0.5, 0.001)


func test_press_and_release_signals() -> void:
	var pad: PlayerInput = players.join(0)
	watch_signals(pad)
	players.handle_event(_button_event(0, JOY_BUTTON_A, true))
	players.handle_event(_button_event(0, JOY_BUTTON_A, true))
	players.handle_event(_button_event(0, JOY_BUTTON_A, false))
	assert_signal_emit_count(pad, "action_pressed", 1)
	assert_signal_emitted_with_parameters(pad, "action_released", [ATTACK])


func test_key_echo_is_ignored() -> void:
	var keyboard: PlayerInput = players.join(LocalPlayers.KEYBOARD_MOUSE)
	var echo: InputEventKey = _key_event(KEY_J, true)
	echo.echo = true
	assert_null(players.handle_event(echo))
	assert_false(keyboard.is_pressed(ATTACK))


func test_disconnect_keeps_slot_and_same_controller_reclaims_it() -> void:
	var pad: PlayerInput = players.join(2, "guid-a")
	players.handle_event(_button_event(2, JOY_BUTTON_A, true))
	watch_signals(players)
	players.handle_joy_connection(2, false, "")
	assert_signal_emitted(players, "device_lost")
	assert_false(pad.connected)
	assert_false(pad.is_pressed(ATTACK), "held actions released on disconnect")
	assert_null(players.handle_event(_button_event(2, JOY_BUTTON_A, true)), "old id no longer routes")

	players.handle_joy_connection(2, true, "guid-other")
	assert_false(pad.connected, "a different controller doesn't take the slot")
	players.handle_joy_connection(3, true, "guid-a")
	assert_true(pad.connected)
	assert_eq(pad.device, 3)
	assert_signal_emitted(players, "device_restored")


func test_device_of_classifies_events() -> void:
	assert_eq(LocalPlayers.device_of(_button_event(3, JOY_BUTTON_B, true)), 3)
	assert_eq(LocalPlayers.device_of(_key_event(KEY_A, true)), LocalPlayers.KEYBOARD_MOUSE)
	var touch_mouse: InputEventMouseButton = InputEventMouseButton.new()
	touch_mouse.device = InputEvent.DEVICE_ID_EMULATION
	assert_eq(LocalPlayers.device_of(touch_mouse), LocalPlayers.NO_DEVICE)
	assert_eq(LocalPlayers.device_of(InputEventScreenTouch.new()), LocalPlayers.NO_DEVICE)


func _add_action(action: StringName, events: Array[InputEvent]) -> void:
	InputMap.add_action(action, DEADZONE)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)


func _axis(axis: JoyAxis, direction: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.device = ALL_DEVICES
	event.axis = axis
	event.axis_value = direction
	return event


func _button(button: JoyButton) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.device = ALL_DEVICES
	event.button_index = button
	return event


func _key(keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	return event


func _button_event(device: int, button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = pressed
	return event


func _motion_event(device: int, axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.device = device
	event.axis = axis
	event.axis_value = value
	return event


func _key_event(keycode: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = pressed
	return event


func test_router_reports_unclaimed_devices() -> void:
	var pad: PlayerInput = players.join(0)
	var router: LocalInputRouter = LocalInputRouter.new(players)
	add_child_autofree(router)
	watch_signals(router)
	router._input(_button_event(0, JOY_BUTTON_A, true))
	assert_true(pad.is_pressed(ATTACK))
	assert_signal_not_emitted(router, "unclaimed_input")
	router._input(_button_event(6, JOY_BUTTON_A, true))
	assert_signal_emitted_with_parameters(router, "unclaimed_input", [6, get_signal_parameters(router, "unclaimed_input")[1]])


func test_only_start_or_enter_asks_to_join() -> void:
	assert_true(LocalInputRouter.is_join_request(_button_event(3, JOY_BUTTON_START, true)))
	assert_false(LocalInputRouter.is_join_request(_button_event(3, JOY_BUTTON_START, false)))
	assert_false(LocalInputRouter.is_join_request(_button_event(3, JOY_BUTTON_A, true)))
	assert_true(LocalInputRouter.is_join_request(_key_event(KEY_ENTER, true)))
	assert_true(LocalInputRouter.is_join_request(_key_event(KEY_KP_ENTER, true)))
	assert_false(LocalInputRouter.is_join_request(_key_event(KEY_SPACE, true)))
	assert_false(LocalInputRouter.is_join_request(_key_event(KEY_F7, true)))
