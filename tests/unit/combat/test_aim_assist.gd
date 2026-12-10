extends GutTest
## Angular-remapping aim assist: bends stick angles towards targets without sticking.


func test_no_targets_leaves_the_aim_alone() -> void:
	assert_eq(AimAssist.remap(1.0, PackedFloat64Array(), PackedFloat64Array()), 1.0)


func test_outside_every_window_the_aim_is_the_stick() -> void:
	assert_almost_eq(AimAssist.remap(0.5, _angles([0.0]), _angles([0.2])), 0.5, 1e-9)


func test_inside_a_window_the_aim_bends_towards_the_target() -> void:
	var out: float = AimAssist.remap(0.1, _angles([0.0]), _angles([0.2]))
	assert_almost_eq(out, 0.05, 1e-9, "half-way out points a quarter of the way out")
	assert_almost_eq(AimAssist.remap(-0.1, _angles([0.0]), _angles([0.2])), -0.05, 1e-9)


func test_window_edges_match_the_stick() -> void:
	assert_almost_eq(AimAssist.remap(0.1999, _angles([0.0]), _angles([0.2])), 0.1999, 0.001)
	assert_almost_eq(AimAssist.remap(-0.1999, _angles([0.0]), _angles([0.2])), -0.1999, 0.001)


func test_windows_work_across_the_wrap() -> void:
	var out: float = AimAssist.remap(-PI + 0.05, _angles([PI - 0.05]), _angles([0.2]))
	assert_almost_eq(angle_difference(PI - 0.05, out), 0.05, 1e-6, "0.1 out of a 0.2 window points 0.05 out")


func test_overlapping_windows_split_halfway_between_targets() -> void:
	var angles: PackedFloat64Array = _angles([0.0, 0.2])
	var windows: PackedFloat64Array = _angles([0.35, 0.35])
	assert_almost_eq(AimAssist.remap(0.1, angles, windows), 0.1, 1e-6, "the split point is unmoved")
	assert_lt(AimAssist.remap(0.09, angles, windows), 0.09, "left of the split bends to the first")
	assert_gt(AimAssist.remap(0.11, angles, windows), 0.11, "right of the split bends to the second")


func test_mapping_is_continuous_and_keeps_every_direction_reachable() -> void:
	var angles: PackedFloat64Array = _angles([-2.0, 0.0, 0.15, 0.4, 3.1])
	var windows: PackedFloat64Array = _angles([0.35, 0.3, 0.25, 0.14, 0.2])
	var steps: int = 4000
	var previous: float = AimAssist.remap(-PI, angles, windows)
	var travelled: float = 0.0
	for i: int in range(1, steps + 1):
		var raw: float = -PI + TAU * float(i) / float(steps)
		var out: float = AimAssist.remap(raw, angles, windows)
		var step: float = angle_difference(previous, out)
		assert_true(step >= -1e-9 and step < 0.02, "monotonic, no jumps at %.3f" % raw)
		travelled += step
		previous = out
	assert_almost_eq(travelled, TAU, 1e-6, "one turn of the stick is one turn of the aim")


func test_window_narrows_with_distance_within_limits() -> void:
	assert_almost_eq(AimAssist.window(1.0), AimAssist.MAX_WINDOW, 1e-9)
	assert_almost_eq(AimAssist.window(40.0), AimAssist.MIN_WINDOW, 1e-9)
	assert_lt(AimAssist.window(10.0), AimAssist.window(6.0))


func _angles(values: Array[float]) -> PackedFloat64Array:
	return PackedFloat64Array(values)
