class_name PlantGen
extends RefCounted
## Low-poly ground plants (E8): pure generators, `(params, seed, detail) -> FlatMesh`,
## like TreeGen. Small and cheap, for scattering by the thousand over walkable tiles
## (ChunkDressing); the plants material sways them and bends them away from players.
##
## - grass: a clump of tapered blades leaning out from the centre. Params: "height"
##   (Vector2 range, metres), "color" (linear), optional "tip" (the blades' tip colour),
##   "blades" (how many, at gameplay detail) and "width" (a blade's width at its base).
##   Few wide blades make a leafy weed.
## - flower: one to three stems, each with a few leaves and a five-petal head. Params:
##   "height", "stem" and "color" (the petals), optional "center".
## - reed: a tuft of tall, nearly upright stems with a few arching strap leaves, for
##   shores. Params: "height", "color", optional "tip", "stems" (how many, at gameplay
##   detail), "width" (a stem's width) and "head" (a cattail's seed-head colour: some
##   stems carry one).
##
## Plants stand on y = 0, their bases sunk a little so slopes never show their foot.
## Normals lean toward straight up, so thin blades light like the ground they grow
## from instead of flickering as they face the sun or away.

const SINK: float = 0.05
## How far normals lean toward straight up (1 is all the way).
const UPRIGHT: float = 0.75
const DEFAULT_BLADES: int = 7
const DEFAULT_WIDTH: float = 0.035
const DEFAULT_STEMS: int = 7
const DEFAULT_REED_WIDTH: float = 0.022


static func grass(params: Dictionary, seed_value: int, detail: FlatMesh.Detail) -> FlatMesh:
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(seed_value, "gen.grass"))
	var height_range: Vector2 = params.get("height", Vector2(0.4, 0.7))
	var color: Color = params.get("color", Color(0.1, 0.25, 0.06))
	var tip: Color = params.get("tip", color.lightened(0.25))
	var width: float = params.get("width", DEFAULT_WIDTH)
	var blades: int = params.get("blades", DEFAULT_BLADES)
	if detail == FlatMesh.Detail.INSPECTION:
		blades *= 2
	var out: FlatMesh = FlatMesh.new()
	var spread: float = height_range.y * 0.25
	for i: int in blades:
		var angle: float = TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / blades
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var base: Vector3 = outward * spread * sqrt(rng.randf()) - Vector3(0.0, SINK, 0.0)
		var height: float = rng.randf_range(height_range.x, height_range.y)
		var lean: float = rng.randf_range(0.15, 0.55)
		var blade_width: float = width * rng.randf_range(0.8, 1.2)
		var shade: float = rng.randf_range(0.85, 1.1)
		_blade(out, base, outward, height + SINK, lean, blade_width, color * shade, tip * shade, rng)
	_stand_up(out)
	return out


static func flower(params: Dictionary, seed_value: int, detail: FlatMesh.Detail) -> FlatMesh:
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(seed_value, "gen.flower"))
	var height_range: Vector2 = params.get("height", Vector2(0.25, 0.4))
	var stem: Color = params.get("stem", Color(0.1, 0.22, 0.06))
	var petals: Color = params.get("color", Color(0.9, 0.9, 0.85))
	var center: Color = params.get("center", petals.darkened(0.35))
	var rim: int = 5 if detail == FlatMesh.Detail.GAMEPLAY else 8
	var out: FlatMesh = FlatMesh.new()
	var stems: int = rng.randi_range(1, 3)
	for s: int in stems:
		var angle: float = rng.randf() * TAU
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var base: Vector3 = outward * (0.0 if s == 0 else rng.randf_range(0.04, 0.1)) - Vector3(0.0, SINK, 0.0)
		var height: float = rng.randf_range(height_range.x, height_range.y) * (1.0 if s == 0 else rng.randf_range(0.75, 0.95))
		var top: Vector3 = base + Vector3(0.0, height + SINK, 0.0) + outward * height * rng.randf_range(0.05, 0.2)
		var side: Vector3 = outward.cross(Vector3.UP).normalized() * 0.008
		out.tri(base - side, base + side, top, stem, outward)
		out.tri(base - side, top, base + side, stem * 0.8, -outward)
		for leaf: int in 2:
			var leaf_angle: float = angle + PI * leaf + rng.randf_range(-0.6, 0.6)
			var leaf_out: Vector3 = Vector3(cos(leaf_angle), 0.0, sin(leaf_angle))
			_blade(out, base, leaf_out, height * rng.randf_range(0.3, 0.45), 0.7, 0.03, stem * 0.85, stem * 1.1, rng)
		# The head faces up and a little outward, a disc of petals round a centre.
		var radius: float = height_range.y * rng.randf_range(0.17, 0.22)
		var face: Vector3 = (Vector3.UP + outward * 0.35).normalized()
		var u: Vector3 = face.cross(Vector3.FORWARD if absf(face.z) < 0.9 else Vector3.RIGHT).normalized()
		var v: Vector3 = face.cross(u)
		var phase: float = rng.randf() * TAU
		var middle: Vector3 = top + face * 0.01
		for k: int in rim:
			var a0: float = phase + TAU * (k - 0.35) / rim
			var a1: float = phase + TAU * (k + 0.35) / rim
			var a_tip: float = phase + TAU * k / rim
			var left: Vector3 = top + (u * cos(a0) + v * sin(a0)) * radius * 0.45
			var right: Vector3 = top + (u * cos(a1) + v * sin(a1)) * radius * 0.45
			var tip: Vector3 = top + (u * cos(a_tip) + v * sin(a_tip)) * radius - face * radius * 0.15
			out.tri(left, tip, right, petals * rng.randf_range(0.9, 1.08), face)
			out.tri(middle, left, right, center, face)
	_stand_up(out)
	return out


static func reed(params: Dictionary, seed_value: int, detail: FlatMesh.Detail) -> FlatMesh:
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(seed_value, "gen.reed"))
	var height_range: Vector2 = params.get("height", Vector2(0.8, 1.2))
	var color: Color = params.get("color", Color(0.08, 0.16, 0.04))
	var tip: Color = params.get("tip", color.lightened(0.2))
	var width: float = params.get("width", DEFAULT_REED_WIDTH)
	var stems: int = params.get("stems", DEFAULT_STEMS)
	var has_head: bool = params.has("head")
	var head: Color = params.get("head", color)
	var sides: int = 4 if detail == FlatMesh.Detail.GAMEPLAY else 6
	if detail == FlatMesh.Detail.INSPECTION:
		stems *= 2
	var out: FlatMesh = FlatMesh.new()
	var spread: float = height_range.y * 0.12
	for i: int in stems:
		var angle: float = TAU * (float(i) + rng.randf_range(-0.35, 0.35)) / stems
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var base: Vector3 = outward * spread * sqrt(rng.randf()) - Vector3(0.0, SINK, 0.0)
		var height: float = rng.randf_range(height_range.x, height_range.y)
		var shade: float = rng.randf_range(0.85, 1.1)
		if i % 3 == 2:
			# A strap leaf, shorter and arching out.
			_blade(out, base, outward, height * rng.randf_range(0.55, 0.8) + SINK, rng.randf_range(0.35, 0.6), width * 2.2, color * shade * 0.9, tip * shade, rng)
			continue
		var lean: float = rng.randf_range(0.02, 0.14)
		_blade(out, base, outward, height + SINK, lean, width, color * shade, tip * shade, rng)
		if has_head and i % 3 == 0:
			# A cattail: a short, thick spike most of the way up the stem.
			var top: Vector3 = base + Vector3(0.0, (height + SINK) * (1.0 - lean * 0.45), 0.0) + outward * (height + SINK) * lean * 0.8
			var from: Vector3 = base.lerp(top, rng.randf_range(0.68, 0.74))
			var to: Vector3 = base.lerp(top, rng.randf_range(0.84, 0.88))
			_spike(out, from, to, width * 1.4, sides, head * rng.randf_range(0.9, 1.1))
	_stand_up(out)
	return out


## A closed-sided prism from `from` to `to`, `radius` thick, with `sides` faces.
static func _spike(out: FlatMesh, from: Vector3, to: Vector3, radius: float, sides: int, color: Color) -> void:
	var axis: Vector3 = (to - from).normalized()
	var u: Vector3 = axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.FORWARD).normalized()
	var v: Vector3 = axis.cross(u)
	for k: int in sides:
		var a0: float = TAU * k / sides
		var a1: float = TAU * (k + 1) / sides
		var side0: Vector3 = (u * cos(a0) + v * sin(a0)) * radius
		var side1: Vector3 = (u * cos(a1) + v * sin(a1)) * radius
		var facing: Vector3 = (side0 + side1).normalized()
		out.tri(from + side0, to + side0, to + side1, color, facing)
		out.tri(from + side0, to + side1, from + side1, color * 0.92, facing)
	# Rounded off at the top.
	var cap: Vector3 = to + axis * radius * 1.5
	for k: int in sides:
		var a0: float = TAU * k / sides
		var a1: float = TAU * (k + 1) / sides
		out.tri(to + (u * cos(a0) + v * sin(a0)) * radius, cap, to + (u * cos(a1) + v * sin(a1)) * radius, color * 1.05, axis)


## A blade from `base`, `length` long, leaning `lean` (0 upright, 1 flat) toward
## `outward` and curving more near its tip: three triangles, tapering to a point.
static func _blade(out: FlatMesh, base: Vector3, outward: Vector3, length: float, lean: float, width: float, color: Color, tip_color: Color, rng: RandomNumberGenerator) -> void:
	var side: Vector3 = outward.cross(Vector3.UP).normalized() * width * 0.5
	var twist: Vector3 = outward * width * rng.randf_range(-0.3, 0.3)
	var mid: Vector3 = base + Vector3(0.0, length * 0.55 * (1.0 - lean * 0.3), 0.0) + outward * length * lean * 0.25
	var tip: Vector3 = base + Vector3(0.0, length * (1.0 - lean * 0.45), 0.0) + outward * length * lean * 0.8
	var facing: Vector3 = (outward + Vector3.UP * 0.5).normalized()
	out.tri(base - side, base + side, mid + side * 0.7 + twist, color * 0.75, facing)
	out.tri(base - side, mid + side * 0.7 + twist, mid - side * 0.7 + twist, color * 0.85, facing)
	out.tri(mid - side * 0.7 + twist, mid + side * 0.7 + twist, tip, color.lerp(tip_color, 0.7), facing)


## Leans every normal toward straight up.
static func _stand_up(out: FlatMesh) -> void:
	for i: int in out.normals.size():
		out.normals[i] = out.normals[i].lerp(Vector3.UP, UPRIGHT).normalized()
