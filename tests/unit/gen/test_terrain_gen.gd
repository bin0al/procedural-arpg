extends GutTest
## The parametric terrain generators (E8, Q27): TreeGen, RockGen and PlantGen are pure
## and deterministic, their detail levels differ, and golden hashes pin their output.

const CONIFER: Dictionary = {"form": "conifer", "height": Vector2(7.0, 10.0), "trunk": Color(0.07, 0.04, 0.03), "foliage": Color(0.03, 0.09, 0.04)}
const BROADLEAF: Dictionary = {"form": "broadleaf", "height": Vector2(5.5, 7.5), "trunk": Color(0.08, 0.05, 0.03), "foliage": Color(0.06, 0.13, 0.03)}
const ROCK: Dictionary = {"size": Vector2(0.4, 1.3), "color": Color(0.15, 0.14, 0.11), "moss": Color(0.05, 0.08, 0.03)}
const GOLDEN_CONIFER: String = "afff8f342414ed76ae9a461697d144b73f0e6a5b8283cc9a4f1ddea34e35949b"
const GOLDEN_BROADLEAF: String = "5e46539b619f424ce3a22a25ecc2e83f190361a0154d53d16e53f15056d9ff91"
const GOLDEN_ROCK: String = "139804ebbe09225b9a662589d754ff3e83ccaaeb84109bdad09d52dd303d09b2"
const GRASS: Dictionary = {"height": Vector2(0.45, 0.85), "color": Color(0.05, 0.12, 0.03), "tip": Color(0.25, 0.33, 0.08), "blades": 8, "width": 0.045}
const FLOWER: Dictionary = {"height": Vector2(0.3, 0.5), "stem": Color(0.05, 0.1, 0.03), "color": Color(0.8, 0.78, 0.7), "center": Color(0.7, 0.4, 0.02)}
const GOLDEN_GRASS: String = "87b7e25f14c9e5d784b10464343d661729f995ca4b8767d43ae87965e6d17bca"
const GOLDEN_FLOWER: String = "7fba370f0bd685a2f8ff57893d329f4c4a19d52740cc24d2831361f6d441a1ed"
const REED: Dictionary = {"height": Vector2(0.95, 1.4), "color": Color(0.05, 0.12, 0.02), "tip": Color(0.2, 0.25, 0.06), "head": Color(0.1, 0.04, 0.02), "stems": 8}
const GOLDEN_REED: String = "356b7b1d8b0b3b2995bfffd95408d26d76d794efc93522e576c218039f9ecaea"


func test_same_seed_same_mesh() -> void:
	assert_eq(TreeGen.generate(CONIFER, 7, FlatMesh.Detail.GAMEPLAY).to_bytes(), TreeGen.generate(CONIFER, 7, FlatMesh.Detail.GAMEPLAY).to_bytes())
	assert_eq(RockGen.generate(ROCK, 7, FlatMesh.Detail.GAMEPLAY).to_bytes(), RockGen.generate(ROCK, 7, FlatMesh.Detail.GAMEPLAY).to_bytes())
	assert_ne(TreeGen.generate(CONIFER, 7, FlatMesh.Detail.GAMEPLAY).to_bytes(), TreeGen.generate(CONIFER, 8, FlatMesh.Detail.GAMEPLAY).to_bytes())


func test_inspection_has_more_detail() -> void:
	for params: Dictionary in [CONIFER, BROADLEAF]:
		assert_gt(TreeGen.generate(params, 3, FlatMesh.Detail.INSPECTION).triangle_count(), TreeGen.generate(params, 3, FlatMesh.Detail.GAMEPLAY).triangle_count())
	assert_gt(RockGen.generate(ROCK, 3, FlatMesh.Detail.INSPECTION).triangle_count(), RockGen.generate(ROCK, 3, FlatMesh.Detail.GAMEPLAY).triangle_count())


func test_trees_stand_on_the_origin_within_their_height() -> void:
	for seed_value: int in 10:
		var tree: AABB = TreeGen.generate(CONIFER, seed_value, FlatMesh.Detail.GAMEPLAY).aabb()
		assert_almost_eq(tree.position.y, -TreeGen.SINK, 0.001, "trunks sink below the ground")
		assert_between(tree.end.y, 7.0 * 0.95, 10.0 * 1.1, "height within the range, give or take the top tier and lean")
		assert_lt(absf(tree.get_center().x), 1.5, "centred near the axis")


func test_faces_point_outward() -> void:
	# A rock is star-shaped about its centre: every face's normal points away from it.
	var rock: FlatMesh = RockGen.generate(ROCK, 5, FlatMesh.Detail.GAMEPLAY)
	var centre: Vector3 = rock.aabb().get_center()
	var inward: int = 0
	for i: int in range(0, rock.vertices.size(), 3):
		var middle: Vector3 = (rock.vertices[i] + rock.vertices[i + 1] + rock.vertices[i + 2]) / 3.0
		if rock.normals[i].dot(middle - centre) < 0.0:
			inward += 1
	assert_eq(inward, 0)


func test_golden_meshes() -> void:
	assert_eq(Golden.sha256_hex(TreeGen.generate(CONIFER, 20261211, FlatMesh.Detail.GAMEPLAY).to_bytes()), GOLDEN_CONIFER)
	assert_eq(Golden.sha256_hex(TreeGen.generate(BROADLEAF, 20261211, FlatMesh.Detail.GAMEPLAY).to_bytes()), GOLDEN_BROADLEAF)
	assert_eq(Golden.sha256_hex(RockGen.generate(ROCK, 20261211, FlatMesh.Detail.GAMEPLAY).to_bytes()), GOLDEN_ROCK)


func test_plants_stand_on_the_origin_within_their_height() -> void:
	for seed_value: int in 10:
		var grass: FlatMesh = PlantGen.grass(GRASS, seed_value, FlatMesh.Detail.GAMEPLAY)
		var box: AABB = grass.aabb()
		assert_almost_eq(box.position.y, -PlantGen.SINK, 0.001, "blades sink below the ground")
		assert_lte(box.end.y, 0.85 + 0.001, "no blade above the tallest height")
		assert_lt(maxf(absf(box.position.x), absf(box.end.x)), 0.85, "a clump, not a field")
		var flower: AABB = PlantGen.flower(FLOWER, seed_value, FlatMesh.Detail.GAMEPLAY).aabb()
		assert_almost_eq(flower.position.y, -PlantGen.SINK, 0.001)
		assert_between(flower.end.y, 0.3 * 0.75, 0.5 + 0.15, "the head about its stem's height")


func test_grass_has_three_triangles_a_blade() -> void:
	assert_eq(PlantGen.grass(GRASS, 3, FlatMesh.Detail.GAMEPLAY).triangle_count(), 8 * 3)
	assert_eq(PlantGen.grass(GRASS, 3, FlatMesh.Detail.INSPECTION).triangle_count(), 16 * 3)
	assert_gt(PlantGen.flower(FLOWER, 3, FlatMesh.Detail.INSPECTION).triangle_count(), PlantGen.flower(FLOWER, 3, FlatMesh.Detail.GAMEPLAY).triangle_count())


func test_reeds_stand_tall_and_cattails_carry_heads() -> void:
	for seed_value: int in 6:
		var box: AABB = PlantGen.reed(REED, seed_value, FlatMesh.Detail.GAMEPLAY).aabb()
		assert_almost_eq(box.position.y, -PlantGen.SINK, 0.001, "stems sink below the ground")
		assert_between(box.end.y, 0.95 * 0.85, 1.4 + 0.05, "about their height")
	var plain: Dictionary = REED.duplicate()
	plain.erase("head")
	assert_gt(PlantGen.reed(REED, 3, FlatMesh.Detail.GAMEPLAY).triangle_count(), PlantGen.reed(plain, 3, FlatMesh.Detail.GAMEPLAY).triangle_count(), "heads add triangles")
	assert_gt(PlantGen.reed(REED, 3, FlatMesh.Detail.INSPECTION).triangle_count(), PlantGen.reed(REED, 3, FlatMesh.Detail.GAMEPLAY).triangle_count())


func test_plant_normals_lean_up() -> void:
	for mesh: FlatMesh in [PlantGen.grass(GRASS, 4, FlatMesh.Detail.GAMEPLAY), PlantGen.flower(FLOWER, 4, FlatMesh.Detail.GAMEPLAY), PlantGen.reed(REED, 4, FlatMesh.Detail.GAMEPLAY)]:
		for normal: Vector3 in mesh.normals:
			assert_gt(normal.y, 0.4, "lit like the ground they stand on")


func test_golden_plants() -> void:
	assert_eq(Golden.sha256_hex(PlantGen.grass(GRASS, 20261211, FlatMesh.Detail.GAMEPLAY).to_bytes()), GOLDEN_GRASS)
	assert_eq(Golden.sha256_hex(PlantGen.flower(FLOWER, 20261211, FlatMesh.Detail.GAMEPLAY).to_bytes()), GOLDEN_FLOWER)
	assert_eq(Golden.sha256_hex(PlantGen.reed(REED, 20261211, FlatMesh.Detail.GAMEPLAY).to_bytes()), GOLDEN_REED)
