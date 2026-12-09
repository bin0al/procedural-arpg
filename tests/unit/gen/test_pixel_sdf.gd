extends GutTest

const MOTIF_SHEET_SOURCE: String = "res://src/gen/sdf/motif_sdf_sheet_source.gd"
## PixelSdf.generate(example motif seed 3, 11x11, scale 8, spread 2, padding 2).
## Recorded with Godot 4.7.2. Only update deliberately.
const GOLDEN_MOTIF_FIELD: String = "192d60677ef979fe5c1d955c182530f2925b0bf06b0a49bcda36afe08b398253"


func test_distance_transform_matches_brute_force() -> void:
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(1, "test.sdf"))
	for trial: int in 12:
		var width: int = rng.randi_range(1, 17)
		var height: int = rng.randi_range(1, 13)
		var features: PackedByteArray = PackedByteArray()
		features.resize(width * height)
		for i: int in features.size():
			features[i] = 1 if rng.randf() < 0.15 else 0
		features[rng.randi_range(0, features.size() - 1)] = 1
		var fast: PackedInt32Array = PixelSdf.squared_distances(features, width, height)
		var slow: PackedInt32Array = _brute_force(features, width, height)
		assert_eq(fast, slow, "trial %d (%dx%d)" % [trial, width, height])


func test_no_features_reports_unreachable() -> void:
	var features: PackedByteArray = PackedByteArray()
	features.resize(12)
	var distances: PackedInt32Array = PixelSdf.squared_distances(features, 4, 3)
	for value: int in distances:
		assert_gte(value, 49)


func test_single_pixel_field_values() -> void:
	# One art pixel, scale 1, spread 2, padding 2: a 5x5 field with the pixel in the middle.
	var field: Image = PixelSdf.generate(PackedByteArray([1]), 1, 1, 1, 2.0, 2)
	assert_eq(field.get_size(), Vector2i(5, 5))
	assert_eq(field.get_format(), Image.FORMAT_L8)
	var data: PackedByteArray = field.get_data()
	assert_eq(data[2 * 5 + 2], 159, "centre: 0.5 art px inside -> 0.625")
	assert_eq(data[2 * 5 + 3], 96, "side neighbour: 0.5 art px outside -> 0.375")
	assert_eq(data[0], 0, "corner: beyond the spread")


func test_mirrored_art_gives_mirrored_field() -> void:
	var mask: PackedByteArray = PackedByteArray([1, 0, 0, 1, 1, 0, 0, 0, 0])
	var mirrored: PackedByteArray = PackedByteArray([0, 0, 1, 0, 1, 1, 0, 0, 0])
	var field: Image = PixelSdf.generate(mask, 3, 3, 4, 2.0, 1)
	var other: Image = PixelSdf.generate(mirrored, 3, 3, 4, 2.0, 1)
	other.flip_x()
	assert_eq(field.get_data(), other.get_data())


func test_mask_from_image_uses_alpha() -> void:
	var image: Image = Image.create_empty(2, 1, false, Image.FORMAT_RGBA8)
	image.set_pixel(0, 0, Color(1, 0, 0, 1))
	image.set_pixel(1, 0, Color(1, 1, 1, 0))
	assert_eq(PixelSdf.mask_from_image(image), PackedByteArray([1, 0]))


func test_motif_field_matches_golden_hash() -> void:
	var source: ContactSheetSource = (load(MOTIF_SHEET_SOURCE) as GDScript).new() as ContactSheetSource
	var mask: PackedByteArray = source.call("example_motif", 3)
	var field: Image = PixelSdf.generate(mask, 11, 11, 8, 2.0, 2)
	assert_eq(Golden.image_hex(field), GOLDEN_MOTIF_FIELD)


func _brute_force(features: PackedByteArray, width: int, height: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	result.resize(width * height)
	for y: int in height:
		for x: int in width:
			var best: int = 1 << 30
			for fy: int in height:
				for fx: int in width:
					if features[fy * width + fx] != 0:
						best = mini(best, (x - fx) * (x - fx) + (y - fy) * (y - fy))
			result[y * width + x] = best
	return result
