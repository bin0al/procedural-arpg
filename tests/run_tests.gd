extends SceneTree
## Interim headless test runner. The test framework (GUT vs gdUnit4) is still an open decision;
## this keeps tests running without an addon until then.
##
## Run (import first so class_name scripts are registered):
##   godot --headless --path . --import
##   godot --headless --path . -s res://tests/run_tests.gd [-- --filter=<text>]
##
## Runs every test_* method in res://tests/**/test_*.gd (see TestCase).
## Exit code 0 when everything passes, 1 otherwise.

const TEST_ROOT: String = "res://tests"


## Collects engine and script errors so a test that hits a runtime error fails
## instead of passing silently. Loggers can be called from any thread.
class ErrorCollector extends Logger:
	var _mutex: Mutex = Mutex.new()
	var _errors: PackedStringArray = PackedStringArray()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var text: String = rationale if not rationale.is_empty() else code
		_mutex.lock()
		_errors.append("error: %s (%s:%d, %s)" % [text, file, line, function])
		_mutex.unlock()

	func take() -> PackedStringArray:
		_mutex.lock()
		var taken: PackedStringArray = _errors
		_errors = PackedStringArray()
		_mutex.unlock()
		return taken


func _initialize() -> void:
	var filter: String = _user_arg("--filter=")
	var errors: ErrorCollector = ErrorCollector.new()
	OS.add_logger(errors)

	var passed: int = 0
	var failed: int = 0
	for path: String in TestCase.find_files(TEST_ROOT, ".gd"):
		if not path.get_file().begins_with("test_"):
			continue
		var short_path: String = path.trim_prefix(TEST_ROOT + "/")
		var script: GDScript = load(path) as GDScript
		var load_errors: PackedStringArray = errors.take()
		if script == null or not script.can_instantiate() or not load_errors.is_empty():
			failed += 1
			_report(short_path, ["does not load"] + Array(load_errors))
			continue

		for method: Dictionary in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			var test_id: String = "%s:%s" % [short_path, method_name]
			if not filter.is_empty() and not test_id.contains(filter):
				continue
			var test: TestCase = script.new() as TestCase
			if test == null:
				failed += 1
				_report(test_id, ["script does not extend TestCase"])
				break
			test.call(method_name)
			var problems: PackedStringArray = test.failures.duplicate()
			problems.append_array(errors.take())
			if problems.is_empty():
				passed += 1
				print("  ok    %s" % test_id)
			else:
				failed += 1
				_report(test_id, Array(problems))

	OS.remove_logger(errors)
	print("\n%d passed, %d failed" % [passed, failed])
	if passed + failed == 0:
		print("No tests ran.")
		quit(1)
		return
	quit(0 if failed == 0 else 1)


func _report(test_id: String, problems: Array) -> void:
	print("  FAIL  %s" % test_id)
	for problem: Variant in problems:
		print("        %s" % problem)


func _user_arg(prefix: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return ""
