class_name LocalInputRouter
extends Node
## Feeds Godot input into a LocalPlayers registry. Add one to the game scene and read
## per-player state from `players`. Uses _input so held-action state stays accurate even
## when UI consumes an event; gameplay decides separately whether to act on it.

## Input from a device no player owns, e.g. for a "press a button to join" screen.
signal unclaimed_input(device: int, event: InputEvent)

## No menu is open: every device's input reaches the UI.
const ANY_DEVICE: int = -3

var players: LocalPlayers
## While one player's menu is open (E16), only their device reaches the UI: other
## devices' events are still tracked for their players, then stopped, so they can't
## move the menu's focus or join meanwhile.
var menu_device: int = ANY_DEVICE


func _init(registry: LocalPlayers = null) -> void:
	players = registry if registry != null else LocalPlayers.new()


func _ready() -> void:
	# Menus pause the game (Q34), and a paused menu still needs its device filtered.
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _input(event: InputEvent) -> void:
	var device: int = LocalPlayers.device_of(event)
	var claimed: bool = players.handle_event(event) != null
	if menu_device != ANY_DEVICE and device != menu_device and device != LocalPlayers.NO_DEVICE:
		get_viewport().set_input_as_handled()
		return
	if not claimed and device != LocalPlayers.NO_DEVICE and not event.is_echo():
		unclaimed_input.emit(device, event)


## Whether an unclaimed event asks to join: Start on a controller, Enter on the
## keyboard. Other presses don't, so a controller player can still use the keyboard
## (browser focus, dev keys) without adding a second player.
static func is_join_request(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	var button: InputEventJoypadButton = event as InputEventJoypadButton
	if button != null:
		return button.button_index == JOY_BUTTON_START
	var key: InputEventKey = event as InputEventKey
	if key != null:
		return key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER or key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER
	return false


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	players.handle_joy_connection(device, connected, Input.get_joy_guid(device) if connected else "")
