class_name ShoreField
extends RefCounted
## Where the waterline runs between low tiles (water) and the walkable floor around them,
## so ponds have smooth, natural edges instead of their pixel outline. Pure functions of
## the map and its seed.
##
## A signed field `g` (about metres, positive on land) has its zero on the waterline. It
## comes from the water mask blurred by a smooth kernel BLUR metres wide, cut at a level
## that wanders with seeded noise: blurring rounds the outline's corners both ways (land
## into a water pixel's corner, water into a notch) and runs staircases smooth, and the
## noise makes straight edges wander. The line always stays within IN metres of the pixel
## edge on the water side and FAR on the land side, so both kinds of pixel keep their
## centres (spawns stand on walkable pixel centres).
##
## Pixels next to the line (shore pixels: walkable, or low, with the other kind among
## their eight neighbours within RegionMap.STEP_LIMIT) are realized on a SUB x SUB grid
## (Cell): the floor is the dry floor, down to BANK_SLOPE * g above the water, so it
## crosses the surface exactly on the line. RegionView draws the floor, the water and its
## rim, and the barriers from that grid, and RegionMap.ground_height reads it, so mesh,
## map and collision agree.

## Sub-quads per shore pixel side.
const SUB: int = 4
## The line stays within IN metres of the pixel edge into the water, FAR into the land.
const IN: float = 0.35
const FAR: float = 0.45
## Half-width of the blur, in metres.
const BLUR: float = 1.2
## The blurred water cover the line follows, and how far the noise moves it.
const LINE_COVER: float = 0.5
const LINE_WANDER: float = 0.2
## Metres between the noise's lattice points.
const NOISE_CELL: float = 1.7
## Cover to metres: the blur's slope across a straight edge is 0.75 / BLUR per metre.
const METRES_PER_COVER: float = BLUR / 0.75
## Metres of floor height per metre of g, near the line.
const BANK_SLOPE: float = 1.2
## Width of the water's pale rim along the line, in metres of g.
const RIM: float = 0.5
## Signed distances are capped here: farther makes no difference.
const FAR_AWAY: float = 3.0


## One shore pixel's grid: (SUB + 1)^2 points, row by row from its top-left corner.
class Cell:
	## The water running through it: its tile code and surface height.
	var code: int = 0
	var level: float = 0.0
	var heights: PackedFloat32Array = PackedFloat32Array()
	var g: PackedFloat32Array = PackedFloat32Array()


	## Point (a, b) of the grid, a across and b down, in 0..SUB.
	func at(a: int, b: int) -> int:
		return b * (SUB + 1) + a


	## g at a point inside the pixel, (u, v) in [0, 1], bilinear within its sub-quad.
	func g_at(u: float, v: float) -> float:
		return _bilinear(g, u, v)


	## Floor height at a point inside the pixel, bilinear within its sub-quad.
	func height_at(u: float, v: float) -> float:
		return _bilinear(heights, u, v)


	func _bilinear(values: PackedFloat32Array, u: float, v: float) -> float:
		var fu: float = clampf(u, 0.0, 1.0) * SUB
		var fv: float = clampf(v, 0.0, 1.0) * SUB
		var a: int = mini(floori(fu), SUB - 1)
		var b: int = mini(floori(fv), SUB - 1)
		var s: float = fu - a
		var t: float = fv - b
		var top: float = lerpf(values[at(a, b)], values[at(a + 1, b)], s)
		var bottom: float = lerpf(values[at(a, b + 1)], values[at(a + 1, b + 1)], s)
		return lerpf(top, bottom, t)


## Whether pixel `at` is a shore pixel: walkable with a low neighbour, or low with a
## walkable one, within STEP_LIMIT.
static func is_shore(map: RegionMap, at: Vector2i) -> bool:
	if not map.has_pixel(at):
		return false
	var width: int = map.size.x
	var index: int = at.y * width + at.x
	var code: int = map.codes[index]
	var low: bool = map.is_low_code(code)
	if code == 0 or (not low and map.walkable_codes[code] == 0):
		return false
	var own: int = map.heights[index]
	for dy: int in range(-1, 2):
		var y: int = at.y + dy
		if y < 0 or y >= map.size.y:
			continue
		for dx: int in range(-1, 2):
			var x: int = at.x + dx
			if x < 0 or x >= width:
				continue
			var other: int = map.codes[y * width + x]
			if other == 0 or absi(map.heights[y * width + x] - own) > RegionMap.STEP_LIMIT:
				continue
			if (map.walkable_codes[other] == 1) if low else map.is_low_code(other):
				return true
	return false


## Shore pixel `at`'s grid. `plain` is its floor's corner heights without the shore.
static func build_cell(map: RegionMap, at: Vector2i, plain: PackedFloat32Array) -> Cell:
	var cell: Cell = Cell.new()
	var own: int = map.height_at(at)
	# A low pixel's own water; for land, the lowest water next to it.
	cell.level = INF
	var reach: int = 0 if map.is_low_code(map.code_at(at)) else 1
	for dy: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var p: Vector2i = at + Vector2i(dx, dy)
			var code: int = map.code_at(p)
			if map.is_low_code(code) and absi(map.height_at(p) - own) <= RegionMap.STEP_LIMIT:
				var level: float = map.height_at(p) * RoomDef.HEIGHT_STEP - RegionMap.LOW_DROP
				if level < cell.level:
					cell.level = level
					cell.code = code
	var near: Near = Near.new(map, at)
	# The blur is separable: each grid column's and row's shares, once.
	var rows: Array[PackedFloat32Array] = []
	var down: Array[PackedFloat32Array] = []
	for k: int in SUB + 1:
		rows.append(near.rows_across(Near.shares(at.x + float(k) / SUB, at.x)))
		down.append(Near.shares(at.y + float(k) / SUB, at.y))
	for b: int in SUB + 1:
		for a: int in SUB + 1:
			var u: float = float(a) / SUB
			var v: float = float(b) / SUB
			var point: Vector2 = Vector2(at) + Vector2(u, v)
			var sd: float = near.signed_distance(point)
			var g: float = near.g(point, sd, Near.cover(rows[a], down[b]))
			var dry: float = lerpf(lerpf(plain[0], plain[1], u), lerpf(plain[3], plain[2], u), v)
			# Steepens far onto the land, so the floor is dry wherever the pixel meets one
			# that isn't shore.
			var bank: float = cell.level + BANK_SLOPE * g + 10.0 * maxf(0.0, sd - 0.9)
			cell.g.append(g)
			cell.heights.append(maxf(minf(dry, bank), cell.level - RegionMap.SHORE_DIP))
	return cell


## How pale the water's rim is at g: 1 on the line, 0 from RIM out.
static func rim(g: float) -> float:
	return clampf(1.0 + g / RIM, 0.0, 1.0)


## A smooth seeded value in [0, 1) at `point`, varying over about `cell` metres.
static func noise(noise_seed: int, point: Vector2, cell: float) -> float:
	return noise_cached(noise_seed, point, cell, {})


## noise, keeping lattice values in `cache` (lattice point -> value, for one seed and
## cell size) when sampling many nearby points.
static func noise_cached(noise_seed: int, point: Vector2, cell: float, cache: Dictionary[Vector2i, float]) -> float:
	var p: Vector2 = point / cell
	var i: Vector2i = Vector2i(floori(p.x), floori(p.y))
	var f: Vector2 = p - Vector2(i)
	f = f * f * (Vector2(3.0, 3.0) - 2.0 * f)
	var top: float = lerpf(_lattice(noise_seed, i, cache), _lattice(noise_seed, i + Vector2i(1, 0), cache), f.x)
	var bottom: float = lerpf(_lattice(noise_seed, i + Vector2i(0, 1), cache), _lattice(noise_seed, i + Vector2i(1, 1), cache), f.x)
	return lerpf(top, bottom, f.y)


static func _lattice(noise_seed: int, i: Vector2i, cache: Dictionary[Vector2i, float]) -> float:
	if not cache.has(i):
		cache[i] = float(Seeds.mix(noise_seed, (i.y & 0xFFFF) * 65536 + (i.x & 0xFFFF))) / 4294967296.0
	return cache[i]


## The 1D share of pixel span [k, k + 1] in the blur around x.
static func _share(x: float, k: int) -> float:
	return smoothstep(-1.0, 1.0, (k + 1 - x) / BLUR) - smoothstep(-1.0, 1.0, (k - x) / BLUR)


## Distance from `point` to the unit square at `p`.
static func _to_square(point: Vector2, p: Vector2i) -> float:
	var dx: float = maxf(maxf(p.x - point.x, 0.0), point.x - (p.x + 1.0))
	var dy: float = maxf(maxf(p.y - point.y, 0.0), point.y - (p.y + 1.0))
	return sqrt(dx * dx + dy * dy)


## The pixels around one shore pixel whose floor is within STEP_LIMIT of its own, as a
## (2 REACH + 1)^2 window: WATER, LAND (walkable) or neither.
class Near:
	const REACH: int = 3
	const SIDE: int = 2 * REACH + 1
	const WATER: int = 1
	const LAND: int = 2

	var at: Vector2i
	var kinds: PackedByteArray = PackedByteArray()
	var noise_seed: int = 0
	var lattice: Dictionary[Vector2i, float] = {}


	func _init(map: RegionMap, pixel: Vector2i) -> void:
		at = pixel
		noise_seed = Seeds.derive_named(map.seed_value, "world.shore")
		var width: int = map.size.x
		var own: int = map.heights[at.y * width + at.x]
		kinds.resize(SIDE * SIDE)
		for dy: int in range(-REACH, REACH + 1):
			var y: int = at.y + dy
			if y < 0 or y >= map.size.y:
				continue
			for dx: int in range(-REACH, REACH + 1):
				var x: int = at.x + dx
				if x < 0 or x >= width:
					continue
				var code: int = map.codes[y * width + x]
				if code == 0 or absi(map.heights[y * width + x] - own) > RegionMap.STEP_LIMIT:
					continue
				if code < map.low_codes.size() and map.low_codes[code] == 1:
					kinds[(dy + REACH) * SIDE + dx + REACH] = WATER
				elif map.walkable_codes[code] == 1:
					kinds[(dy + REACH) * SIDE + dx + REACH] = LAND


	## Positive on land: to the nearest water; negative in water: to the nearest land.
	## Only the eight neighbours count, so it's exact below 1 metre and at least 1 beyond.
	func signed_distance(point: Vector2) -> float:
		var to_water: float = ShoreField.FAR_AWAY
		var to_land: float = ShoreField.FAR_AWAY
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var kind: int = kinds[(dy + REACH) * SIDE + dx + REACH]
				if kind == WATER:
					to_water = minf(to_water, ShoreField._to_square(point, at + Vector2i(dx, dy)))
				elif kind == LAND:
					to_land = minf(to_land, ShoreField._to_square(point, at + Vector2i(dx, dy)))
		return to_water if to_water > 0.0 else -to_land


	## Per window row, its water weighted by each column's share of the blur at one x
	## (`across`, from shares): the blur along x, done once per grid column.
	func rows_across(across: PackedFloat32Array) -> PackedFloat32Array:
		var out: PackedFloat32Array = PackedFloat32Array()
		for row: int in SIDE:
			var line: float = 0.0
			for column: int in SIDE:
				if kinds[row * SIDE + column] == WATER:
					line += across[column]
			out.append(line)
		return out


	## The blurred water cover at a point: its column's rows_across, weighted by each
	## row's share at its y (`down`).
	static func cover(rows: PackedFloat32Array, down: PackedFloat32Array) -> float:
		var total: float = 0.0
		for row: int in SIDE:
			total += rows[row] * down[row]
		return total


	## Each window column's share of the blur at x (or row's at y): `origin` is the
	## pixel's coordinate on that axis.
	static func shares(x: float, origin: int) -> PackedFloat32Array:
		var out: PackedFloat32Array = PackedFloat32Array()
		for k: int in SIDE:
			out.append(ShoreField._share(x, origin + k - REACH))
		return out


	func g(point: Vector2, sd: float, water_cover: float) -> float:
		var line: float = ShoreField.LINE_COVER + ShoreField.LINE_WANDER * (2.0 * ShoreField.noise_cached(noise_seed, point, ShoreField.NOISE_CELL, lattice) - 1.0)
		return clampf((line - water_cover) * ShoreField.METRES_PER_COVER, sd - ShoreField.FAR, sd + ShoreField.IN)
