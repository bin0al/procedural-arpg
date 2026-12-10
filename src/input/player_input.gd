class_name PlayerInput
extends RefCounted
## One local player's input: the device it owns and the state of tracked actions,
## updated only by events from that device (LocalPlayers routes them).

signal action_pressed(action: StringName)
signal action_released(action: StringName)

## Stable slot index (0..max_players-1). Freed when the player leaves.
var slot: int
## LocalPlayers.KEYBOARD_MOUSE, a joypad device id, or LocalPlayers.NO_DEVICE while
## the player's controller is disconnected.
var device: int
## Joypad GUID, used to give a reconnected controller back to its player.
var device_guid: String
var connected: bool = true
## Last pointer position in viewport pixels (keyboard+mouse only), for aiming.
var pointer_position: Vector2 = Vector2.ZERO

var _strengths: Dictionary[StringName, float] = {}


func _init(slot_index: int, device_id: int, guid: String) -> void:
	slot = slot_index
	device = device_id
	device_guid = guid


func is_keyboard_mouse() -> bool:
	return device == LocalPlayers.KEYBOARD_MOUSE


func is_pressed(action: StringName) -> bool:
	return _strengths.get(action, 0.0) > 0.0


## 0..1, with the action's deadzone applied.
func strength(action: StringName) -> float:
	return _strengths.get(action, 0.0)


## Like Input.get_vector, but for this player only. Length is capped at 1.
func vector(negative_x: StringName, positive_x: StringName, negative_y: StringName, positive_y: StringName) -> Vector2:
	var value: Vector2 = Vector2(
		strength(positive_x) - strength(negative_x),
		strength(positive_y) - strength(negative_y))
	return value.limit_length(1.0)


## Sets an action's strength and emits press/release edges. Called by LocalPlayers.
func set_strength(action: StringName, value: float) -> void:
	var was_pressed: bool = is_pressed(action)
	if value > 0.0:
		_strengths[action] = value
	else:
		_strengths.erase(action)
	var now_pressed: bool = value > 0.0
	if now_pressed and not was_pressed:
		action_pressed.emit(action)
	elif was_pressed and not now_pressed:
		action_released.emit(action)


## Releases everything, e.g. when the device disconnects.
func release_all() -> void:
	for action: StringName in _strengths.keys():
		set_strength(action, 0.0)
