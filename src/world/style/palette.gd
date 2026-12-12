class_name Palette
extends RefCounted
## A named dither palette (Q5, art-direction.md): the colours WorldStyle dithers part of
## the frame to, as they appear on screen, and how hue weighs against lightness when
## matching them. JSON in data/palettes/<name>.json (Q19). Feature kits name a default
## palette and may give single tiles another (water), so several palettes share a frame.

const DIR: String = "res://data/palettes"
const FORMAT_VERSION: int = 1
const FIELDS: Array[String] = ["format_version", "colors", "hue_weight"]
## The most colours a palette may have (MAX_COLORS in style_pass.gdshader).
const MAX_COLORS: int = 16
const DEFAULT_HUE_WEIGHT: float = 2.5


## Every palette in a folder, by name.
class Set:
	var palettes: Dictionary[String, Palette] = {}
	## Everything wrong with the files, each starting with its file.
	var errors: PackedStringArray = PackedStringArray()


	func has(palette_name: String) -> bool:
		return palettes.has(palette_name)


	func get_palette(palette_name: String) -> Palette:
		return palettes.get(palette_name)


var name: String = ""
## sRGB, as shown on screen.
var colors: PackedColorArray = PackedColorArray()
## How much more hue and chroma count than lightness when matching colours.
var hue_weight: float = DEFAULT_HUE_WEIGHT

static var _loaded: Set = null


## Every `<name>.json` in `dir`. The default folder is read once and kept.
static func load_dir(dir: String = DIR) -> Set:
	if dir == DIR and _loaded != null:
		return _loaded
	var out: Set = Set.new()
	var files: PackedStringArray = DirAccess.get_files_at(dir)
	files.sort()
	for file: String in files:
		if file.get_extension() != "json":
			continue
		var errors: PackedStringArray = PackedStringArray()
		var palette: Palette = parse(file.get_basename(), FileAccess.get_file_as_string(dir.path_join(file)), errors)
		out.errors.append_array(errors)
		if palette != null:
			out.palettes[palette.name] = palette
	if dir == DIR:
		_loaded = out
	return out


## A palette from its JSON text, or null with `errors` filled. Errors start with
## "<name>.json:".
static func parse(palette_name: String, text: String, errors: PackedStringArray) -> Palette:
	var file: String = palette_name + ".json"
	var count: int = errors.size()
	var fail: Callable = func(message: String) -> void:
		errors.append("%s: %s" % [file, message])
	if not JsonCheck.is_snake_case(palette_name):
		fail.call("palette names are snake_case")
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		fail.call("isn't valid JSON: %s, line %d" % [json.get_error_message(), json.get_error_line()])
		return null
	if not json.data is Dictionary:
		fail.call("isn't a JSON object")
		return null
	var data: Dictionary = json.data
	var palette: Palette = Palette.new()
	palette.name = palette_name
	for key: String in JsonCheck.unknown_keys(data, FIELDS):
		fail.call("unknown field \"%s\"" % key)
	if not JsonCheck.is_int(data.get("format_version"), FORMAT_VERSION):
		fail.call("format_version must be %d" % FORMAT_VERSION)
	var colors: Variant = data.get("colors")
	if colors is Array and (colors as Array).size() >= 2 and (colors as Array).size() <= MAX_COLORS:
		for value: Variant in colors:
			if JsonCheck.is_color(value):
				palette.colors.append(Color.html(value))
			else:
				fail.call("colours must be \"#rrggbb\"")
				break
	else:
		fail.call("\"colors\" must list 2 to %d colours" % MAX_COLORS)
	if data.has("hue_weight"):
		if JsonCheck.is_number(data.hue_weight) and float(data.hue_weight) > 0.0:
			palette.hue_weight = float(data.hue_weight)
		else:
			fail.call("\"hue_weight\" must be above 0")
	return palette if errors.size() == count else null
