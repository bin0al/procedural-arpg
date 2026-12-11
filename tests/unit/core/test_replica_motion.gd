extends GutTest
## ReplicaMotion: interpolating replicated positions between snapshots.


func test_interpolates_between_samples() -> void:
	var motion: ReplicaMotion = ReplicaMotion.new()
	motion.push(10, Vector3(0.0, 0.0, 0.0), Vector3.FORWARD)
	motion.push(12, Vector3(2.0, 0.0, 0.0), Vector3.FORWARD)
	motion.sample(11.0)
	assert_almost_eq(motion.position.x, 1.0, 0.0001)
	motion.sample(11.5)
	assert_almost_eq(motion.position.x, 1.5, 0.0001)


func test_holds_at_the_ends() -> void:
	var motion: ReplicaMotion = ReplicaMotion.new()
	motion.push(10, Vector3(1.0, 0.0, 0.0), Vector3.FORWARD)
	motion.push(12, Vector3(3.0, 0.0, 0.0), Vector3.FORWARD)
	motion.sample(5.0)
	assert_almost_eq(motion.position.x, 1.0, 0.0001, "before the oldest")
	motion.sample(20.0)
	assert_almost_eq(motion.position.x, 3.0, 0.0001, "never extrapolates")


func test_facing_turns_the_short_way() -> void:
	var motion: ReplicaMotion = ReplicaMotion.new()
	var left: Vector3 = Vector3(sin(deg_to_rad(170.0)), 0.0, cos(deg_to_rad(170.0)))
	var right: Vector3 = Vector3(sin(deg_to_rad(-170.0)), 0.0, cos(deg_to_rad(-170.0)))
	motion.push(0, Vector3.ZERO, left)
	motion.push(2, Vector3.ZERO, right)
	motion.sample(1.0)
	assert_almost_eq(rad_to_deg(absf(atan2(motion.facing.x, motion.facing.z))), 180.0, 0.01, "through 180, not 0")


func test_old_or_repeated_ticks_are_ignored() -> void:
	var motion: ReplicaMotion = ReplicaMotion.new()
	motion.push(10, Vector3(1.0, 0.0, 0.0), Vector3.FORWARD)
	motion.push(10, Vector3(9.0, 0.0, 0.0), Vector3.FORWARD)
	motion.push(8, Vector3(9.0, 0.0, 0.0), Vector3.FORWARD)
	motion.sample(10.0)
	assert_almost_eq(motion.position.x, 1.0, 0.0001)


func test_keeps_only_the_newest_samples() -> void:
	var motion: ReplicaMotion = ReplicaMotion.new()
	for tick: int in 20:
		motion.push(tick, Vector3(float(tick), 0.0, 0.0), Vector3.FORWARD)
	motion.sample(0.0)
	assert_almost_eq(motion.position.x, float(20 - ReplicaMotion.CAPACITY), 0.0001)
