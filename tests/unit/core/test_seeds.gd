extends GutTest
## Golden values were cross-checked against an independent Python implementation.
## Changing any of them changes every generated world: only update deliberately.

## [text, seed, MurmurHash3 x86_32]: published reference vectors.
const MURMUR_VECTORS: Array = [
	["", 0, 0],
	["", 1, 1364076727],
	["hello", 0, 613153351],
	["Hello, world!", 1234, 4210478515],
	["The quick brown fox jumps over the lazy dog", 0, 776992547],
	["abc", 4294967295, 4236296879],
]

## [seed, salt, Seeds.derive]
const DERIVE_GOLDEN: Array = [
	[0, 0, 3518389015120541166],
	[12345, 0, 4205789296857467127],
	[12345, 1, 5243971951019930060],
	[12345, 2, 7262333305909401797],
	[-1, 7, 5176632666284531294],
	[9223372036854775807, -5, 9008585254859938434],
]

## [seed, name, Seeds.derive_named]
const NAMED_GOLDEN: Array = [
	[12345, "mapgen.layout", 3386928732776810988],
	[12345, "mapgen.props", 1186048912007407904],
	[0, "", 5531710261730825079],
	[-42, "émblème", 1974144315331047427],
]


func test_murmur3_matches_reference_vectors() -> void:
	for vector: Array in MURMUR_VECTORS:
		var text: String = vector[0]
		assert_eq(Seeds.murmur3_32(text.to_utf8_buffer(), vector[1]), vector[2], "murmur3(%s, %d)" % [text, vector[1]])


func test_derive_matches_golden_values() -> void:
	for golden: Array in DERIVE_GOLDEN:
		assert_eq(Seeds.derive(golden[0], golden[1]), golden[2], "derive(%d, %d)" % [golden[0], golden[1]])


func test_derive_named_matches_golden_values() -> void:
	for golden: Array in NAMED_GOLDEN:
		assert_eq(Seeds.derive_named(golden[0], golden[1]), golden[2], "derive_named(%d, %s)" % [golden[0], golden[1]])


func test_attempt_seeds_are_distinct_and_non_negative() -> void:
	var seen: Dictionary[int, bool] = {}
	var negative: int = 0
	for attempt: int in 10000:
		var derived: int = Seeds.derive(777, attempt)
		seen[derived] = true
		if derived < 0:
			negative += 1
	assert_eq(seen.size(), 10000, "no collisions across 10k attempts")
	assert_eq(negative, 0, "derived seeds are non-negative")


func test_streams_are_independent_of_attempts() -> void:
	# Same seed, different domains: a named stream never equals an attempt seed.
	assert_ne(Seeds.derive_named(5, "a"), Seeds.derive(5, 0))
	assert_ne(Seeds.derive_named(5, "layout"), Seeds.derive_named(5, "props"))


func test_make_rng_is_seeded() -> void:
	var a: RandomNumberGenerator = Seeds.make_rng(99)
	var b: RandomNumberGenerator = Seeds.make_rng(99)
	assert_eq(a.randi(), b.randi())
