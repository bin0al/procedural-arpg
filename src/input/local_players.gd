class_name LocalPlayers
extends RefCounted
## Registry of local players. A player is one input device plus one character.
## Supports any number of players up to max_players: there is no fixed "player 1" and
## no hardcoded device id. Keyboard+mouse counts as one device, so at most one player
## uses it.
##
## Godot's Input/InputMap action state is global across devices, so per-player state is
## tracked here from events. Feed it with handle_event() and handle_joy_connection();
## LocalInputRouter does that in-game. Pure state, so it is fully testable headless.

signal player_joined(player: PlayerInput)
signal player_left(player: PlayerInput)
## The player's controller disconnected. Its actions were released; the slot is kept.
signal device_lost(player: PlayerInput)
signal device_restored(player: PlayerInput)

const NO_DEVICE: int = -1
const KEYBOARD_MOUSE: int = -2

var max_players: int

var _tracked_actions: Array[StringName] = []
## Joypad axis -> tracked actions bound to it, so a stick crossing straight from one
## direction to the other also releases the opposite action.
var _axis_actions: Dictionary[int, Array] = {}
## Indexed by slot; null where the slot is free.
var _slots: Array[PlayerInput] = []


## `actions`: action names to track per player. Empty means every InputMap action
## except the built-in ui_* ones.
func _init(actions: Array[StringName] = [], player_limit: int = 4) -> void:
	max_players = player_limit
	_slots.resize(player_limit)
	set_tracked_actions(actions)


func set_tracked_actions(actions: Array[StringName]) -> void:
	_tracked_actions.clear()
	if actions.is_empty():
		for action: StringName in InputMap.get_actions():
			if not String(action).begins_with("ui_"):
				_tracked_actions.append(action)
	else:
		_tracked_actions.assign(actions)
	_axis_actions.clear()
	for action: StringName in _tracked_actions:
		if not InputMap.has_action(action):
			push_error("LocalPlayers: unknown action '%s'" % action)
			continue
		for bound: InputEvent in InputMap.action_get_events(action):
			var motion: InputEventJoypadMotion = bound as InputEventJoypadMotion
			if motion != null:
				if not _axis_actions.has(motion.axis):
					_axis_actions[motion.axis] = []
				if not _axis_actions[motion.axis].has(action):
					_axis_actions[motion.axis].append(action)


## Which device an event came from: KEYBOARD_MOUSE, a joypad id, or NO_DEVICE
## (touch, emulated or synthetic events).
static func device_of(event: InputEvent) -> int:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return event.device
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		return NO_DEVICE if event.device == InputEvent.DEVICE_ID_EMULATION else KEYBOARD_MOUSE
	return NO_DEVICE


## Adds a player for `device` in the lowest free slot. Returns null if the device
## already has a player, is NO_DEVICE, or every slot is taken.
func join(device: int, guid: String = "") -> PlayerInput:
	if device == NO_DEVICE or player_for_device(device) != null:
		return null
	var slot: int = _slots.find(null)
	if slot == -1:
		return null
	var player: PlayerInput = PlayerInput.new(slot, device, guid)
	_slots[slot] = player
	player_joined.emit(player)
	return player


func leave(player: PlayerInput) -> void:
	if player == null or player.slot >= _slots.size() or _slots[player.slot] != player:
		return
	player.release_all()
	_slots[player.slot] = null
	player_left.emit(player)


## Joined players in slot order.
func players() -> Array[PlayerInput]:
	var joined: Array[PlayerInput] = []
	for player: PlayerInput in _slots:
		if player != null:
			joined.append(player)
	return joined


func player_count() -> int:
	return players().size()


func player_for_device(device: int) -> PlayerInput:
	if device == NO_DEVICE:
		return null
	for player: PlayerInput in _slots:
		if player != null and player.device == device:
			return player
	return null


## Updates the owning player's action state. Returns that player, or null if no player
## owns the event's device (a join screen can use that to let a new device join).
func handle_event(event: InputEvent) -> PlayerInput:
	if event.is_echo():
		return null
	var player: PlayerInput = player_for_device(device_of(event))
	if player == null:
		return null
	var mouse: InputEventMouse = event as InputEventMouse
	if mouse != null:
		player.pointer_position = mouse.position
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion != null:
		for action: StringName in _axis_actions.get(motion.axis, []):
			player.set_strength(action, event.get_action_strength(action) if event.is_action(action) else 0.0)
		return player
	for action: StringName in _tracked_actions:
		if event.is_action(action):
			player.set_strength(action, event.get_action_strength(action) if event.is_pressed() else 0.0)
	return player


## Call from Input.joy_connection_changed. A disconnected player keeps their slot; a
## controller with the same GUID that connects later is given back to them.
func handle_joy_connection(device: int, connected: bool, guid: String) -> void:
	if not connected:
		var lost: PlayerInput = player_for_device(device)
		if lost == null:
			return
		lost.release_all()
		lost.connected = false
		lost.device = NO_DEVICE
		device_lost.emit(lost)
		return
	if guid.is_empty() or player_for_device(device) != null:
		return
	for player: PlayerInput in _slots:
		if player != null and not player.connected and player.device_guid == guid:
			reassign(player, device, guid)
			return


## Gives a player a (new) device, e.g. from a "press a button to reclaim" prompt.
func reassign(player: PlayerInput, device: int, guid: String = "") -> bool:
	if device == NO_DEVICE or player_for_device(device) != null:
		return false
	player.release_all()
	player.device = device
	player.device_guid = guid
	var was_connected: bool = player.connected
	player.connected = true
	if not was_connected:
		device_restored.emit(player)
	return true
