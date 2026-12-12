class_name GameSettings
extends Node
## This machine's settings (E16): volumes and the window. The `Settings` autoload
## applies them at start and keeps them in `settings.json` under user:// through a
## SaveStorage, as plain JSON: they're the player's to edit. Unknown or bad values
## fall back to the defaults, so an old or hand-edited file never stops the game.
##
## Settings belong to the machine, not a player; per-player ones (rebinding) come later.

signal changed

const PATH: String = "settings.json"
const VOLUMES: Array[StringName] = [&"Master", &"SFX", &"UI"]
const DEFAULT_VOLUME: float = 1.0

## Bus name -> linear volume, 0 to 1.
var volumes: Dictionary[StringName, float] = {}
var fullscreen: bool = false
var storage: SaveStorage = null


func _init() -> void:
	reset()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if storage == null:
		storage = UserDirStorage.new("user://settings")
	load_saved()
	apply(true)


func reset() -> void:
	for bus: StringName in VOLUMES:
		volumes[bus] = DEFAULT_VOLUME
	fullscreen = false


func set_volume(bus: StringName, value: float) -> void:
	if not VOLUMES.has(bus):
		return
	volumes[bus] = clampf(value, 0.0, 1.0)
	apply()
	changed.emit()


func set_fullscreen(on: bool) -> void:
	fullscreen = on
	apply()
	changed.emit()


## Sets the buses and the window. `starting`: a browser refuses fullscreen without a
## click, so the web build only changes the window when the player asks.
func apply(starting: bool = false) -> void:
	for bus: StringName in VOLUMES:
		var index: int = AudioServer.get_bus_index(bus)
		if index >= 0:
			AudioServer.set_bus_volume_db(index, linear_to_db(volumes[bus]))
			AudioServer.set_bus_mute(index, volumes[bus] <= 0.0)
	if DisplayServer.get_name() == "headless" or (starting and OS.has_feature("web")):
		return
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	var is_full: bool = mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fullscreen != is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func to_data() -> Dictionary:
	var levels: Dictionary = {}
	for bus: StringName in VOLUMES:
		levels[String(bus)] = snappedf(volumes[bus], 0.01)
	return {"volumes": levels, "fullscreen": fullscreen}


## Takes what it can from `data`; returns the problems it skipped.
func read_data(data: Variant) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	reset()
	if not data is Dictionary:
		problems.append("not a JSON object")
		return problems
	var levels: Variant = (data as Dictionary).get("volumes", {})
	if levels is Dictionary:
		for bus: StringName in VOLUMES:
			var value: Variant = (levels as Dictionary).get(String(bus), DEFAULT_VOLUME)
			if value is float or value is int:
				volumes[bus] = clampf(float(value), 0.0, 1.0)
			else:
				problems.append("volume %s isn't a number" % bus)
	else:
		problems.append("\"volumes\" isn't an object")
	var full: Variant = (data as Dictionary).get("fullscreen", false)
	if full is bool:
		fullscreen = full
	else:
		problems.append("\"fullscreen\" isn't true or false")
	return problems


func load_saved() -> void:
	var bytes: PackedByteArray = storage.read(PATH)
	if bytes.is_empty():
		reset()
		return
	var problems: PackedStringArray = read_data(SaveFormat.parse_json(bytes.get_string_from_utf8()))
	if not problems.is_empty():
		push_warning("Settings: %s; using defaults there" % "; ".join(problems))


func save() -> Error:
	return storage.write(PATH, JSON.stringify(to_data(), "\t", true).to_utf8_buffer())
