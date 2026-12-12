class_name FeatureKit
extends RefCounted
## A tile set's feature kit (Q27, world.md): what each tile becomes in 3D. Plain tiles
## get a ground colour, an optional ground `detail` the floor shader draws (grass
## patches, pebbles) and optional `scatter` features over their floor (grass, flowers,
## stones); tiles that fill space (a dense forest) become generated features, such as
## trees, under a canopy roof, with optional features along their edge (boulders). JSON
## in data/kits/<tile set>.json (Q19).
##
## Features name a parametric generator (TreeGen, RockGen, PlantGen) and its params; a
## region makes `variants` meshes of each from its seed (variant_mesh). Colours are
## written as sRGB "#rrggbb" and held linear.
##
## `dither` sets the biome's look (Q5): the palette WorldStyle dithers the frame to, the
## dither cell size and how hue weighs against lightness. Without it, the frame shows as
## rendered.

const ROOT: String = "res://data/kits"
const FORMAT_VERSION: int = 1
const FIELDS: Array[String] = ["format_version", "tile_set", "features", "tiles", "dither"]
const DITHER_FIELDS: Array[String] = ["palette", "cell_rows", "hue_weight"]
## The most palette colours the dither pass takes (MAX_COLORS in style_pass.gdshader).
const MAX_DITHER_COLORS: int = 16
const TILE_FIELDS: Array[String] = ["ground", "canopy", "fill", "spacing", "edge", "canopy_height", "scatter", "detail"]
## Per generator: [required params, optional params]. Ranges are [min, max] in metres.
const GENERATORS: Dictionary[String, Array] = {
	"tree": [["form", "height", "trunk", "foliage"], []],
	"rock": [["size", "color"], ["moss"]],
	"grass": [["height", "color"], ["tip", "blades", "width"]],
	"flower": [["height", "stem", "color"], ["center"]],
}
## Generators whose features sway in the wind and bend away from players (the plants
## material), cast no shadow, and never fade.
const PLANTS: Array[String] = ["grass", "flower"]
const RANGE_PARAMS: Array[String] = ["height", "size"]
const COLOR_PARAMS: Array[String] = ["trunk", "foliage", "color", "moss", "tip", "stem", "center"]
## Ground details world_surface.gdshader draws on a tile's floor.
const DETAILS: Array[String] = ["grass", "pebbles"]
const MAX_VARIANTS: int = 16
const MAX_BLADES: int = 32
const MAX_BLADE_WIDTH: float = 0.5
## Scatter features per square metre, at most.
const MAX_SCATTER: float = 8.0
const DEFAULT_CANOPY_HEIGHT: float = 3.0


class Feature:
	var name: String = ""
	var generator: String = ""
	var variants: int = 1
	## Typed: ranges are Vector2, colours linear Color.
	var params: Dictionary = {}


	func is_plant() -> bool:
		return generator in PLANTS


class TileDress:
	## Linear colours.
	var ground: Color = Color.MAGENTA
	var canopy: Color = Color.MAGENTA
	## Feature name -> weight; empty for tiles that don't fill with features.
	var fill: Dictionary[String, int] = {}
	## Metres between fill features.
	var spacing: float = 3.0
	## Feature name -> instances per square metre along the edge.
	var edge: Dictionary[String, float] = {}
	## The canopy roof's height above the floor, in metres.
	var canopy_height: float = DEFAULT_CANOPY_HEIGHT
	## Feature name -> instances per square metre over the tile's walkable floor.
	var scatter: Dictionary[String, float] = {}
	## A ground detail from DETAILS, or "".
	var detail: String = ""


	func fills() -> bool:
		return not fill.is_empty()


## The biome's dither look (Q5, WorldStyle).
class Dither:
	## sRGB, 2 to MAX_DITHER_COLORS colours.
	var palette: PackedColorArray = PackedColorArray()
	## Screen rows per dither cell row: 700 gives 1-pixel cells at 1080p, 2 at 1440p,
	## 3 at 4K.
	var cell_rows: float = 700.0
	## How much more hue and chroma count than lightness when matching palette colours.
	var hue_weight: float = 2.5


class Result:
	## Null when there are errors.
	var kit: FeatureKit = null
	var errors: PackedStringArray = PackedStringArray()


var tile_set: String = ""
var features: Dictionary[String, Feature] = {}
## Tile ID -> its dressing. Tiles without one keep their editor colour.
var tiles: Dictionary[String, TileDress] = {}
## The biome's look, or null to show the frame as rendered.
var dither: Dither = null

var _meshes: Dictionary[String, ArrayMesh] = {}


## The kit for a tile set, or null (no errors) if it has none.
static func load_set(set_name: String, registry: TileRegistry = null) -> Result:
	var path: String = "%s/%s.json" % [ROOT, set_name]
	if not FileAccess.file_exists(path):
		return Result.new()
	return parse(set_name, FileAccess.get_file_as_string(path), registry)


## Builds a kit from its JSON text, checking tile IDs against `registry` if given.
## Errors start with "<name>.json:".
static func parse(kit_name: String, text: String, registry: TileRegistry = null) -> Result:
	var result: Result = Result.new()
	var file: String = kit_name + ".json"
	var fail: Callable = func(message: String) -> void:
		result.errors.append("%s: %s" % [file, message])
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		fail.call("isn't valid JSON: %s, line %d" % [json.get_error_message(), json.get_error_line()])
		return result
	if not json.data is Dictionary:
		fail.call("isn't a JSON object")
		return result
	var data: Dictionary = json.data
	var kit: FeatureKit = FeatureKit.new()
	for key: String in JsonCheck.unknown_keys(data, FIELDS):
		fail.call("unknown field \"%s\"" % key)
	if not JsonCheck.is_int(data.get("format_version"), FORMAT_VERSION):
		fail.call("format_version must be %d" % FORMAT_VERSION)
	var tile_set: Variant = data.get("tile_set")
	if tile_set is String and JsonCheck.is_snake_case(tile_set):
		kit.tile_set = tile_set
	else:
		fail.call("\"tile_set\" must be a set name in snake_case")
	var features: Variant = data.get("features", {})
	if features is Dictionary:
		for feature_name: Variant in features:
			var feature: Feature = _read_feature(str(feature_name), features[feature_name], fail)
			if feature != null:
				kit.features[feature.name] = feature
	else:
		fail.call("\"features\" must be an object")
	var tiles: Variant = data.get("tiles")
	if tiles is Dictionary:
		for id: Variant in tiles:
			if registry != null and not registry.has(str(id)):
				fail.call("tiles: \"%s\" isn't a known tile" % id)
				continue
			var dress: TileDress = _read_tile(str(id), tiles[id], kit, fail)
			if dress != null:
				kit.tiles[str(id)] = dress
	else:
		fail.call("\"tiles\" must be an object")
	if data.has("dither"):
		kit.dither = _read_dither(data.dither, fail)
	if result.errors.is_empty():
		result.kit = kit
	return result


static func _read_feature(feature_name: String, data: Variant, fail: Callable) -> Feature:
	var where: String = "feature \"%s\"" % feature_name
	if not JsonCheck.is_snake_case(feature_name):
		fail.call("%s: names are snake_case" % where)
		return null
	if not data is Dictionary:
		fail.call("%s isn't an object" % where)
		return null
	var entry: Dictionary = data
	var generator: Variant = entry.get("generator")
	if not generator is String or not GENERATORS.has(generator):
		fail.call("%s: \"generator\" must be one of %s" % [where, GENERATORS.keys()])
		return null
	var feature: Feature = Feature.new()
	feature.name = feature_name
	feature.generator = generator
	var required: Array = GENERATORS[generator][0]
	var optional: Array = GENERATORS[generator][1]
	var allowed: Array[String] = ["generator", "variants"]
	for key: String in required + optional:
		allowed.append(key)
	var ok: bool = true
	for key: String in JsonCheck.unknown_keys(entry, allowed):
		fail.call("%s: unknown field \"%s\"" % [where, key])
		ok = false
	var variants: Variant = entry.get("variants", 4)
	if JsonCheck.is_int(variants) and int(variants) >= 1 and int(variants) <= MAX_VARIANTS:
		feature.variants = int(variants)
	else:
		fail.call("%s: \"variants\" must be an integer from 1 to %d" % [where, MAX_VARIANTS])
		ok = false
	for key: String in required + optional:
		if not entry.has(key):
			if key in required:
				fail.call("%s: missing \"%s\"" % [where, key])
				ok = false
			continue
		var value: Variant = entry[key]
		if key in RANGE_PARAMS:
			if value is Array and (value as Array).size() == 2 and JsonCheck.is_number(value[0]) and JsonCheck.is_number(value[1]) and 0.0 < float(value[0]) and float(value[0]) <= float(value[1]):
				feature.params[key] = Vector2(float(value[0]), float(value[1]))
			else:
				fail.call("%s: \"%s\" must be [min, max] in metres, with 0 < min <= max" % [where, key])
				ok = false
		elif key in COLOR_PARAMS:
			if JsonCheck.is_color(value):
				feature.params[key] = Color.html(value).srgb_to_linear()
			else:
				fail.call("%s: \"%s\" must be a colour \"#rrggbb\"" % [where, key])
				ok = false
		elif key == "blades":
			if JsonCheck.is_int(value) and int(value) >= 1 and int(value) <= MAX_BLADES:
				feature.params[key] = int(value)
			else:
				fail.call("%s: \"blades\" must be an integer from 1 to %d" % [where, MAX_BLADES])
				ok = false
		elif key == "width":
			if JsonCheck.is_number(value) and float(value) > 0.0 and float(value) <= MAX_BLADE_WIDTH:
				feature.params[key] = float(value)
			else:
				fail.call("%s: \"width\" must be above 0 and at most %s metres" % [where, MAX_BLADE_WIDTH])
				ok = false
		elif key == "form":
			if value is String and value in TreeGen.FORMS:
				feature.params[key] = value
			else:
				fail.call("%s: \"form\" must be one of %s" % [where, TreeGen.FORMS])
				ok = false
	return feature if ok else null


static func _read_dither(data: Variant, fail: Callable) -> Dither:
	if not data is Dictionary:
		fail.call("\"dither\" isn't an object")
		return null
	var entry: Dictionary = data
	var dither: Dither = Dither.new()
	var ok: bool = true
	for key: String in JsonCheck.unknown_keys(entry, DITHER_FIELDS):
		fail.call("dither: unknown field \"%s\"" % key)
		ok = false
	var palette: Variant = entry.get("palette")
	if palette is Array and (palette as Array).size() >= 2 and (palette as Array).size() <= MAX_DITHER_COLORS:
		for value: Variant in palette:
			if JsonCheck.is_color(value):
				dither.palette.append(Color.html(value))
			else:
				fail.call("dither: palette colours must be \"#rrggbb\"")
				ok = false
				break
	else:
		fail.call("dither: \"palette\" must list 2 to %d colours" % MAX_DITHER_COLORS)
		ok = false
	if entry.has("cell_rows"):
		if JsonCheck.is_number(entry.cell_rows) and float(entry.cell_rows) >= 100.0:
			dither.cell_rows = float(entry.cell_rows)
		else:
			fail.call("dither: \"cell_rows\" must be at least 100")
			ok = false
	if entry.has("hue_weight"):
		if JsonCheck.is_number(entry.hue_weight) and float(entry.hue_weight) > 0.0:
			dither.hue_weight = float(entry.hue_weight)
		else:
			fail.call("dither: \"hue_weight\" must be above 0")
			ok = false
	return dither if ok else null


static func _read_tile(id: String, data: Variant, kit: FeatureKit, fail: Callable) -> TileDress:
	var where: String = "tile \"%s\"" % id
	if not data is Dictionary:
		fail.call("%s isn't an object" % where)
		return null
	var entry: Dictionary = data
	var dress: TileDress = TileDress.new()
	var ok: bool = true
	for key: String in JsonCheck.unknown_keys(entry, TILE_FIELDS):
		fail.call("%s: unknown field \"%s\"" % [where, key])
		ok = false
	for key: String in ["ground", "canopy"]:
		if entry.has(key):
			if JsonCheck.is_color(entry[key]):
				dress.set(key, Color.html(entry[key]).srgb_to_linear())
			else:
				fail.call("%s: \"%s\" must be a colour \"#rrggbb\"" % [where, key])
				ok = false
		elif key == "ground":
			fail.call("%s: missing \"ground\"" % where)
			ok = false
	for key: String in ["fill", "edge", "scatter"]:
		if not entry.has(key):
			continue
		if not entry[key] is Dictionary:
			fail.call("%s: \"%s\" must be an object of feature names" % [where, key])
			ok = false
			continue
		var table: Dictionary = entry[key]
		for feature_name: Variant in table:
			var amount: Variant = table[feature_name]
			if not kit.features.has(str(feature_name)):
				fail.call("%s: \"%s\" names no feature" % [where, feature_name])
				ok = false
			elif key == "fill" and JsonCheck.is_int(amount) and int(amount) >= 1:
				dress.fill[str(feature_name)] = int(amount)
			elif key == "edge" and JsonCheck.is_number(amount) and float(amount) > 0.0 and float(amount) <= 1.0:
				dress.edge[str(feature_name)] = float(amount)
			elif key == "scatter" and JsonCheck.is_number(amount) and float(amount) > 0.0 and float(amount) <= MAX_SCATTER:
				dress.scatter[str(feature_name)] = float(amount)
			else:
				var rule: String = "fill weights are whole numbers, at least 1"
				if key == "edge":
					rule = "edge densities are per square metre, above 0 and at most 1"
				elif key == "scatter":
					rule = "scatter densities are per square metre, above 0 and at most %s" % MAX_SCATTER
				fail.call("%s: %s" % [where, rule])
				ok = false
	if entry.has("spacing"):
		if JsonCheck.is_number(entry.spacing) and float(entry.spacing) >= 1.0:
			dress.spacing = float(entry.spacing)
		else:
			fail.call("%s: \"spacing\" must be at least 1 metre" % where)
			ok = false
	if entry.has("canopy_height"):
		if JsonCheck.is_number(entry.canopy_height) and float(entry.canopy_height) >= 1.0:
			dress.canopy_height = float(entry.canopy_height)
		else:
			fail.call("%s: \"canopy_height\" must be at least 1 metre" % where)
			ok = false
	if entry.has("detail"):
		if entry.detail is String and entry.detail in DETAILS:
			dress.detail = entry.detail
		else:
			fail.call("%s: \"detail\" must be one of %s" % [where, DETAILS])
			ok = false
	if dress.fills() and not dress.scatter.is_empty():
		fail.call("%s: a tile with \"fill\" has no walkable floor to \"scatter\" over" % where)
		ok = false
	if dress.fills() and not entry.has("canopy"):
		fail.call("%s: a tile with \"fill\" needs a \"canopy\" colour" % where)
		ok = false
	return dress if ok else null


## Variant `variant` of a feature for a region seed, generated once and kept.
func variant_mesh(feature_name: String, variant: int, region_seed: int, detail: FlatMesh.Detail = FlatMesh.Detail.GAMEPLAY) -> ArrayMesh:
	var key: String = "%s/%d/%d/%d" % [feature_name, variant, region_seed, detail]
	if not _meshes.has(key):
		_meshes[key] = generate(feature_name, variant, region_seed, detail).mesh()
	return _meshes[key]


## Variant `variant` of a feature for a region seed, as data.
func generate(feature_name: String, variant: int, region_seed: int, detail: FlatMesh.Detail = FlatMesh.Detail.GAMEPLAY) -> FlatMesh:
	var feature: Feature = features[feature_name]
	var seed_value: int = Seeds.derive(Seeds.derive_named(region_seed, "kit." + feature_name), variant)
	match feature.generator:
		"rock":
			return RockGen.generate(feature.params, seed_value, detail)
		"grass":
			return PlantGen.grass(feature.params, seed_value, detail)
		"flower":
			return PlantGen.flower(feature.params, seed_value, detail)
		_:
			return TreeGen.generate(feature.params, seed_value, detail)
