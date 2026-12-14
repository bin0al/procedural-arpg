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
## encode_state()'s size without an aim point.
const STATE_BYTES: int = 18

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
## Interact (A, E) is held: reviving a downed teammate takes a hold (Q39). Its press is
## also the INTERACT command.
var interact: bool = false
## Skill slots (1-6) whose buttons are held, for hold-to-repeat.
var held_skills: Array[int] = []
## One-shot commands from this tick's presses, in order.
var commands: Array[StringName] = []
## The host time this player was looking at when they gave this input: what a remote
## player's screen showed, so blocks and parries are judged against what they saw
## (combat.md). Negative means "now" (the host's own players). Set by GameSession.
var view_time: float = -1.0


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


## Every one-shot command a player may send.
static func known_commands() -> Array[StringName]:
	var known: Array[StringName] = [
		SWAP_WEAPON, TWO_HAND_MAIN, TWO_HAND_OFF, INTERACT, MAP, INVENTORY, PAUSE, AIM_LOCK, AIM_UNLOCK,
	]
	for slot: int in range(1, SKILL_SLOTS + 1):
		known.append(skill_command(slot))
	for slot: int in range(1, ITEM_SLOTS + 1):
		known.append(item_command(slot))
	return known


## A copy of the held state, without this tick's commands.
func copy_state() -> CombatInput:
	var copy: CombatInput = CombatInput.new()
	copy.move = move
	copy.aim = aim
	copy.uses_pointer = uses_pointer
	copy.pointer = pointer
	copy.has_aim_point = has_aim_point
	copy.aim_point = aim_point
	copy.primary = primary
	copy.secondary = secondary
	copy.modifier = modifier
	copy.interact = interact
	copy.held_skills = held_skills.duplicate()
	copy.view_time = view_time
	return copy


## The held state as a client sends it to the host every tick. Commands travel
## separately and reliably, so a lost packet never loses a press. The pointer's screen
## position stays on the client: only the ground point it aims at is sent.
func encode_state() -> PackedByteArray:
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	out.put_float(move.x)
	out.put_float(move.y)
	out.put_float(aim.x)
	out.put_float(aim.y)
	var flags: int = 0
	if primary:
		flags |= 1
	if secondary:
		flags |= 2
	if modifier:
		flags |= 4
	if uses_pointer:
		flags |= 8
	if has_aim_point:
		flags |= 16
	if interact:
		flags |= 32
	out.put_u8(flags)
	var held: int = 0
	for slot: int in held_skills:
		if slot >= 1 and slot <= SKILL_SLOTS:
			held |= 1 << (slot - 1)
	out.put_u8(held)
	if has_aim_point:
		out.put_float(aim_point.x)
		out.put_float(aim_point.z)
	return out.data_array


## Reads encode_state()'s bytes, or returns null if they are malformed. Values are
## clamped to what a controller could produce.
static func decode_state(bytes: PackedByteArray) -> CombatInput:
	if bytes.size() != STATE_BYTES and bytes.size() != STATE_BYTES + 8:
		return null
	var data: StreamPeerBuffer = StreamPeerBuffer.new()
	data.data_array = bytes
	var input: CombatInput = CombatInput.new()
	input.move = Vector2(data.get_float(), data.get_float()).limit_length(1.0)
	var aim_raw: Vector2 = Vector2(data.get_float(), data.get_float())
	input.aim = aim_raw.normalized() if aim_raw.length_squared() > 0.0001 else Vector2.ZERO
	var flags: int = data.get_u8()
	input.primary = (flags & 1) != 0
	input.secondary = (flags & 2) != 0
	input.modifier = (flags & 4) != 0
	input.uses_pointer = (flags & 8) != 0
	input.has_aim_point = (flags & 16) != 0
	input.interact = (flags & 32) != 0
	var held: int = data.get_u8()
	for slot: int in range(1, SKILL_SLOTS + 1):
		if (held & (1 << (slot - 1))) != 0:
			input.held_skills.append(slot)
	if input.has_aim_point:
		if bytes.size() != STATE_BYTES + 8:
			return null
		input.aim_point = Vector3(data.get_float(), 0.0, data.get_float())
	if not (input.move.is_finite() and input.aim.is_finite() and input.aim_point.is_finite()):
		return null
	return input
