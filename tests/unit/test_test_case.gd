extends TestCase
## Checks the interim test helpers themselves.


func test_sha256_hex_known_vector() -> void:
	assert_eq(
		TestCase.sha256_hex("abc".to_utf8_buffer()),
		"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")


func test_assert_eq_is_type_strict() -> void:
	var probe: TestCase = TestCase.new()
	probe.assert_eq(1, 1.0)
	probe.assert_eq([1, 2], [1, 2])
	assert_eq(probe.failures.size(), 1, "only the int/float comparison fails")


func test_assert_hash_reports_mismatch() -> void:
	var probe: TestCase = TestCase.new()
	probe.assert_hash("abc".to_utf8_buffer(), "0000")
	assert_eq(probe.failures.size(), 1)
