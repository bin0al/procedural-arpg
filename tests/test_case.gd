class_name TestCase
extends RefCounted
## Base class for tests run by res://tests/run_tests.gd. Every method named test_* is a test
## and runs on a fresh instance. Assertions record failures and let the test continue.
## Any engine or script error logged while a test runs also fails it.

var failures: PackedStringArray = PackedStringArray()


func fail(message: String) -> void:
	failures.append(message)


func assert_true(condition: bool, message: String = "") -> void:
	if not condition:
		fail(_describe("expected true", message))


func assert_false(condition: bool, message: String = "") -> void:
	if condition:
		fail(_describe("expected false", message))


## Strict equality: types must match too (1 and 1.0 are not equal). Arrays and
## dictionaries compare by content.
func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		fail(_describe("expected %s, got %s" % [var_to_str(expected), var_to_str(actual)], message))


func assert_ne(actual: Variant, unexpected: Variant, message: String = "") -> void:
	if typeof(actual) == typeof(unexpected) and actual == unexpected:
		fail(_describe("expected anything but %s" % var_to_str(unexpected), message))


## Golden-seed check: hashes generator output and compares it to a recorded value.
## A mismatch must be intentional; the message prints the new hash to record.
func assert_hash(data: PackedByteArray, expected_sha256: String, message: String = "") -> void:
	var actual: String = sha256_hex(data)
	if actual != expected_sha256:
		fail(_describe(
			"golden hash mismatch: expected %s, got %s (update the golden value only if the change is intentional)"
				% [expected_sha256, actual],
			message))


static func sha256_hex(data: PackedByteArray) -> String:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	if not data.is_empty():
		context.update(data)
	return context.finish().hex_encode()


## Recursively lists files under root whose names end with suffix, sorted.
static func find_files(root: String, suffix: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open(root)
	if dir == null:
		return found
	for file_name: String in dir.get_files():
		if file_name.ends_with(suffix):
			found.append(root.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		found.append_array(find_files(root.path_join(sub_dir), suffix))
	found.sort()
	return found


func _describe(detail: String, message: String) -> String:
	return detail if message.is_empty() else "%s: %s" % [message, detail]
