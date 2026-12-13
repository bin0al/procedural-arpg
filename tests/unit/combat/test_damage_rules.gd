extends GutTest


func test_guard_covers_the_facing_half() -> void:
	var facing: Vector3 = Vector3.FORWARD
	assert_true(DamageRules.is_in_front(facing, Vector3(0.0, 0.0, -3.0), 180.0), "ahead")
	assert_true(DamageRules.is_in_front(facing, Vector3(2.0, 0.0, -0.1), 180.0), "just in front of the side")
	assert_false(DamageRules.is_in_front(facing, Vector3(2.0, 0.0, 0.1), 180.0), "just behind the side")
	assert_false(DamageRules.is_in_front(facing, Vector3(0.0, 0.0, 3.0), 180.0), "behind")
	assert_true(DamageRules.is_in_front(facing, Vector3.ZERO, 180.0), "on top counts as in front")
	assert_false(DamageRules.is_in_front(facing, Vector3(2.0, 0.0, -2.1), 60.0), "outside a narrow arc")


func test_parry_window() -> void:
	assert_true(DamageRules.is_parry(0.0, 0.2))
	assert_true(DamageRules.is_parry(0.2, 0.2))
	assert_false(DamageRules.is_parry(0.25, 0.2))
	assert_false(DamageRules.is_parry(0.0, 0.0), "a zero window never parries")


func _guard(block: float, parry: float) -> GuardSpec:
	var guard: GuardSpec = GuardSpec.new()
	guard.block_reduction = block
	guard.parry_reduction = parry
	return guard
