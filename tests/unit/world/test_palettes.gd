extends GutTest
## Dither palettes (Q5): palette files, which palette each tile draws in (RegionPalettes),
## region meshes split by palette with stencil-writing materials (RegionView,
## WorldMaterials), and one stencil-testing pass per palette (WorldStyle).

const PALETTE: String = """{
  "format_version": 1,
  "colors": ["#101a13", "#557a3a", "#e2b06c"],
  "hue_weight": 3
}"""


## The water test's pond: grass walled by forest round a pond.
static func _pond_map() -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(24, 16)
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	map.tile_ids = PackedStringArray(["forest.grass", "forest.dense_forest", "forest.water"])
	map.walkable_codes = PackedByteArray([0, 1, 0, 0])
	map.low_codes = PackedByteArray([0, 0, 0, 1])
	for y: int in map.size.y:
		for x: int in map.size.x:
			var edge: bool = x == 0 or y == 0 or x == map.size.x - 1 or y == map.size.y - 1
			map.codes.append(2 if edge else (3 if Rect2i(10, 5, 4, 6).has_point(Vector2i(x, y)) else 1))
			map.heights.append(40)
	return map


static func _forest_kit(tiles: TileRegistry) -> FeatureKit:
	return FeatureKit.load_set("forest", tiles).kit


func test_every_palette_file_loads() -> void:
	var loaded: Palette.Set = Palette.load_dir()
	assert_eq(loaded.errors, PackedStringArray())
	assert_true(loaded.has("forest"))
	assert_true(loaded.has("water"))
	for palette: Palette in loaded.palettes.values():
		assert_between(palette.colors.size(), 2, Palette.MAX_COLORS, palette.name)


func test_palette_parse() -> void:
	var errors: PackedStringArray = PackedStringArray()
	var palette: Palette = Palette.parse("test", PALETTE, errors)
	assert_eq(errors, PackedStringArray())
	assert_eq(palette.colors, PackedColorArray([Color.html("#101a13"), Color.html("#557a3a"), Color.html("#e2b06c")]))
	assert_eq(palette.hue_weight, 3.0)


func test_palette_errors() -> void:
	var cases: Dictionary[String, String] = {
		"colours must be": PALETTE.replace("#557a3a", "green"),
		"must list 2 to": PALETTE.replace("\"#101a13\", \"#557a3a\", ", ""),
		"\"hue_weight\" must be": PALETTE.replace("3", "0"),
		"unknown field": PALETTE.replace("hue_weight", "hue"),
		"format_version": PALETTE.replace("1,", "2,"),
	}
	for expected: String in cases:
		var errors: PackedStringArray = PackedStringArray()
		assert_null(Palette.parse("test", cases[expected], errors), expected)
		assert_true(" ".join(errors).contains(expected), "%s: %s" % [expected, errors])


func test_region_palettes_number_the_kits_first() -> void:
	var tiles: TileRegistry = TileRegistry.load_dir()
	var palettes: RegionPalettes = RegionPalettes.build(_pond_map(), _forest_kit(tiles))
	assert_eq(palettes.names, PackedStringArray(["forest", "water"]))
	assert_eq(palettes.by_code, PackedInt32Array([0, 0, 0, 1]), "void, grass, forest, water")
	var none: RegionPalettes = RegionPalettes.build(_pond_map(), null)
	assert_eq(none.names, PackedStringArray(), "no kit, no dithering")
	assert_eq(none.by_code, PackedInt32Array([0, 0, 0, 0]))


func test_water_gets_its_own_mesh_and_stencil() -> void:
	var tiles: TileRegistry = TileRegistry.load_dir()
	var view: RegionView = RegionView.build(_pond_map(), tiles, null, _forest_kit(tiles))
	add_child_autofree(view)
	var water: MeshInstance3D = view.find_child("Water_1", true, false)
	assert_not_null(water, "water draws in palette 1")
	assert_null(view.find_child("Water", true, false), "and nothing in palette 0 is water")
	assert_eq(water.material_override, view.materials.group(1).water)
	assert_string_contains(water.material_override.shader.code, "stencil_mode write, compare_always, 1;")
	var floor_mesh: MeshInstance3D = view.find_child("Floor", true, false)
	assert_string_contains(floor_mesh.material_override.shader.code, "stencil_mode write, compare_always, 0;", "palette 0 writes too")


func test_fading_and_following_cover_every_palette() -> void:
	var materials: WorldMaterials = WorldMaterials.new()
	materials.group(0)
	materials.group(2)
	assert_eq(materials.fading().size(), 4)
	assert_eq(materials.following_players().size(), 6)
	materials.camera_direction = Vector3.UP
	assert_eq(materials.group(2).walls.get_shader_parameter("camera_direction"), Vector3.UP)
	assert_eq(materials.group(5).features.get_shader_parameter("camera_direction"), Vector3.UP, "groups made later get it too")


func test_a_pass_per_palette() -> void:
	var style: WorldStyle = WorldStyle.new()
	style.environment = Environment.new()
	style.sun = DirectionalLight3D.new()
	add_child_autofree(style)
	add_child_autofree(style.sun)
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	style.attach(camera)
	assert_eq(camera.get_child_count(), 0, "nothing to dither yet")
	assert_eq(style.environment.tonemap_mode, Environment.TONE_MAPPER_FILMIC)
	style.use_palettes(PackedStringArray(["forest", "water"]))
	assert_true(style.is_dithering())
	assert_eq(camera.get_child_count(), 2)
	assert_string_contains(style.pass_materials[1].shader.code, "stencil_mode read, compare_equal, 1;")
	assert_eq(style.environment.tonemap_mode, Environment.TONE_MAPPER_LINEAR, "the passes tonemap")
	assert_eq(style.environment.tonemap_exposure, 1.0)
	var water: Palette = Palette.load_dir().get_palette("water")
	var first: Color = water.colors[0]
	assert_eq(style.pass_materials[1].get_shader_parameter("palette")[0], Vector3(first.r, first.g, first.b), "colours go out as authored")
	style.use_palettes(PackedStringArray())
	await wait_process_frames(1)
	assert_eq(camera.get_child_count(), 0)
	assert_eq(style.environment.tonemap_mode, Environment.TONE_MAPPER_FILMIC)
	assert_eq(style.environment.tonemap_exposure, WorldStyle.EXPOSURE)
