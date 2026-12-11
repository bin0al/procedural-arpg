class_name RockGen
extends RefCounted
## Low-poly rocks (E8): a pure generator, `(params, seed, detail) -> FlatMesh`, like
## TreeGen. A jittered icosphere pushed out in a few random lobes, squashed and sunk
## into the ground so it sits on any slope.
##
## Params (FeatureKit validates them): "size" (Vector2 range: the radius in metres),
## "color" and optional "moss" (linear colours; moss tints faces that look up).


static func generate(params: Dictionary, seed_value: int, detail: FlatMesh.Detail) -> FlatMesh:
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(seed_value, "gen.rock"))
	var size_range: Vector2 = params.get("size", Vector2(0.5, 1.5))
	var radius: float = rng.randf_range(size_range.x, size_range.y)
	var squash: float = rng.randf_range(0.45, 0.75)
	var color: Color = params.get("color", Color(0.3, 0.3, 0.28))
	var moss: Variant = params.get("moss")
	var lobes: Array[Vector4] = []
	for i: int in 4:
		var direction: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.3, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		lobes.append(Vector4(direction.x, direction.y, direction.z, rng.randf_range(-0.25, 0.4)))
	var sphere: Array = FlatMesh.icosphere(1 if detail == FlatMesh.Detail.GAMEPLAY else 2)
	var points: PackedVector3Array = sphere[0]
	var faces: PackedInt32Array = sphere[1]
	var placed: PackedVector3Array = PackedVector3Array()
	for p: Vector3 in points:
		var scale: float = 1.0 + rng.randf_range(-0.06, 0.06)
		for lobe: Vector4 in lobes:
			var along: float = maxf(0.0, p.dot(Vector3(lobe.x, lobe.y, lobe.z)))
			scale += lobe.w * along * along
		var q: Vector3 = p * radius * scale
		placed.append(Vector3(q.x, q.y * squash - radius * squash * 0.3, q.z))
	var out: FlatMesh = FlatMesh.new()
	for f: int in range(0, faces.size(), 3):
		var a: Vector3 = placed[faces[f]]
		var b: Vector3 = placed[faces[f + 1]]
		var c: Vector3 = placed[faces[f + 2]]
		var normal: Vector3 = (points[faces[f]] + points[faces[f + 1]] + points[faces[f + 2]]).normalized()
		var face: Color = color * rng.randf_range(0.88, 1.1)
		if moss is Color and normal.y > 0.55:
			face = face.lerp(moss, clampf((normal.y - 0.55) * 2.5, 0.0, 1.0) * 0.8)
		out.tri(a, b, c, Color(face.r, face.g, face.b), normal)
	return out
