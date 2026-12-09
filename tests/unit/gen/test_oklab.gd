extends GutTest
## Reference values: Björn Ottosson's OKLab for the linear sRGB primaries.

const EPSILON: float = 1e-4


func test_primaries_match_reference() -> void:
	_assert_vec3(OkLab.from_linear(Vector3(1, 1, 1)), Vector3(1.0, 0.0, 0.0), "white")
	_assert_vec3(OkLab.from_linear(Vector3(1, 0, 0)), Vector3(0.62796, 0.22486, 0.12585), "red")
	_assert_vec3(OkLab.from_linear(Vector3(0, 1, 0)), Vector3(0.86644, -0.23389, 0.17950), "green")
	_assert_vec3(OkLab.from_linear(Vector3(0, 0, 1)), Vector3(0.45201, -0.03246, -0.31153), "blue")


func test_round_trip_linear() -> void:
	var rng: RandomNumberGenerator = Seeds.make_rng(1)
	for i: int in 200:
		var rgb: Vector3 = Vector3(rng.randf(), rng.randf(), rng.randf())
		_assert_vec3(OkLab.to_linear(OkLab.from_linear(rgb)), rgb, "round trip %s" % rgb, 1e-6)


func test_gray_lightness_is_cube_root() -> void:
	assert_almost_eq(OkLab.lightness_from_gray(0.18), 0.56462, EPSILON)
	assert_almost_eq(OkLab.from_linear(Vector3(0.18, 0.18, 0.18)).x, OkLab.lightness_from_gray(0.18), 1e-6)


func test_dye_keeps_lightness_and_hue_in_gamut() -> void:
	var hue: float = deg_to_rad(200.0)
	var lch: Vector3 = OkLab.to_lch(OkLab.from_color(OkLab.dye(0.6, 0.05, hue)))
	assert_almost_eq(lch.x, 0.6, EPSILON, "lightness")
	assert_almost_eq(lch.y, 0.05, EPSILON, "chroma")
	assert_almost_eq(angle_difference(lch.z, hue), 0.0, 1e-3, "hue")


func test_dye_clips_chroma_but_keeps_lightness_and_hue() -> void:
	var hue: float = deg_to_rad(30.0)
	var color: Color = OkLab.dye(0.92, 0.4, hue)
	for channel: float in [color.r, color.g, color.b]:
		assert_between(channel, 0.0, 1.0)
	var lch: Vector3 = OkLab.to_lch(OkLab.from_color(color))
	assert_almost_eq(lch.x, 0.92, 1e-3, "lightness kept")
	assert_lt(lch.y, 0.4, "chroma reduced")
	assert_almost_eq(angle_difference(lch.z, hue), 0.0, 1e-2, "hue kept")


func test_zero_chroma_dye_is_neutral_gray() -> void:
	var color: Color = OkLab.dye(0.5, 0.0, 1.0)
	assert_almost_eq(color.r, color.g, 1e-5)
	assert_almost_eq(color.g, color.b, 1e-5)


func _assert_vec3(actual: Vector3, expected: Vector3, label: String, epsilon: float = EPSILON) -> void:
	var diff: Vector3 = (actual - expected).abs()
	assert_lte(maxf(diff.x, maxf(diff.y, diff.z)), epsilon, "%s: expected %s, got %s" % [label, expected, actual])
