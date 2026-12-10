extends GutTest
## The D1 control scheme's modifier layer and press handling (docs/systems/combat.md).

var players: LocalPlayers
var pad: PlayerInput
var scheme: ControlScheme


func before_all() -> void:
	GameActions.install()


func before_each() -> void:
	players = LocalPlayers.new(GameActions.all(), 4)
	pad = players.join(0, "guid")
	scheme = ControlScheme.new(pad)


func test_face_buttons_are_skills_1_2_interact_and_map() -> void:
	_tap(JOY_BUTTON_X)
	_tap(JOY_BUTTON_Y)
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_B)
	assert_eq(scheme.read().commands, [&"skill_1", &"skill_2", CombatInput.INTERACT, CombatInput.MAP])


func test_modifier_turns_face_buttons_into_skills_3_to_6() -> void:
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	_tap(JOY_BUTTON_X)
	_tap(JOY_BUTTON_Y)
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_B)
	var input: CombatInput = scheme.read()
	assert_true(input.modifier)
	assert_eq(input.commands, [&"skill_3", &"skill_4", &"skill_5", &"skill_6"])


func test_modifier_is_read_at_the_moment_of_the_press() -> void:
	_tap(JOY_BUTTON_X)
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	_tap(JOY_BUTTON_X)
	assert_eq(scheme.read().commands, [&"skill_1", &"skill_3"])


func test_dpad_items_switch_to_assigned_set_with_modifier() -> void:
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_DPAD_LEFT)
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(scheme.read().commands, [&"item_1", &"item_2", &"item_5", &"item_8"])


func test_triggers_are_held_weapon_functions() -> void:
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	var input: CombatInput = scheme.read()
	assert_true(input.primary)
	assert_false(input.secondary)
	assert_eq(input.commands, [] as Array[StringName], "holding gives no command")


func test_a_tap_shorter_than_a_tick_still_attacks_once() -> void:
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	assert_true(scheme.read().primary, "the tick after the tap")
	assert_false(scheme.read().primary, "only once")


func test_modifier_triggers_two_hand_instead_of_attacking() -> void:
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	var input: CombatInput = scheme.read()
	assert_false(input.primary)
	assert_false(input.secondary)
	assert_eq(input.commands, [CombatInput.TWO_HAND_MAIN, CombatInput.TWO_HAND_OFF])


func test_held_skill_buttons_follow_the_modifier() -> void:
	_button(JOY_BUTTON_X, true)
	assert_eq(scheme.read().held_skills, [1] as Array[int])
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	assert_eq(scheme.read().held_skills, [3] as Array[int])


func test_read_drains_commands() -> void:
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(scheme.read().commands, [CombatInput.SWAP_WEAPON])
	assert_true(scheme.read().commands.is_empty())


func test_sticks_move_and_aim() -> void:
	_axis(JOY_AXIS_LEFT_X, 1.0)
	_axis(JOY_AXIS_RIGHT_Y, -1.0)
	var input: CombatInput = scheme.read()
	assert_almost_eq(input.move.x, 1.0, 0.001)
	assert_almost_eq(input.aim.y, -1.0, 0.001)
	assert_false(input.uses_pointer)


func test_aim_stick_has_a_radial_deadzone_with_hysteresis() -> void:
	_axis(JOY_AXIS_RIGHT_X, 0.45)
	assert_eq(scheme.read().aim, Vector2.ZERO, "inside the deadzone")
	_axis(JOY_AXIS_RIGHT_X, 0.7)
	assert_almost_eq(scheme.read().aim.x, 1.0, 0.001, "past it: a unit direction")
	_axis(JOY_AXIS_RIGHT_X, 0.45)
	assert_almost_eq(scheme.read().aim.x, 1.0, 0.001, "still aiming on the way back")
	_axis(JOY_AXIS_RIGHT_X, -0.3)
	assert_eq(scheme.read().aim, Vector2.ZERO, "a small overshoot past centre doesn't aim")
	_axis(JOY_AXIS_RIGHT_X, -0.45)
	assert_eq(scheme.read().aim, Vector2.ZERO, "re-engaging needs the full deadzone")


func test_stick_presses_lock_and_unlock_aim() -> void:
	_tap(JOY_BUTTON_RIGHT_STICK)
	_tap(JOY_BUTTON_LEFT_STICK)
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	_tap(JOY_BUTTON_RIGHT_STICK)
	_tap(JOY_BUTTON_LEFT_STICK)
	assert_eq(scheme.read().commands, [CombatInput.AIM_LOCK, CombatInput.AIM_UNLOCK, CombatInput.AIM_LOCK, CombatInput.AIM_UNLOCK])


func test_keyboard_has_direct_skill_keys_and_a_pointer() -> void:
	var keyboard: PlayerInput = players.join(LocalPlayers.KEYBOARD_MOUSE)
	var keys: ControlScheme = ControlScheme.new(keyboard)
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_5
	key.pressed = true
	players.handle_event(key)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = Vector2(320.0, 200.0)
	players.handle_event(motion)
	var input: CombatInput = keys.read()
	assert_eq(input.commands, [&"skill_5"])
	assert_true(input.uses_pointer)
	assert_eq(input.pointer, Vector2(320.0, 200.0))


func _tap(button: JoyButton) -> void:
	_button(button, true)
	_button(button, false)


func _button(button: JoyButton, pressed: bool) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	event.pressed = pressed
	players.handle_event(event)


func _axis(axis: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.device = 0
	event.axis = axis
	event.axis_value = value
	players.handle_event(event)
