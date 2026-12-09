extends GutTest
## Guards the RNG every generator depends on. If the golden values change after a Godot
## upgrade, all seeded content changes with them: investigate before updating.

const GOLDEN_SEED: int = 12345
## Recorded with Godot 4.7.2: four randi() draws, then four randi_range(0, 99) draws.
const GOLDEN_DRAWS: Array[int] = [1321476956, 17539747, 3348728241, 2863338820, 6, 69, 41, 88]


func test_same_seed_gives_same_sequence() -> void:
	var a: RandomNumberGenerator = RandomNumberGenerator.new()
	var b: RandomNumberGenerator = RandomNumberGenerator.new()
	a.seed = 20261209
	b.seed = 20261209
	var diverged_at: int = -1
	for i: int in 1000:
		if a.randi() != b.randi():
			diverged_at = i
			break
	assert_eq(diverged_at, -1, "sequences diverged")


func test_rng_matches_golden_values() -> void:
	assert_eq(_draws(GOLDEN_SEED), GOLDEN_DRAWS, "RandomNumberGenerator output for seed %d" % GOLDEN_SEED)


func test_sha256_helper_known_vector() -> void:
	assert_eq(
		Golden.sha256_hex("abc".to_utf8_buffer()),
		"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")


func _draws(seed_value: int) -> Array[int]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var draws: Array[int] = []
	for i: int in 4:
		draws.append(rng.randi())
	for i: int in 4:
		draws.append(rng.randi_range(0, 99))
	return draws
