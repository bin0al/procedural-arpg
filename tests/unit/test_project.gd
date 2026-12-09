extends GutTest
## Project-wide smoke checks. Catches scripts that only break at load time
## (untyped declarations are errors) even when no other test touches them.
## Test scripts are included because GUT skips a test file that fails to parse
## with only a warning, which would otherwise let broken tests pass silently.


func test_all_src_scripts_compile() -> void:
	_assert_scripts_compile("res://src")


func test_all_test_scripts_compile() -> void:
	_assert_scripts_compile("res://tests")


func test_main_scene_instantiates() -> void:
	var main_path: String = ProjectSettings.get_setting("application/run/main_scene")
	var scene: PackedScene = load(main_path) as PackedScene
	assert_not_null(scene, "loads: %s" % main_path)
	if scene == null:
		return
	var root: Node = scene.instantiate()
	assert_not_null(root, "instantiates: %s" % main_path)
	if root != null:
		root.free()


func _assert_scripts_compile(root: String) -> void:
	var paths: PackedStringArray = Golden.find_files(root, ".gd")
	assert_gt(paths.size(), 0, "found scripts under %s" % root)
	for path: String in paths:
		var script: GDScript = load(path) as GDScript
		assert_true(script != null and script.can_instantiate(), "compiles: %s" % path)
