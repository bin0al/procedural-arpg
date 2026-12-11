class_name TreeGen
extends RefCounted
## Low-poly trees (E8): a pure generator, `(params, seed, detail) -> FlatMesh`. A biome's
## feature kit (FeatureKit) supplies the params; realization makes a few variants per
## region and places them as MultiMesh instances.
##
## Params (FeatureKit validates them): "form" ("conifer" or "broadleaf"), "height"
## (Vector2 range, metres), "trunk" and "foliage" (linear colours). The tree stands on
## y = 0 with its trunk sunk a little below, centred on the y axis.

const FORMS: Array[String] = ["conifer", "broadleaf"]
## How far trunks reach below the ground, so slopes never show their foot.
const SINK: float = 0.4


static func generate(params: Dictionary, seed_value: int, detail: FlatMesh.Detail) -> FlatMesh:
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(seed_value, "gen.tree"))
	var height_range: Vector2 = params.get("height", Vector2(6.0, 9.0))
	var height: float = rng.randf_range(height_range.x, height_range.y)
	var out: FlatMesh = FlatMesh.new()
	if params.get("form", "conifer") == "broadleaf":
		_broadleaf(out, params, height, rng, detail)
	else:
		_conifer(out, params, height, rng, detail)
	return out


static func _conifer(out: FlatMesh, params: Dictionary, height: float, rng: RandomNumberGenerator, detail: FlatMesh.Detail) -> void:
	var lean: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * height * 0.03
	var trunk_radius: float = height * 0.035
	_trunk(out, params.get("trunk", Color(0.2, 0.15, 0.1)), trunk_radius, trunk_radius * 0.4, height * 0.85, lean, rng, detail)
	var foliage: Color = params.get("foliage", Color(0.1, 0.25, 0.1))
	var tiers: int = rng.randi_range(4, 6)
	var rim: int = 7 if detail == FlatMesh.Detail.GAMEPLAY else 12
	for tier: int in tiers:
		var f: float = float(tier) / tiers
		var base: float = height * (0.2 + 0.62 * f)
		var apex: Vector3 = Vector3(0.0, base + height * 0.3, 0.0) + lean * (base / height + 0.2)
		var radius: float = height * 0.3 * (1.0 - 0.72 * f) * rng.randf_range(0.9, 1.1)
		var centre: Vector3 = Vector3(0.0, base, 0.0) + lean * (base / height)
		var phase: float = rng.randf() * TAU
		var ring: PackedVector3Array = PackedVector3Array()
		for k: int in rim:
			var angle: float = phase + TAU * k / rim
			var r: float = radius * rng.randf_range(0.8, 1.1)
			var droop: float = height * rng.randf_range(0.0, 0.035)
			ring.append(centre + Vector3(cos(angle) * r, -droop, sin(angle) * r))
		var shade: float = 0.72 + 0.35 * (base / height)
		var under: Vector3 = centre + Vector3(0.0, radius * 0.18, 0.0)
		for k: int in rim:
			var a: Vector3 = ring[k]
			var b: Vector3 = ring[(k + 1) % rim]
			var outward: Vector3 = ((a + b) * 0.5 - centre) + Vector3(0.0, radius * 0.6, 0.0)
			out.tri(apex, a, b, _jitter(foliage, shade, rng), outward)
			out.tri(under, a, b, _jitter(foliage, shade * 0.55, rng), Vector3.DOWN)


static func _broadleaf(out: FlatMesh, params: Dictionary, height: float, rng: RandomNumberGenerator, detail: FlatMesh.Detail) -> void:
	var lean: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * height * 0.04
	var trunk_radius: float = height * 0.05
	_trunk(out, params.get("trunk", Color(0.2, 0.15, 0.1)), trunk_radius, trunk_radius * 0.5, height * 0.62, lean, rng, detail)
	var foliage: Color = params.get("foliage", Color(0.12, 0.25, 0.1))
	var crown: Vector3 = Vector3(0.0, height * 0.68, 0.0) + lean * 0.68
	var sphere: Array = FlatMesh.icosphere(0 if detail == FlatMesh.Detail.GAMEPLAY else 1)
	var points: PackedVector3Array = sphere[0]
	var faces: PackedInt32Array = sphere[1]
	var clumps: int = rng.randi_range(4, 6) + (0 if detail == FlatMesh.Detail.GAMEPLAY else 2)
	for clump: int in clumps:
		var centre: Vector3 = crown + Vector3(rng.randf_range(-1.0, 1.0) * height * 0.2, rng.randf_range(-1.0, 1.0) * height * 0.1, rng.randf_range(-1.0, 1.0) * height * 0.2)
		var radius: float = height * rng.randf_range(0.17, 0.26)
		var placed: PackedVector3Array = PackedVector3Array()
		for p: Vector3 in points:
			var scaled: Vector3 = p * radius * rng.randf_range(0.85, 1.12)
			placed.append(centre + Vector3(scaled.x, scaled.y * 0.8, scaled.z))
		for f: int in range(0, faces.size(), 3):
			var a: Vector3 = placed[faces[f]]
			var b: Vector3 = placed[faces[f + 1]]
			var c: Vector3 = placed[faces[f + 2]]
			var middle: Vector3 = (a + b + c) / 3.0
			var shade: float = 0.65 + 0.45 * clampf((middle.y - (crown.y - height * 0.3)) / (height * 0.6), 0.0, 1.0)
			out.tri(a, b, c, _jitter(foliage, shade, rng), middle - centre)


## A tapered prism from below the ground to `top`, its top shifted by `lean`.
static func _trunk(out: FlatMesh, bark: Color, bottom_radius: float, top_radius: float, top: float, lean: Vector3, rng: RandomNumberGenerator, detail: FlatMesh.Detail) -> void:
	var sides: int = 5 if detail == FlatMesh.Detail.GAMEPLAY else 8
	var phase: float = rng.randf() * TAU
	for k: int in sides:
		var a0: float = phase + TAU * k / sides
		var a1: float = phase + TAU * (k + 1) / sides
		var d0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var d1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		var b0: Vector3 = d0 * bottom_radius + Vector3(0.0, -SINK, 0.0)
		var b1: Vector3 = d1 * bottom_radius + Vector3(0.0, -SINK, 0.0)
		var t0: Vector3 = d0 * top_radius + Vector3(0.0, top, 0.0) + lean
		var t1: Vector3 = d1 * top_radius + Vector3(0.0, top, 0.0) + lean
		var outward: Vector3 = d0 + d1
		var color: Color = _jitter(bark, 1.0, rng)
		out.tri(b0, b1, t1, color, outward)
		out.tri(b0, t1, t0, color, outward)


## `base` darkened or lightened by `shade`, give or take a few percent.
static func _jitter(base: Color, shade: float, rng: RandomNumberGenerator) -> Color:
	var value: float = shade * rng.randf_range(0.93, 1.07)
	return Color(base.r * value, base.g * value, base.b * value)
