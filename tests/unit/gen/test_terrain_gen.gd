extends GutTest
## The parametric terrain generators (E8, Q27): TreeGen and RockGen are pure and
## deterministic, their detail levels differ, and golden hashes pin their output.

const CONIFER: Dictionary = {"form": "conifer", "height": Vector2(7.0, 10.0), "trunk": Color(0.07, 0.04, 0.03), "foliage": Color(0.03, 0.09, 0.04)}
const BROADLEAF: Dictionary = {"form": "broadleaf", "height": Vector2(5.5, 7.5), "trunk": Color(0.08, 0.05, 0.03), "foliage": Color(0.06, 0.13, 0.03)}
const ROCK: Dictionary = {"size": Vector2(0.4, 1.3), "color": Color(0.15, 0.14, 0.11), "moss": Color(0.05, 0.08, 0.03)}
const GOLDEN_CONIFER: String = "afff8f342414ed76ae9a461697d144b73f0e6a5b8283cc9a4f1ddea34e35949b"
const GOLDEN_BROADLEAF: String = "5e46539b619f424ce3a22a25ecc2e83f190361a0154d53d16e53f15056d9ff91"
const GOLDEN_ROCK: String = "139804ebbe09225b9a662589d754ff3e83ccaaeb84109bdad09d52dd303d09b2"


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
