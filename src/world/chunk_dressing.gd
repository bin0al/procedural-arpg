class_name ChunkDressing
extends RefCounted
## Where one chunk's features stand (E8, Q27), and how far each of its pixels is from
## walkable floor. Pure data from (map, kit, region seed, chunk), golden-tested;
## RegionView realizes it.
##
## A tile whose kit entry fills (a dense forest) gets trees on a jittered grid, aligned
## to the world so chunks meet seamlessly, but only within TREE_BAND metres of walkable
## floor. Farther in, a low canopy roof (RegionView) stands for the forest's dark
## understory, and canopy trees on a sparser grid (CANOPY_SPREAD) rise through it, so
## the far forest reads as treetops at about a third of the trees a full fill would
## take. Its `edge` features (boulders) scatter within EDGE_BAND of the floor.
##
## A walkable tile's `scatter` features (grass, flowers, pebbles) stand at random points
## of its pixels, on the floor's surface, at the kit's density. Each pixel draws from its
## own seed (Seeds.mix), so changing one pixel never moves the plants on another.
##
## A low tile's `shore` features (reeds) grow in a band along its waterline (ShoreField),
## from SHORE_WATER metres out in the water to SHORE_LAND up the bank, in clumps: a
## seeded noise CLUMP_SIZE across, cut so `cover` of the shore has clumps, sets where
## they grow, and a finer one varies how thick each clump is. Candidates sit on a
## jittered grid of SHORE_GRID per pixel side, each kept by its density, drawn per pixel
## like scatter.

## Fill features stand between NEAREST and TREE_BAND metres from walkable floor.
const NEAREST: float = 0.8
const TREE_BAND: float = 9.0
const EDGE_BAND: float = 2.5
## Canopy trees stand beyond TREE_BAND on a grid CANOPY_SPREAD times the fill spacing,
## scaled up by CANOPY_SCALE so their crowns close over the roof.
const CANOPY_SPREAD: float = 1.6
const CANOPY_SCALE: Vector2 = Vector2(1.1, 1.4)
## The canopy roof covers fill pixels from ROOF_GAP metres in, and the forest floor is
## drawn up to FLOOR_BAND metres in.
const ROOF_GAP: float = 5.0
const FLOOR_BAND: float = 6.0
## The shore band, in metres of ShoreField's g either side of the waterline.
const SHORE_WATER: float = 0.6
const SHORE_LAND: float = 0.15
## Shore candidates per pixel side.
const SHORE_GRID: int = 4
## Chamfer distance units per pixel step (4 per diagonal step), about 3 per metre.
const UNIT: int = 3
const FAR: int = 1 << 20
## Distances are exact enough within this many pixels around the chunk.
const BORDER: int = 11


class Placement:
	var feature: String = ""
	var variant: int = 0
	## On the floor, in world metres.
	var position: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var scale: float = 1.0
	## Multiplies the feature's colours.
	var shade: float = 1.0
	## A canopy tree, standing beyond TREE_BAND.
	var canopy: bool = false
	## Scattered over walkable floor, or along a shore: small, casting no shadow.
	var scatter: bool = false
	## For shore features, the land pixel whose palette they draw in (they may stand in
	## the water); (-1, -1) for the pixel they stand on.
	var palette_pixel: Vector2i = Vector2i(-1, -1)


## The chunk's first pixel and its size in pixels.
var origin: Vector2i = Vector2i.ZERO
var size: Vector2i = Vector2i.ZERO
## Per chunk pixel (row-major), the chamfer distance to the nearest walkable pixel in
## UNITs, FAR if none lies within BORDER pixels of the chunk.
var distance: PackedInt32Array = PackedInt32Array()
var placements: Array[Placement] = []


static func build(map: RegionMap, kit: FeatureKit, region_seed: int, chunk: Vector2i) -> ChunkDressing:
	var out: ChunkDressing = ChunkDressing.new()
	out.origin = chunk * RegionMap.CHUNK
	out.size = Vector2i(mini(map.size.x, out.origin.x + RegionMap.CHUNK), mini(map.size.y, out.origin.y + RegionMap.CHUNK)) - out.origin
	var dresses: Array[FeatureKit.TileDress] = dresses_by_code(map, kit)
	# Distances over the chunk and a border, in a local window.
	var ox: int = out.origin.x - BORDER
	var oy: int = out.origin.y - BORDER
	var w: int = out.size.x + 2 * BORDER
	var h: int = out.size.y + 2 * BORDER
	var field: PackedInt32Array = PackedInt32Array()
	field.resize(w * h)
	field.fill(FAR)
	var any: bool = false
	for j: int in h:
		var y: int = oy + j
		if y < 0 or y >= map.size.y:
			continue
		for i: int in w:
			var x: int = ox + i
			if x >= 0 and x < map.size.x and map.walkable_codes[map.codes[y * map.size.x + x]] == 1:
				field[j * w + i] = 0
				any = true
	if any:
		_chamfer(field, w, h)
	out.distance.resize(out.size.x * out.size.y)
	for j: int in out.size.y:
		for i: int in out.size.x:
			out.distance[j * out.size.x + i] = field[(j + BORDER) * w + i + BORDER]
	if not any:
		return out
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive(Seeds.derive_named(region_seed, "world.dressing"), chunk.y * 65536 + chunk.x))
	out._place_fill(map, kit, dresses, field, ox, oy, w, rng)
	out._place_edge(map, kit, dresses, rng)
	# Its own stream, so canopy trees never shift the fill or edge features.
	var canopy_rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive(Seeds.derive_named(region_seed, "world.canopy"), chunk.y * 65536 + chunk.x))
	out._place_fill(map, kit, dresses, field, ox, oy, w, canopy_rng, true)
	out._place_scatter(map, kit, dresses, Seeds.derive_named(region_seed, "world.scatter"))
	out._place_shore(map, kit, dresses, region_seed)
	return out


## Index by map tile code; null where a tile has no dressing.
static func dresses_by_code(map: RegionMap, kit: FeatureKit) -> Array[FeatureKit.TileDress]:
	var out: Array[FeatureKit.TileDress] = [null]
	for id: String in map.tile_ids:
		out.append(kit.tiles.get(id) if kit != null else null)
	return out


## Metres from chunk pixel (i, j) to the nearest walkable floor (INF if far).
func metres(i: int, j: int) -> float:
	var d: int = distance[j * size.x + i]
	return INF if d >= FAR else float(d) / UNIT


## Hash input for golden tests.
func to_bytes() -> PackedByteArray:
	var out: PackedByteArray = distance.to_byte_array()
	for p: Placement in placements:
		out.append_array(("%s/%d%s%s" % [p.feature, p.variant, "c" if p.canopy else "", "s" if p.scatter else ""]).to_utf8_buffer())
		out.append_array(PackedInt32Array([roundi(p.position.x * 1024.0), roundi(p.position.y * 1024.0), roundi(p.position.z * 1024.0), roundi(p.yaw * 1024.0), roundi(p.scale * 1024.0), roundi(p.shade * 1024.0)]).to_byte_array())
	return out


## Two-pass 3-4 chamfer distance transform, in place.
static func _chamfer(field: PackedInt32Array, w: int, h: int) -> void:
	for j: int in h:
		for i: int in w:
			var p: int = j * w + i
			var d: int = field[p]
			if d == 0:
				continue
			if i > 0:
				d = mini(d, field[p - 1] + 3)
			if j > 0:
				d = mini(d, field[p - w] + 3)
				if i > 0:
					d = mini(d, field[p - w - 1] + 4)
				if i < w - 1:
					d = mini(d, field[p - w + 1] + 4)
			field[p] = d
	for j: int in range(h - 1, -1, -1):
		for i: int in range(w - 1, -1, -1):
			var p: int = j * w + i
			var d: int = field[p]
			if d == 0:
				continue
			if i < w - 1:
				d = mini(d, field[p + 1] + 3)
			if j < h - 1:
				d = mini(d, field[p + w] + 3)
				if i < w - 1:
					d = mini(d, field[p + w + 1] + 4)
				if i > 0:
					d = mini(d, field[p + w - 1] + 4)
			field[p] = d


## Fill features on a world-aligned jittered grid, one cell per `step` metres: the
## smallest spacing of any filling tile, thinned where a tile asks for more space.
## Fill features on a world-aligned jittered grid: between NEAREST and TREE_BAND from
## the floor, or, for `canopy`, beyond TREE_BAND on a grid CANOPY_SPREAD times wider.
func _place_fill(map: RegionMap, kit: FeatureKit, dresses: Array[FeatureKit.TileDress], field: PackedInt32Array, ox: int, oy: int, w: int, rng: RandomNumberGenerator, canopy: bool = false) -> void:
	var spread: float = CANOPY_SPREAD if canopy else 1.0
	var step: float = INF
	for dress: FeatureKit.TileDress in dresses:
		if dress != null and dress.fills():
			step = minf(step, dress.spacing * spread)
	if step == INF:
		return
	var first: Vector2i = Vector2i(ceili(origin.x / step - 0.5), ceili(origin.y / step - 0.5))
	var last: Vector2i = Vector2i(ceili((origin.x + size.x) / step - 0.5), ceili((origin.y + size.y) / step - 0.5))
	for cy: int in range(first.y, last.y):
		for cx: int in range(first.x, last.x):
			# Every cell draws the same numbers, placed or not, so one cell's outcome never
			# shifts another's.
			var jitter: Vector2 = Vector2(rng.randf_range(-0.42, 0.42), rng.randf_range(-0.42, 0.42))
			var keep: float = rng.randf()
			var pick: float = rng.randf()
			var variant_roll: int = rng.randi()
			var yaw: float = rng.randf() * TAU
			var scale: float = rng.randf_range(CANOPY_SCALE.x, CANOPY_SCALE.y) if canopy else rng.randf_range(0.85, 1.15)
			var shade: float = rng.randf_range(0.85, 1.12)
			var at: Vector2 = (Vector2(cx, cy) + Vector2(0.5, 0.5) + jitter) * step
			var pixel: Vector2i = Vector2i(floori(at.x), floori(at.y))
			if not map.has_pixel(pixel):
				continue
			var dress: FeatureKit.TileDress = dresses[map.code_at(pixel)]
			if dress == null or not dress.fills():
				continue
			var local: Vector2i = pixel - Vector2i(ox, oy)
			var metres_away: float = float(field[local.y * w + local.x]) / UNIT
			if (metres_away <= TREE_BAND) if canopy else (metres_away < NEAREST or metres_away > TREE_BAND):
				continue
			if keep > (step * step) / (dress.spacing * spread * dress.spacing * spread):
				continue
			var feature: String = _weighted(dress.fill, pick)
			_add(feature, variant_roll % kit.features[feature].variants, Vector3(at.x, map.height_at(pixel) * RoomDef.HEIGHT_STEP, at.y), yaw, scale, shade)
			placements[-1].canopy = canopy


## Edge features: each fill pixel within EDGE_BAND of the floor may hold one.
func _place_edge(map: RegionMap, kit: FeatureKit, dresses: Array[FeatureKit.TileDress], rng: RandomNumberGenerator) -> void:
	for j: int in size.y:
		for i: int in size.x:
			var d: int = distance[j * size.x + i]
			if d == 0 or d > EDGE_BAND * UNIT:
				continue
			var pixel: Vector2i = origin + Vector2i(i, j)
			var dress: FeatureKit.TileDress = dresses[map.code_at(pixel)]
			if dress == null or dress.edge.is_empty():
				continue
			var names: Array[String] = dress.edge.keys()
			names.sort()
			for feature: String in names:
				if rng.randf() >= dress.edge[feature]:
					continue
				var at: Vector2 = Vector2(pixel) + Vector2(rng.randf(), rng.randf())
				var variant: int = rng.randi() % kit.features[feature].variants
				_add(feature, variant, Vector3(at.x, map.height_at(pixel) * RoomDef.HEIGHT_STEP, at.y), rng.randf() * TAU, rng.randf_range(0.7, 1.3), rng.randf_range(0.85, 1.12))


## Scatter features over walkable pixels whose tile has them: per feature, the whole
## part of its density per pixel, plus one more by chance for the fraction.
func _place_scatter(map: RegionMap, kit: FeatureKit, dresses: Array[FeatureKit.TileDress], scatter_seed: int) -> void:
	var names_by_code: Dictionary[int, Array] = {}
	for code: int in range(1, dresses.size()):
		var dress: FeatureKit.TileDress = dresses[code]
		if dress != null and not dress.scatter.is_empty() and map.walkable_codes[code] == 1:
			var names: Array[String] = dress.scatter.keys()
			names.sort()
			names_by_code[code] = names
	if names_by_code.is_empty():
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	for j: int in size.y:
		for i: int in size.x:
			var pixel: Vector2i = origin + Vector2i(i, j)
			var code: int = map.code_at(pixel)
			if not names_by_code.has(code):
				continue
			var dress: FeatureKit.TileDress = dresses[code]
			rng.seed = Seeds.mix(scatter_seed, pixel.y * 65536 + pixel.x)
			for feature: String in names_by_code[code]:
				var density: float = dress.scatter[feature]
				var count: int = floori(density) + (1 if rng.randf() < density - floorf(density) else 0)
				for k: int in count:
					var at: Vector2 = Vector2(pixel) + Vector2(rng.randf(), rng.randf())
					var variant: int = rng.randi() % kit.features[feature].variants
					_add(feature, variant, Vector3(at.x, map.ground_height(at.x, at.y), at.y), rng.randf() * TAU, rng.randf_range(0.8, 1.2), rng.randf_range(0.85, 1.12))
					placements[-1].scatter = true


func _add(feature: String, variant: int, position: Vector3, yaw: float, scale: float, shade: float) -> void:
	var p: Placement = Placement.new()
	p.feature = feature
	p.variant = variant
	p.position = position
	p.yaw = yaw
	p.scale = scale
	p.shade = shade
	placements.append(p)


## Shore features along the waterline of low tiles that have them, in clumps.
func _place_shore(map: RegionMap, kit: FeatureKit, dresses: Array[FeatureKit.TileDress], region_seed: int) -> void:
	var any: bool = false
	for dress: FeatureKit.TileDress in dresses:
		any = any or (dress != null and dress.shore != null)
	if not any:
		return
	var shore_seed: int = Seeds.derive_named(region_seed, "world.shore_dressing")
	var clump_seed: int = Seeds.derive_named(region_seed, "world.shore_clumps")
	var thick_seed: int = Seeds.derive_named(region_seed, "world.shore_thickness")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var step: float = 1.0 / SHORE_GRID
	for j: int in size.y:
		for i: int in size.x:
			var pixel: Vector2i = origin + Vector2i(i, j)
			var cell: ShoreField.Cell = map.shore_cell(pixel)
			if cell == null:
				continue
			var dress: FeatureKit.TileDress = dresses[cell.code]
			if dress == null or dress.shore == null:
				continue
			var shore: FeatureKit.Shore = dress.shore
			var land: Vector2i = pixel if map.is_walkable(pixel) else _land_beside(map, pixel)
			rng.seed = Seeds.mix(shore_seed, pixel.y * 65536 + pixel.x)
			for b: int in SHORE_GRID:
				for a: int in SHORE_GRID:
					# Every candidate draws the same numbers, kept or not.
					var u: float = (a + rng.randf()) * step
					var v: float = (b + rng.randf()) * step
					var keep: float = rng.randf()
					var pick: float = rng.randf()
					var variant_roll: int = rng.randi()
					var yaw: float = rng.randf() * TAU
					var scale: float = rng.randf_range(0.75, 1.2)
					var shade: float = rng.randf_range(0.85, 1.12)
					var at: Vector2 = Vector2(pixel) + Vector2(u, v)
					var density: float = shore.density * shore_band(cell.g_at(u, v)) * clumps(shore, clump_seed, thick_seed, at)
					if keep >= density * step * step:
						continue
					var feature: String = _weighted(shore.features, pick)
					_add(feature, variant_roll % kit.features[feature].variants, Vector3(at.x, map.ground_height(at.x, at.y), at.y), yaw, scale, shade)
					placements[-1].scatter = true
					placements[-1].palette_pixel = land


## How much of the shore density grows at g: all of it near the line, none beyond
## SHORE_WATER out or SHORE_LAND up.
static func shore_band(g: float) -> float:
	return smoothstep(-SHORE_WATER, -SHORE_WATER + 0.25, g) * (1.0 - smoothstep(SHORE_LAND - 0.1, SHORE_LAND, g))


## The share of a shore's density at `at`: 0 between clumps, up to about 1.4 in the
## thickest. Clumps cover about `cover` of the shore.
static func clumps(shore: FeatureKit.Shore, clump_seed: int, thick_seed: int, at: Vector2) -> float:
	var cut: float = 1.0 - shore.cover
	var clump: float = smoothstep(cut - 0.08, cut + 0.08, ShoreField.noise(clump_seed, at, shore.clump_size))
	return clump * (0.55 + 0.85 * ShoreField.noise(thick_seed, at, shore.clump_size * 0.35))


## A walkable pixel among `at`'s neighbours (edges first), or `at` itself if none.
static func _land_beside(map: RegionMap, at: Vector2i) -> Vector2i:
	for d: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
		if map.is_walkable(at + d):
			return at + d
	return at


## The feature a roll in [0, 1) picks from name -> weight (names in sorted order).
static func _weighted(weights: Dictionary[String, int], roll: float) -> String:
	var names: Array[String] = weights.keys()
	names.sort()
	var total: int = 0
	for feature: String in names:
		total += weights[feature]
	var target: float = roll * total
	for feature: String in names:
		target -= weights[feature]
		if target < 0.0:
			return feature
	return names[-1]
