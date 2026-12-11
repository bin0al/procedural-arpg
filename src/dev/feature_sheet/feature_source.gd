extends ContactSheetSource
## Every feature of a kit (data/kits/) side by side, one region seed per cell, so the
## generators (TreeGen, RockGen) can be reviewed together. `-- --inspection` shows the
## inspection detail level, `-- --kit=<tile set>` another kit.

const PLATE_COLOR: Color = Color(0.13, 0.16, 0.11)

var _kit: FeatureKit


func build_cell(seed_value: int) -> Node:
	var kit: FeatureKit = _load_kit()
	var root: Node3D = Node3D.new()
	if kit == null:
		return root
	var detail: FlatMesh.Detail = FlatMesh.Detail.INSPECTION if "--inspection" in OS.get_cmdline_user_args() else FlatMesh.Detail.GAMEPLAY
	var x: float = 0.0
	for feature_name: String in kit.features:
		var mesh: FlatMesh = kit.generate(feature_name, 0, seed_value, detail)
		var box: AABB = mesh.aabb()
		x += -box.position.x
		var instance: MeshInstance3D = MeshInstance3D.new()
		instance.mesh = mesh.mesh()
		instance.material_override = _material()
		instance.position = Vector3(x, 0.0, 0.0)
		root.add_child(instance)
		x += box.end.x + 1.0
	var plate: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(x + 2.0, 8.0)
	plate.mesh = plane
	var plate_material: StandardMaterial3D = StandardMaterial3D.new()
	plate_material.albedo_color = PLATE_COLOR
	plate.material_override = plate_material
	plate.position = Vector3(x * 0.5 - 0.5, 0.0, 0.0)
	root.add_child(plate)
	return root


func cell_title(seed_value: int) -> String:
	return "region seed %d" % seed_value


func sheet_title() -> String:
	var kit: FeatureKit = _load_kit()
	return "Features: %s (%s)" % [kit.tile_set if kit != null else "no kit", ", ".join(kit.features.keys()) if kit != null else ""]


func _load_kit() -> FeatureKit:
	if _kit == null:
		var set_name: String = "forest"
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with("--kit="):
				set_name = arg.trim_prefix("--kit=")
		var loaded: FeatureKit.Result = FeatureKit.load_set(set_name)
		if loaded.kit == null:
			push_error("Kit %s: %s" % [set_name, loaded.errors if not loaded.errors.is_empty() else "none"])
		_kit = loaded.kit
	return _kit


static func _material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	return material
