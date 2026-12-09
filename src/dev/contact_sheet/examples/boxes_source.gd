extends ContactSheetSource
## Example 3D source: a few random boxes on a ground plate. Shows the 3D cell path
## (auto camera, light and environment); real generators replace it.


func build_cell(seed_value: int) -> Node:
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(seed_value, "example.boxes"))
	var root: Node3D = Node3D.new()

	var ground: MeshInstance3D = MeshInstance3D.new()
	var plate: BoxMesh = BoxMesh.new()
	plate.size = Vector3(5.0, 0.1, 5.0)
	ground.mesh = plate
	ground.position = Vector3(0.0, -0.05, 0.0)
	root.add_child(ground)

	for i: int in rng.randi_range(3, 7):
		var box: MeshInstance3D = MeshInstance3D.new()
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = Vector3(rng.randf_range(0.4, 1.2), rng.randf_range(0.4, 2.0), rng.randf_range(0.4, 1.2))
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = Color.from_hsv(rng.randf(), 0.45, 0.85)
		mesh.material = material
		box.mesh = mesh
		box.position = Vector3(rng.randf_range(-2.0, 2.0), mesh.size.y * 0.5, rng.randf_range(-2.0, 2.0))
		root.add_child(box)
	return root
