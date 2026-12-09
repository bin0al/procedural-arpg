extends TestCase
## Project-wide smoke checks. Catches scripts that only break at load time
## (untyped declarations are errors) even when no other test touches them.


func test_all_src_scripts_compile() -> void:
	for path: String in TestCase.find_files("res://src", ".gd"):
		var script: GDScript = load(path) as GDScript
		assert_true(script != null and script.can_instantiate(), "compiles: %s" % path)


func test_main_scene_instantiates() -> void:
	var main_path: String = ProjectSettings.get_setting("application/run/main_scene")
	var scene: PackedScene = load(main_path) as PackedScene
	assert_true(scene != null, "loads: %s" % main_path)
	if scene == null:
		return
	var root: Node = scene.instantiate()
	assert_true(root != null, "instantiates: %s" % main_path)
	if root != null:
		root.free()
