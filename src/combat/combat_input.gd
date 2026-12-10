class_name CombatInput
extends RefCounted
## One player's combat intent for one simulation tick, with no reference to devices:
## the unit a client would send to the host (Q1). ControlScheme builds it.

const SWAP_WEAPON: StringName = &"swap_weapon"
const TWO_HAND_MAIN: StringName = &"two_hand_main"
const TWO_HAND_OFF: StringName = &"two_hand_off"
const INTERACT: StringName = &"interact"
const MAP: StringName = &"map"
const INVENTORY: StringName = &"inventory"
const PAUSE: StringName = &"pause"
## Toggles aim lock: the character keeps its aim while it moves.
const AIM_LOCK: StringName = &"aim_lock"
## Ends aim lock if it is on.
const AIM_UNLOCK: StringName = &"aim_unlock"
const SKILL_SLOTS: int = 6
const ITEM_SLOTS: int = 8

## Movement: x is screen right, y is screen down. Length 0..1.
var move: Vector2 = Vector2.ZERO
## Right-stick aim direction on the same axes, unit length; zero while the stick is
## inside its deadzone.
var aim: Vector2 = Vector2.ZERO
## Keyboard+mouse aims at a ground point, filled in by whoever owns the camera.
var uses_pointer: bool = false
var pointer: Vector2 = Vector2.ZERO
var has_aim_point: bool = false
var aim_point: Vector3 = Vector3.ZERO
var primary: bool = false
var secondary: bool = false
var modifier: bool = false
## Skill slots (1-6) whose buttons are held, for hold-to-repeat.
var held_skills: Array[int] = []
## One-shot commands from this tick's presses, in order.
var commands: Array[StringName] = []


static func skill_command(slot: int) -> StringName:
	return StringName("skill_%d" % slot)


static func item_command(slot: int) -> StringName:
	return StringName("item_%d" % slot)


## 1-6 for a skill command, otherwise 0.
static func skill_slot(command: StringName) -> int:
	return _slot(command, "skill_")


## 1-8 for an item command (5-8 are the modified D-pad), otherwise 0.
static func item_slot(command: StringName) -> int:
	return _slot(command, "item_")


static func _slot(command: StringName, prefix: String) -> int:
	var text: String = String(command)
	if not text.begins_with(prefix):
		return 0
	return text.substr(prefix.length()).to_int()


func has_command(command: StringName) -> bool:
	return commands.has(command)
