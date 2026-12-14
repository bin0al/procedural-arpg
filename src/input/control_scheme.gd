class_name ControlScheme
extends RefCounted
## Turns one player's raw actions into a CombatInput each tick. Applies the modifier
## layer (face buttons become skills 3-6, the D-pad the assigned items, the triggers
## two-handing) and turns presses into one-shot commands, resolved at the moment of the
## press. Device-agnostic: gamepads and keyboard+mouse share it.

## The aim stick's radial deadzone, with hysteresis: aiming starts past AIM_ENGAGE tilt
## and stops below AIM_RELEASE, so a stick springing back to centre (and overshooting)
## doesn't flick the aim the other way on its way to neutral.
const AIM_ENGAGE: float = 0.5
const AIM_RELEASE: float = 0.4

## Raw action -> command, without and with the modifier held.
static var _plain: Dictionary[StringName, StringName] = {
	GameActions.SWAP_WEAPON: CombatInput.SWAP_WEAPON,
	GameActions.FACE_WEST: CombatInput.skill_command(1),
	GameActions.FACE_NORTH: CombatInput.skill_command(2),
	GameActions.FACE_SOUTH: CombatInput.INTERACT,
	GameActions.FACE_EAST: CombatInput.MAP,
	GameActions.DPAD_UP: CombatInput.item_command(1),
	GameActions.DPAD_LEFT: CombatInput.item_command(2),
	GameActions.DPAD_DOWN: CombatInput.item_command(3),
	GameActions.DPAD_RIGHT: CombatInput.item_command(4),
	GameActions.MENU: CombatInput.INVENTORY,
	GameActions.VIEW: CombatInput.PAUSE,
	GameActions.RIGHT_STICK_PRESS: CombatInput.AIM_LOCK,
	GameActions.LEFT_STICK_PRESS: CombatInput.AIM_UNLOCK,
	GameActions.SKILL_3_KEY: CombatInput.skill_command(3),
	GameActions.SKILL_4_KEY: CombatInput.skill_command(4),
	GameActions.SKILL_5_KEY: CombatInput.skill_command(5),
	GameActions.SKILL_6_KEY: CombatInput.skill_command(6),
}
static var _modified: Dictionary[StringName, StringName] = {
	GameActions.SWAP_WEAPON: CombatInput.SWAP_WEAPON,
	GameActions.PRIMARY: CombatInput.TWO_HAND_MAIN,
	GameActions.SECONDARY: CombatInput.TWO_HAND_OFF,
	GameActions.FACE_WEST: CombatInput.skill_command(3),
	GameActions.FACE_NORTH: CombatInput.skill_command(4),
	GameActions.FACE_SOUTH: CombatInput.skill_command(5),
	GameActions.FACE_EAST: CombatInput.skill_command(6),
	GameActions.DPAD_UP: CombatInput.item_command(5),
	GameActions.DPAD_LEFT: CombatInput.item_command(6),
	GameActions.DPAD_DOWN: CombatInput.item_command(7),
	GameActions.DPAD_RIGHT: CombatInput.item_command(8),
	GameActions.MENU: CombatInput.INVENTORY,
	GameActions.VIEW: CombatInput.PAUSE,
	GameActions.RIGHT_STICK_PRESS: CombatInput.AIM_LOCK,
	GameActions.LEFT_STICK_PRESS: CombatInput.AIM_UNLOCK,
	GameActions.SKILL_3_KEY: CombatInput.skill_command(3),
	GameActions.SKILL_4_KEY: CombatInput.skill_command(4),
	GameActions.SKILL_5_KEY: CombatInput.skill_command(5),
	GameActions.SKILL_6_KEY: CombatInput.skill_command(6),
}
static var _skill_buttons: Array[StringName] = [
	GameActions.FACE_WEST, GameActions.FACE_NORTH, GameActions.FACE_SOUTH, GameActions.FACE_EAST,
	GameActions.SKILL_3_KEY, GameActions.SKILL_4_KEY, GameActions.SKILL_5_KEY, GameActions.SKILL_6_KEY,
]

var player: PlayerInput
var _commands: Array[StringName] = []
## Weapon buttons pressed since the last read, so a tap shorter than one tick still
## counts as held for that tick.
var _tapped: Dictionary[StringName, bool] = {}
var _aiming: bool = false


func _init(input_player: PlayerInput) -> void:
	player = input_player
	player.action_pressed.connect(_on_action_pressed)


## The command a press of `action` gives, or &"" if it gives none (held actions).
static func command_for(action: StringName, modifier: bool) -> StringName:
	var layer: Dictionary[StringName, StringName] = _modified if modifier else _plain
	return layer.get(action, &"")


## This tick's input. Drains the commands queued since the last read.
func read() -> CombatInput:
	var input: CombatInput = CombatInput.new()
	input.move = player.vector(GameActions.MOVE_LEFT, GameActions.MOVE_RIGHT, GameActions.MOVE_UP, GameActions.MOVE_DOWN)
	input.aim = _aim()
	input.modifier = player.is_pressed(GameActions.MODIFIER)
	# The triggers two-hand while the modifier is held, so they don't also attack.
	input.primary = _held(GameActions.PRIMARY) and not input.modifier
	input.secondary = _held(GameActions.SECONDARY) and not input.modifier
	input.interact = player.is_pressed(GameActions.FACE_SOUTH) and not input.modifier
	_tapped.clear()
	input.uses_pointer = player.is_keyboard_mouse()
	input.pointer = player.pointer_position
	for button: StringName in _skill_buttons:
		if player.is_pressed(button):
			var slot: int = CombatInput.skill_slot(command_for(button, input.modifier))
			if slot > 0 and not input.held_skills.has(slot):
				input.held_skills.append(slot)
	input.commands = _commands.duplicate()
	_commands.clear()
	return input


func _aim() -> Vector2:
	var stick: Vector2 = player.vector(GameActions.AIM_LEFT, GameActions.AIM_RIGHT, GameActions.AIM_UP, GameActions.AIM_DOWN)
	_aiming = stick.length() >= (AIM_RELEASE if _aiming else AIM_ENGAGE)
	return stick.normalized() if _aiming else Vector2.ZERO


func _held(action: StringName) -> bool:
	return player.is_pressed(action) or _tapped.has(action)


func _on_action_pressed(action: StringName) -> void:
	if action == GameActions.PRIMARY or action == GameActions.SECONDARY:
		_tapped[action] = true
	var command: StringName = command_for(action, player.is_pressed(GameActions.MODIFIER))
	if command != &"":
		_commands.append(command)
