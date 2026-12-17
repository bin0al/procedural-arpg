class_name RegionMap
extends RefCounted
## A region's layout flattened into one grid (E6): a tile and a floor height for every
## pixel near the rooms, plus the points realization and play need. Pure data, built
## headless and golden-tested; RegionView builds the 3D scene from it.
##
## - Only chunks within MARGIN metres of a room or corridor are filled ("active");
##   players never see farther than that from where they can walk.
## - Empty space takes the nearest wall tile (not walkable, blocks sight) and that
##   tile's floor height (mapgen.md), by an exact Euclidean nearest-feature transform.
##   Low tiles (not walkable, but see-through: water) never fill space.
##   Open connectors end in that wall, so they're sealed.
## - Shore pixels (ShoreField) dip into the water along a smooth, seeded waterline;
##   their corner and ground heights come from ShoreField's grid.
## - Heights are in RoomDef.HEIGHT_STEP steps. Neighbouring pixels up to STEP_LIMIT
##   apart form a slope; more is a ledge, which can be dropped off but not climbed.
##
## Region pixel (x, y) is the square from (x, z) = (x, y) to (x + 1, y + 1) in world
## metres, at y = height * HEIGHT_STEP.

const CHUNK: int = 64
const MARGIN: int = 48
## Height steps between neighbouring floor pixels beyond which there's a ledge.
const STEP_LIMIT: int = 2
## Pixels of walkable, ledge-free floor around an arrival point.
const ARRIVAL_CLEARANCE: int = 3
## A low tile's surface (water) sits this far below its floor height, in metres.
const LOW_DROP: float = 0.3
## Shore floor (ShoreField) dips at most this far below the water's surface.
const SHORE_DIP: float = 0.3


class Spawn:
	var position: Vector3 = Vector3.ZERO
	var radius: float = 0.0
	## How many enemies, or 0 for the region's group size.
	var count: int = 0
	## Every member is this enemy, or "" to roll each from the region's mob pool.
	var enemy: String = ""


class Chest:
	var position: Vector3 = Vector3.ZERO
	## "n", "e", "s" or "w".
	var facing: String = ""


var size: Vector2i = Vector2i.ZERO
## Region tiles; codes index into this, plus 1.
var tile_ids: PackedStringArray = PackedStringArray()
## Per tile code (0 is "nothing"): 1 if walkable.
var walkable_codes: PackedByteArray = PackedByteArray([0])
## Per tile code: 1 for a low tile, one that isn't walkable but doesn't block sight
## (water). Realized sunken, behind barriers that stop fighters but not sight. May be
## shorter than walkable_codes (maps built by hand): missing codes aren't low.
var low_codes: PackedByteArray = PackedByteArray([0])
## Per pixel (y * width + x): a tile code, or 0 outside the active chunks.
var codes: PackedByteArray = PackedByteArray()
## Per pixel: floor height in steps.
var heights: PackedInt32Array = PackedInt32Array()
## Per chunk (cy * chunks.x + cx): 1 if active.
var active: PackedByteArray = PackedByteArray()
var chunks: Vector2i = Vector2i.ZERO
var spawns: Array[Spawn] = []
var chests: Array[Chest] = []
## Destination -> where the party arrives, in the far end of that exit's room.
var arrivals: Dictionary[String, Vector3] = {}
## The whole region is a safe area (a town, RegionDef.safe).
var safe_everywhere: bool = false
## Checkpoint rooms' bounds (pixels): safe areas within the region (Q21).
var safe_rooms: Array[Rect2i] = []
## The layout's seed, for realization details drawn from the map (the shore's line).
var seed_value: int = 0

## Shore pixels' grids by pixel index, made on first use.
var _shore_cells: Dictionary[int, ShoreField.Cell] = {}


static func build(layout: Layout, tiles: TileRegistry) -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map._build(layout, tiles)
	return map


func is_active_chunk(chunk: Vector2i) -> bool:
	return chunk.x >= 0 and chunk.y >= 0 and chunk.x < chunks.x and chunk.y < chunks.y and active[chunk.y * chunks.x + chunk.x] == 1


func has_pixel(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y


func code_at(at: Vector2i) -> int:
	return codes[at.y * size.x + at.x] if has_pixel(at) else 0


## The tile at `at`, or "" where nothing is realized.
func tile_at(at: Vector2i) -> String:
	var code: int = code_at(at)
	return tile_ids[code - 1] if code > 0 else ""


## Whether tile `code` is low (see low_codes).
func is_low_code(code: int) -> bool:
	return code < low_codes.size() and low_codes[code] == 1


## Whether tile `code` is a wall: not walkable and not low.
func is_wall_code(code: int) -> bool:
	return code != 0 and walkable_codes[code] == 0 and not is_low_code(code)


func is_walkable(at: Vector2i) -> bool:
	return walkable_codes[code_at(at)] == 1


## Floor height in steps.
func height_at(at: Vector2i) -> int:
	return heights[at.y * size.x + at.x] if has_pixel(at) else 0


## The floor's height in metres at the corners of pixel `at`: [top-left, top-right,
## bottom-right, bottom-left]. Each corner averages the pixels around it whose floor is
## within STEP_LIMIT of this one's, so slopes are smooth and ledges stay sheer. A shore
## pixel's corners come from its ShoreField grid.
func corner_heights(at: Vector2i) -> PackedFloat32Array:
	var cell: ShoreField.Cell = shore_cell(at)
	if cell != null:
		var last: int = ShoreField.SUB
		return PackedFloat32Array([cell.heights[cell.at(0, 0)], cell.heights[cell.at(last, 0)], cell.heights[cell.at(last, last)], cell.heights[cell.at(0, last)]])
	return plain_corner_heights(at)


## corner_heights without the shore.
func plain_corner_heights(at: Vector2i) -> PackedFloat32Array:
	var own: int = height_at(at)
	var out: PackedFloat32Array = PackedFloat32Array()
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
		var total: int = 0
		var count: int = 0
		for d: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
			var p: Vector2i = at + corner + d
			if code_at(p) != 0 and absi(height_at(p) - own) <= STEP_LIMIT:
				total += height_at(p)
				count += 1
		out.append(float(total) / maxi(1, count) * RoomDef.HEIGHT_STEP)
	return out


## Shore pixel `at`'s grid (ShoreField), or null if it isn't one.
func shore_cell(at: Vector2i) -> ShoreField.Cell:
	if not has_pixel(at):
		return null
	var index: int = at.y * size.x + at.x
	if not _shore_cells.has(index):
		_shore_cells[index] = ShoreField.build_cell(self, at, plain_corner_heights(at)) if ShoreField.is_shore(self, at) else null
	return _shore_cells[index]


## The floor's height in metres under world position (x, z), on the same surface the
## floor mesh draws.
func ground_height(x: float, z: float) -> float:
	var at: Vector2i = Vector2i(floori(x), floori(z))
	if code_at(at) == 0:
		return height_at(at) * RoomDef.HEIGHT_STEP
	var u: float = x - at.x
	var v: float = z - at.y
	var cell: ShoreField.Cell = shore_cell(at)
	if cell != null:
		return cell.height_at(u, v)
	var c: PackedFloat32Array = plain_corner_heights(at)
	return lerpf(lerpf(c[0], c[1], u), lerpf(c[3], c[2], u), v)


## The walkable pixel nearest `at` within `reach` pixels (square rings), or null if
## there is none. Once a ring holds one, rings out to √2 times as far can still hold a
## nearer one, so those are searched too.
func nearest_walkable(at: Vector2i, reach: int) -> Variant:
	var best: Variant = null
	var best_distance: int = 0
	var last: int = reach
	var radius: int = 0
	while radius <= last:
		# The ring at this radius: its top and bottom rows, then its sides.
		for k: int in maxi(1, 8 * radius):
			var offset: Vector2i
			if k < 2 * radius + 1:
				offset = Vector2i(k - radius, -radius)
			elif k < 4 * radius + 2:
				offset = Vector2i(k - 3 * radius - 1, radius)
			elif k < 6 * radius + 1:
				offset = Vector2i(-radius, k - 5 * radius - 1)
			else:
				offset = Vector2i(radius, k - 7 * radius)
			var distance: int = offset.length_squared()
			if (best == null or distance < best_distance) and has_pixel(at + offset) and is_walkable(at + offset):
				if best == null:
					last = mini(reach, ceili(radius * 1.4143))
				best = at + offset
				best_distance = distance
		radius += 1
	return best


## The centre of pixel `at` on its floor, in world metres.
func world_point(at: Vector2i) -> Vector3:
	return Vector3(at.x + 0.5, height_at(at) * RoomDef.HEIGHT_STEP, at.y + 0.5)


## Hash input for golden tests: size, tiles, codes and heights.
func to_bytes() -> PackedByteArray:
	var bytes: PackedByteArray = PackedInt32Array([size.x, size.y]).to_byte_array()
	bytes.append_array(",".join(tile_ids).to_utf8_buffer())
	bytes.append_array(codes)
	bytes.append_array(heights.to_byte_array())
	return bytes


func _build(layout: Layout, tiles: TileRegistry) -> void:
	size = layout.region.size
	seed_value = layout.seed_value
	safe_everywhere = layout.region.safe
	for placed: Layout.Placement in layout.placements:
		if placed.oriented.room.tags.has("checkpoint"):
			safe_rooms.append(placed.bounds())
	chunks = Vector2i(ceili(float(size.x) / CHUNK), ceili(float(size.y) / CHUNK))
	active.resize(chunks.x * chunks.y)
	codes.resize(size.x * size.y)
	heights.resize(size.x * size.y)
	var areas: Array[Rect2i] = []
	for placed: Layout.Placement in layout.placements:
		areas.append(placed.bounds())
	for corridor: Layout.Corridor in layout.corridors:
		var bounds: Rect2i = Rect2i(corridor.pixels[0], Vector2i.ONE)
		for p: Vector2i in corridor.pixels:
			bounds = bounds.expand(p).expand(p + Vector2i.ONE)
		areas.append(bounds)
	for area: Rect2i in areas:
		var grown: Rect2i = area.grow(MARGIN)
		for cy: int in range(maxi(0, grown.position.y / CHUNK), mini(chunks.y - 1, (grown.end.y - 1) / CHUNK) + 1):
			for cx: int in range(maxi(0, grown.position.x / CHUNK), mini(chunks.x - 1, (grown.end.x - 1) / CHUNK) + 1):
				active[cy * chunks.x + cx] = 1

	var code_of: Dictionary[String, int] = {}
	var code_for: Callable = func(tile: String) -> int:
		if not code_of.has(tile):
			tile_ids.append(tile)
			code_of[tile] = tile_ids.size()
			walkable_codes.append(1 if tiles.has(tile) and tiles.get_tile(tile).walkable else 0)
			low_codes.append(1 if tiles.has(tile) and not tiles.get_tile(tile).walkable and not tiles.get_tile(tile).blocks_sight else 0)
		return code_of[tile]
	for placed: Layout.Placement in layout.placements:
		var oriented: OrientedRoom = placed.oriented
		var local: PackedInt32Array = PackedInt32Array()
		for tile: String in oriented.room.tile_ids:
			local.append(code_for.call(tile))
		for y: int in oriented.size.y:
			var spans: PackedInt32Array = oriented.inside_spans[y]
			var row: int = (y + placed.offset.y) * size.x + placed.offset.x
			for s: int in range(0, spans.size(), 2):
				for x: int in range(spans[s], spans[s + 1]):
					var i: int = y * oriented.size.x + x
					codes[row + x] = local[oriented.codes[i] - 1]
					heights[row + x] = oriented.heights[i] + placed.height
	for corridor: Layout.Corridor in layout.corridors:
		for k: int in corridor.pixels.size():
			var p: Vector2i = corridor.pixels[k]
			codes[p.y * size.x + p.x] = code_for.call(corridor.tiles[k])
			heights[p.y * size.x + p.x] = corridor.heights[k]
	_fill_void()
	_collect_points(layout)


## Gives every empty pixel in an active chunk the tile and height of its nearest wall
## pixel (exact Euclidean distance; Meijster et al. 2000, keeping the nearest feature).
func _fill_void() -> void:
	var low: Vector2i = size
	var high: Vector2i = Vector2i(-1, -1)
	for cy: int in chunks.y:
		for cx: int in chunks.x:
			if active[cy * chunks.x + cx] == 1:
				low = Vector2i(mini(low.x, cx * CHUNK), mini(low.y, cy * CHUNK))
				high = Vector2i(maxi(high.x, mini(size.x, (cx + 1) * CHUNK)), maxi(high.y, mini(size.y, (cy + 1) * CHUNK)))
	if high.x < 0:
		return
	var w: int = high.x - low.x
	var h: int = high.y - low.y
	var far: int = w + h + 1
	# Phase 1, per column: the nearest wall pixel's row above or below, and how far.
	var g: PackedInt32Array = PackedInt32Array()
	var row_of: PackedInt32Array = PackedInt32Array()
	g.resize(w * h)
	row_of.resize(w * h)
	for x: int in w:
		var last: int = -1
		for y: int in h:
			var i: int = (y + low.y) * size.x + x + low.x
			if is_wall_code(codes[i]):
				last = y
			g[y * w + x] = y - last if last >= 0 else far
			row_of[y * w + x] = last
		last = -1
		for y: int in range(h - 1, -1, -1):
			var i: int = (y + low.y) * size.x + x + low.x
			if is_wall_code(codes[i]):
				last = y
			if last >= 0 and last - y < g[y * w + x]:
				g[y * w + x] = last - y
				row_of[y * w + x] = last
	# Phase 2, per row: the lower envelope of the columns' parabolas.
	var s: PackedInt32Array = PackedInt32Array()
	var t: PackedInt32Array = PackedInt32Array()
	s.resize(w)
	t.resize(w)
	for y: int in h:
		var q: int = 0
		s[0] = 0
		t[0] = 0
		for u: int in range(1, w):
			while q >= 0 and _f(t[q], s[q], g[y * w + s[q]]) > _f(t[q], u, g[y * w + u]):
				q -= 1
			if q < 0:
				q = 0
				s[0] = u
			else:
				var cut: int = 1 + _sep(s[q], u, g[y * w + s[q]], g[y * w + u])
				if cut < w:
					q += 1
					s[q] = u
					t[q] = cut
		for x: int in range(w - 1, -1, -1):
			var i: int = (y + low.y) * size.x + x + low.x
			var column: int = s[q]
			if codes[i] == 0 and active[((y + low.y) / CHUNK) * chunks.x + (x + low.x) / CHUNK] == 1 and g[y * w + column] < far:
				var source: int = (row_of[y * w + column] + low.y) * size.x + column + low.x
				codes[i] = codes[source]
				heights[i] = heights[source]
			if x == t[q]:
				q -= 1


static func _f(x: int, i: int, gi: int) -> int:
	return (x - i) * (x - i) + gi * gi


static func _sep(i: int, u: int, gi: int, gu: int) -> int:
	return PixelSdf._floor_div(u * u - i * i + gu * gu - gi * gi, 2 * (u - i))


func _collect_points(layout: Layout) -> void:
	for placed: Layout.Placement in layout.placements:
		for marker: OrientedRoom.Marker in placed.oriented.markers:
			var at: Vector2i = marker.at + placed.offset
			if marker.type == "spawn_group":
				var spawn: Spawn = Spawn.new()
				spawn.position = world_point(at)
				spawn.radius = marker.radius
				spawn.count = marker.count
				spawn.enemy = marker.enemy
				spawns.append(spawn)
			elif marker.type == "chest":
				var chest: Chest = Chest.new()
				chest.position = world_point(at)
				chest.facing = marker.facing
				chests.append(chest)
	for corridor: Layout.Corridor in layout.corridors:
		for marker: OrientedRoom.Marker in corridor.markers:
			var spawn: Spawn = Spawn.new()
			spawn.position = world_point(marker.at)
			spawn.radius = marker.radius
			spawns.append(spawn)
	for destination: String in layout.exits:
		arrivals[destination] = _arrival(layout, layout.exits[destination])


## Whether `point` (world) is in a safe area: anywhere in a town, or in a checkpoint
## room (Q21).
func is_safe(point: Vector3) -> bool:
	if safe_everywhere:
		return true
	var at: Vector2i = Vector2i(floori(point.x), floori(point.z))
	for room: Rect2i in safe_rooms:
		if room.has_point(at):
			return true
	return false


## The checkpoint room (an index into safe_rooms) `point` is in, or -1.
func checkpoint_at(point: Vector3) -> int:
	var at: Vector2i = Vector2i(floori(point.x), floori(point.z))
	for i: int in safe_rooms.size():
		if safe_rooms[i].has_point(at):
			return i
	return -1


## Where a party gathers in checkpoint room `index`: the walkable pixel nearest its
## centre, or null if there's no such room or no floor in it.
func checkpoint_point(index: int) -> Variant:
	if index < 0 or index >= safe_rooms.size():
		return null
	var room: Rect2i = safe_rooms[index]
	var found: Variant = nearest_walkable(room.get_center(), maxi(room.size.x, room.size.y))
	if found == null or not room.has_point(found):
		return null
	return world_point(found)


## The destination of the exit within `radius` metres of `point` (its arrival point is
## where a party leaves as well as arrives), or "".
func exit_near(point: Vector3, radius: float) -> String:
	for destination: String in arrivals:
		var arrival: Vector3 = arrivals[destination]
		if Vector2(arrival.x - point.x, arrival.z - point.z).length() <= radius:
			return destination
	return ""


## Where an exit room's way out is, and so where a party arrives and leaves: with
## walkable floor for ARRIVAL_CLEARANCE pixels all round (so a party fits) where there is
## any, else any walkable pixel.
## - A room joined to nothing (a town, the whole region) leads out through its
##   connectors, the ends of its roads: the pixel nearest them.
## - An exit room joined into a region leads out at its far end: the pixel farthest
##   from its connectors, which lead back in.
func _arrival(layout: Layout, index: int) -> Vector3:
	var placed: Layout.Placement = layout.placements[index]
	var oriented: OrientedRoom = placed.oriented
	var toward: bool = true
	for c: int in oriented.connectors.size():
		if layout.is_linked(index, c):
			toward = false
	var centre: Vector2 = Vector2.ZERO
	var count: int = 0
	for connector: OrientedRoom.Connector in oriented.connectors:
		for p: Vector2i in connector.pixels:
			centre += Vector2(p)
			count += 1
	centre /= maxi(1, count)
	var best: Vector2i = Vector2i(-1, -1)
	var best_score: float = -INF
	for y: int in oriented.size.y:
		for x: int in oriented.size.x:
			var at: Vector2i = Vector2i(x, y) + placed.offset
			if oriented.is_inside(Vector2i(x, y)) and is_walkable(at):
				var d: float = Vector2(x, y).distance_squared_to(centre)
				var score: float = (-d if toward else d) + (1000000.0 if _is_clear(at) else 0.0)
				if score > best_score:
					best_score = score
					best = at
	return world_point(best) if best.x >= 0 else world_point(placed.offset + oriented.size / 2)


func _is_clear(at: Vector2i) -> bool:
	var own: int = height_at(at)
	for dy: int in range(-ARRIVAL_CLEARANCE, ARRIVAL_CLEARANCE + 1):
		for dx: int in range(-ARRIVAL_CLEARANCE, ARRIVAL_CLEARANCE + 1):
			var p: Vector2i = at + Vector2i(dx, dy)
			if not is_walkable(p) or absi(height_at(p) - own) > STEP_LIMIT:
				return false
	return true
