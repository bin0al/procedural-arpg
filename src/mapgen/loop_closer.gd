class_name LoopCloser
extends RefCounted
## Loop closing, layout's last step (E5, mapgen.md): open connectors close together in a
## straight line but far apart on foot get a generated corridor between them.
##
## - Pairs must have the same width and tile strip (walking out of one, the strip reads
##   the same as walking into the other), and only straight, one-pixel-deep connectors
##   take part. Pairs farther apart than the region's reach are skipped.
## - The pair whose walking distance is the largest multiple of its straight distance
##   goes first, at least MIN_DETOUR. Walking distances count corridors already made, so
##   a second corridor beside the first isn't worth it.
## - A corridor leaves each connector straight, then follows an A* route on a coarse
##   grid that keeps MARGIN metres from rooms. "curved" corridors meander and are
##   smoothed; "straight" ones keep to right angles.
## - The corridor sweeps the strip along its centreline. Its pixels may overlap only
##   its two connectors (as a seam), so a route that clips anything is dropped.
## - Corridors get spawn groups about every region.spawn_spacing metres.

## Walking distance over straight distance, the least a pair needs to get a corridor.
const MIN_DETOUR: float = 2.0
## Metres kept between a corridor's edge and rooms or other corridors.
const MARGIN: float = 4.0
## Grid cells are about a third of the corridor's width, within these bounds (metres).
const MIN_CELL: int = 3
const MAX_CELL: int = 8
## Curved corridors: the most a meander point moves sideways, as a fraction of the
## distance between meander points (capped at the corridor's width), and how often the
## route is smoothed.
const MEANDER: float = 0.3
## The steepest a corridor may climb or fall between its ends: metres per metre along it.
const MAX_GRADE: float = 0.2
## Meander points are about this many corridor widths apart (at least 12 m).
const MEANDER_SPACING: float = 1.5
const SMOOTHING: int = 4


class End:
	var placement: int = 0
	var connector: int = 0
	## Region metres: the middle of the connector's pixel centres.
	var centre: Vector2 = Vector2.ZERO
	## Outward, a unit vector.
	var normal: Vector2 = Vector2.ZERO
	## Tiles left to right, looking outward.
	var strip: PackedStringArray = PackedStringArray()
	var pixels: Array[Vector2i] = []
	## The connector's floor height in the region, in steps.
	var height: int = 0


var _layout: Layout
var _region: RegionDef
var _rng: RandomNumberGenerator
## Pixels taken by corridors so far.
var _taken: Dictionary[Vector2i, bool] = {}


## Adds corridors to `layout`. `average_room` is the set's average room size in metres,
## for the default reach.
static func close(layout: Layout, region: RegionDef, average_room: float, rng: RandomNumberGenerator) -> void:
	var closer: LoopCloser = LoopCloser.new()
	closer._layout = layout
	closer._region = region
	closer._rng = rng
	closer._run(float(region.loop_reach) if region.loop_reach > 0 else 2.0 * average_room)


func _run(reach: float) -> void:
	var ends: Array[End] = []
	for slot: Vector2i in _layout.open_connectors():
		var end: End = _end(slot)
		if end != null:
			ends.append(end)
	var used: Dictionary[int, bool] = {}
	var failed: Dictionary[Vector2i, bool] = {}
	while true:
		var walk: Array[PackedFloat32Array] = _walking(ends)
		var best: Vector2i = Vector2i(-1, -1)
		var best_detour: float = MIN_DETOUR
		for i: int in ends.size():
			for j: int in range(i + 1, ends.size()):
				if used.has(i) or used.has(j) or failed.has(Vector2i(i, j)):
					continue
				var a: End = ends[i]
				var b: End = ends[j]
				if a.placement == b.placement or a.strip.size() != b.strip.size() or a.strip != _reversed(b.strip):
					continue
				var straight: float = a.centre.distance_to(b.centre)
				if straight > reach or straight <= 0.0:
					continue
				var detour: float = walk[i][j] / straight
				if detour > best_detour:
					best_detour = detour
					best = Vector2i(i, j)
		if best.x < 0:
			return
		var corridor: Layout.Corridor = _route(ends[best.x], ends[best.y])
		if corridor == null:
			failed[best] = true
			continue
		_layout.corridors.append(corridor)
		for p: Vector2i in corridor.pixels:
			_taken[p] = true
		used[best.x] = true
		used[best.y] = true


## The connector as a corridor end, or null if it isn't straight and one pixel deep.
func _end(slot: Vector2i) -> End:
	var placed: Layout.Placement = _layout.placements[slot.x]
	var connector: OrientedRoom.Connector = placed.oriented.connectors[slot.y]
	var bounds: Rect2i = connector.bounds
	if mini(bounds.size.x, bounds.size.y) != 1 or connector.pixels.size() != maxi(bounds.size.x, bounds.size.y):
		return null
	var end: End = End.new()
	end.placement = slot.x
	end.connector = slot.y
	end.pixels = _layout.connector_pixels(slot.x, slot.y)
	end.height = placed.height + connector.height
	end.centre = Vector2(bounds.position + placed.offset) + Vector2(bounds.size) * 0.5
	end.normal = {"n": Vector2.UP, "s": Vector2.DOWN, "e": Vector2.RIGHT, "w": Vector2.LEFT}[connector.facing]
	# Pixels are in reading order: left to right looking north or east, reversed south
	# or west.
	end.strip = connector.tiles if connector.facing in ["n", "e"] else _reversed(connector.tiles)
	if (connector.facing in ["n", "s"]) != (bounds.size.y == 1):
		return null
	return end


static func _reversed(strip: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = strip.duplicate()
	out.reverse()
	return out


# ---------------------------------------------------------------- walking distance

## Walking distances between ends, through rooms (connector to connector in a straight
## line), seams and corridors.
func _walking(ends: Array[End]) -> Array[PackedFloat32Array]:
	var nodes: Dictionary[Vector2i, int] = {}
	var centres: Array[Vector2] = []
	for p: int in _layout.placements.size():
		var placed: Layout.Placement = _layout.placements[p]
		for c: int in placed.oriented.connectors.size():
			nodes[Vector2i(p, c)] = centres.size()
			var bounds: Rect2i = placed.oriented.connectors[c].bounds
			centres.append(Vector2(bounds.position + placed.offset) + Vector2(bounds.size) * 0.5)
	var edges: Array[Dictionary] = []
	for i: int in centres.size():
		edges.append({})
	var connect: Callable = func(i: int, j: int, cost: float) -> void:
		edges[i][j] = minf(edges[i].get(j, INF), cost)
		edges[j][i] = minf(edges[j].get(i, INF), cost)
	for p: int in _layout.placements.size():
		var count: int = _layout.placements[p].oriented.connectors.size()
		for c: int in count:
			for d: int in range(c + 1, count):
				connect.call(nodes[Vector2i(p, c)], nodes[Vector2i(p, d)], centres[nodes[Vector2i(p, c)]].distance_to(centres[nodes[Vector2i(p, d)]]))
	for link: Layout.Link in _layout.links:
		connect.call(nodes[Vector2i(link.a, link.a_connector)], nodes[Vector2i(link.b, link.b_connector)], 0.0)
	for corridor: Layout.Corridor in _layout.corridors:
		connect.call(nodes[Vector2i(corridor.a, corridor.a_connector)], nodes[Vector2i(corridor.b, corridor.b_connector)], corridor.length)
	var out: Array[PackedFloat32Array] = []
	for end: End in ends:
		var from: int = nodes[Vector2i(end.placement, end.connector)]
		var dist: PackedFloat32Array = _dijkstra(from, edges)
		var row: PackedFloat32Array = PackedFloat32Array()
		for other: End in ends:
			row.append(dist[nodes[Vector2i(other.placement, other.connector)]])
		out.append(row)
	return out


static func _dijkstra(from: int, edges: Array[Dictionary]) -> PackedFloat32Array:
	var dist: PackedFloat32Array = PackedFloat32Array()
	dist.resize(edges.size())
	dist.fill(INF)
	dist[from] = 0.0
	var done: PackedByteArray = PackedByteArray()
	done.resize(edges.size())
	for step: int in edges.size():
		var best: int = -1
		for i: int in edges.size():
			if done[i] == 0 and dist[i] < INF and (best < 0 or dist[i] < dist[best]):
				best = i
		if best < 0:
			break
		done[best] = 1
		for next: int in edges[best]:
			dist[next] = minf(dist[next], dist[best] + edges[best][next])
	return dist


# ---------------------------------------------------------------- routing

## The corridor from `a` to `b`, or null if it can't be routed cleanly.
func _route(a: End, b: End) -> Layout.Corridor:
	var width: int = a.strip.size()
	var cell: int = clampi(roundi(width / 3.0), MIN_CELL, MAX_CELL)
	var reach_cells: int = ceili((width * 0.5 + MARGIN) / cell)
	var stub: float = (reach_cells + 2) * cell
	var start: Vector2 = a.centre + a.normal * stub
	var finish: Vector2 = b.centre + b.normal * stub
	var bounds: Rect2 = Rect2(start, Vector2.ZERO).expand(finish).grow(maxf(start.distance_to(finish) * 0.5, stub * 2.0))
	bounds = bounds.intersection(Rect2(Vector2.ZERO, Vector2(_region.size)))
	var origin: Vector2i = Vector2i(floori(bounds.position.x), floori(bounds.position.y))
	var grid: Vector2i = Vector2i(ceili(bounds.size.x / cell), ceili(bounds.size.y / cell))
	if grid.x < 2 or grid.y < 2:
		return null
	var blocked: PackedByteArray = _blocked(origin, grid, cell, reach_cells, width * 0.5 + MARGIN)
	var astar: AStarGrid2D = AStarGrid2D.new()
	astar.region = Rect2i(Vector2i.ZERO, grid)
	astar.cell_size = Vector2.ONE
	if _region.corridor_style == "straight":
		astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	else:
		astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for y: int in grid.y:
		for x: int in grid.x:
			if blocked[y * grid.x + x] == 1:
				astar.set_point_solid(Vector2i(x, y))
	var from_cell: Vector2i = Vector2i(((start - Vector2(origin)) / cell).floor())
	var to_cell: Vector2i = Vector2i(((finish - Vector2(origin)) / cell).floor())
	if not astar.is_in_boundsv(from_cell) or not astar.is_in_boundsv(to_cell) or astar.is_point_solid(from_cell) or astar.is_point_solid(to_cell):
		return null
	var path: Array[Vector2i] = astar.get_id_path(from_cell, to_cell)
	if path.is_empty():
		return null
	var route: PackedVector2Array = PackedVector2Array()
	for at: Vector2i in path:
		route.append(Vector2(origin) + (Vector2(at) + Vector2(0.5, 0.5)) * cell)
	route[0] = start
	route[route.size() - 1] = finish
	var clear: Callable = func(p: Vector2, q: Vector2) -> bool: return _clear(p, q, astar, origin, cell)
	var points: PackedVector2Array = PackedVector2Array([a.centre])
	if _region.corridor_style == "straight":
		points.append_array(_pull_square(route, clear))
	else:
		# Smoothed from the middle of each stub, so the turn where the stub meets the
		# route is rounded but the stub's inner half stays straight.
		var curve: PackedVector2Array = PackedVector2Array([a.centre + a.normal * stub * 0.5])
		curve.append_array(_meander(_pull(route, clear), width, clear))
		curve.append(b.centre + b.normal * stub * 0.5)
		points.append_array(_smooth(curve, SMOOTHING))
	points.append(b.centre)
	return _sweep(a, b, points)


## Per grid cell: 1 if a room or corridor pixel is within `clearance` metres (roughly:
## `reach_cells` cells) or the region's edge is.
func _blocked(origin: Vector2i, grid: Vector2i, cell: int, reach_cells: int, clearance: float) -> PackedByteArray:
	var used: PackedByteArray = PackedByteArray()
	used.resize(grid.x * grid.y)
	var area: Rect2i = Rect2i(origin, grid * cell)
	var mark: Callable = func(x0: int, x1: int, y: int) -> void:
		var gy: int = (y - origin.y) / cell
		if y < origin.y or gy >= grid.y:
			return
		for gx: int in range(maxi(0, (x0 - origin.x) / cell), mini(grid.x - 1, (x1 - 1 - origin.x) / cell) + 1):
			used[gy * grid.x + gx] = 1
	for placed: Layout.Placement in _layout.placements:
		if not area.intersects(placed.bounds()):
			continue
		for row: int in placed.oriented.size.y:
			var y: int = row + placed.offset.y
			if y < origin.y or y >= area.end.y:
				continue
			var spans: PackedInt32Array = placed.oriented.inside_spans[row]
			for i: int in range(0, spans.size(), 2):
				if spans[i + 1] + placed.offset.x > origin.x and spans[i] + placed.offset.x < area.end.x:
					mark.call(spans[i] + placed.offset.x, spans[i + 1] + placed.offset.x, y)
	for p: Vector2i in _taken:
		if area.has_point(p):
			mark.call(p.x, p.x + 1, p.y)
	# Square dilation, one axis at a time.
	var wide: PackedByteArray = PackedByteArray()
	wide.resize(used.size())
	for y: int in grid.y:
		for x: int in grid.x:
			if used[y * grid.x + x] == 1:
				for dx: int in range(maxi(0, x - reach_cells), mini(grid.x, x + reach_cells + 1)):
					wide[y * grid.x + dx] = 1
	var out: PackedByteArray = PackedByteArray()
	out.resize(used.size())
	for y: int in grid.y:
		for x: int in grid.x:
			if wide[y * grid.x + x] == 1:
				for dy: int in range(maxi(0, y - reach_cells), mini(grid.y, y + reach_cells + 1)):
					out[dy * grid.x + x] = 1
	for y: int in grid.y:
		for x: int in grid.x:
			var centre: Vector2 = Vector2(origin) + (Vector2(x, y) + Vector2(0.5, 0.5)) * cell
			if minf(minf(centre.x, centre.y), minf(_region.size.x - centre.x, _region.size.y - centre.y)) < clearance:
				out[y * grid.x + x] = 1
	return out


## Whether the straight line from `p` to `q` crosses only free cells.
static func _clear(p: Vector2, q: Vector2, astar: AStarGrid2D, origin: Vector2i, cell: int) -> bool:
	var steps: int = maxi(1, ceili(p.distance_to(q) / (cell * 0.5)))
	for i: int in steps + 1:
		var at: Vector2i = Vector2i(((p.lerp(q, float(i) / steps) - Vector2(origin)) / cell).floor())
		if not astar.is_in_boundsv(at) or astar.is_point_solid(at):
			return false
	return true


## Fewest points: from each point, straight on to the farthest one in clear sight.
static func _pull(route: PackedVector2Array, clear: Callable) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([route[0]])
	var i: int = 0
	while i < route.size() - 1:
		var j: int = route.size() - 1
		while j > i + 1 and not clear.call(route[i], route[j]):
			j -= 1
		out.append(route[j])
		i = j
	return out


## Fewest right-angle turns: from each point, an L (either way round) to the farthest
## point it reaches cleanly.
static func _pull_square(route: PackedVector2Array, clear: Callable) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([route[0]])
	var i: int = 0
	while i < route.size() - 1:
		var p: Vector2 = route[i]
		var reached: int = i + 1
		var corner: Vector2 = Vector2(INF, INF)
		for j: int in range(route.size() - 1, i, -1):
			var q: Vector2 = route[j]
			for c: Vector2 in [Vector2(q.x, p.y), Vector2(p.x, q.y)]:
				if clear.call(p, c) and clear.call(c, q):
					reached = j
					corner = c
					break
			if corner.x < INF:
				break
		if corner.x < INF and not corner.is_equal_approx(p) and not corner.is_equal_approx(route[reached]):
			out.append(corner)
		out.append(route[reached])
		i = reached
	return out


## Splits long legs and moves the new points sideways, so even a straight run bends.
## A move that would leave clear cells is dropped.
func _meander(route: PackedVector2Array, width: int, clear: Callable) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([route[0]])
	var spacing: float = maxf(width * MEANDER_SPACING, 12.0)
	for i: int in route.size() - 1:
		var p: Vector2 = route[i]
		var q: Vector2 = route[i + 1]
		var pieces: int = maxi(1, ceili(p.distance_to(q) / spacing))
		var side: Vector2 = (q - p).normalized().orthogonal()
		var last: Vector2 = p
		for k: int in range(1, pieces):
			var base: Vector2 = p.lerp(q, float(k) / pieces)
			var moved: Vector2 = base + side * _rng.randf_range(-1.0, 1.0) * minf(MEANDER * p.distance_to(q) / pieces, width)
			if clear.call(last, moved) and clear.call(moved, q):
				out.append(moved)
				last = moved
		out.append(q)
	return out


## Chaikin corner cutting; the end points stay put.
static func _smooth(route: PackedVector2Array, times: int) -> PackedVector2Array:
	var out: PackedVector2Array = route
	for t: int in times:
		if out.size() < 3:
			return out
		var next: PackedVector2Array = PackedVector2Array([out[0]])
		for i: int in out.size() - 1:
			if i > 0:
				next.append(out[i].lerp(out[i + 1], 0.25))
			if i < out.size() - 2:
				next.append(out[i].lerp(out[i + 1], 0.75))
		next.append(out[out.size() - 1])
		out = next
	return out


# ---------------------------------------------------------------- sweeping

## The corridor's pixels along `points`, or null if they clip a room, another corridor
## or the region's edge, or don't match both connectors.
func _sweep(a: End, b: End, points: PackedVector2Array) -> Layout.Corridor:
	var width: int = a.strip.size()
	var half: float = width * 0.5
	var length: float = 0.0
	var starts: PackedFloat32Array = PackedFloat32Array()
	for i: int in points.size() - 1:
		starts.append(length)
		length += points[i].distance_to(points[i + 1])
	if length <= 0.0 or absf(b.height - a.height) * RoomDef.HEIGHT_STEP > MAX_GRADE * length:
		return null
	# Per pixel: [distance from the centreline, index into the strip, distance along].
	var best: Dictionary[Vector2i, Vector3] = {}
	var last: int = points.size() - 2
	for i: int in points.size() - 1:
		var p: Vector2 = points[i]
		var q: Vector2 = points[i + 1]
		var d: Vector2 = q - p
		var length_squared: float = d.length_squared()
		if length_squared == 0.0:
			continue
		var left: Vector2 = Vector2(d.y, -d.x).normalized()
		var low: Vector2i = Vector2i(floori(minf(p.x, q.x) - half), floori(minf(p.y, q.y) - half))
		var high: Vector2i = Vector2i(ceili(maxf(p.x, q.x) + half), ceili(maxf(p.y, q.y) + half))
		for y: int in range(low.y, high.y + 1):
			for x: int in range(low.x, high.x + 1):
				var at: Vector2 = Vector2(x + 0.5, y + 0.5)
				var t: float = (at - p).dot(d) / length_squared
				# Flat ends: nothing behind either connector.
				if (i == 0 and t < -0.0001) or (i == last and t > 1.0001):
					continue
				var nearest: Vector2 = p + d * clampf(t, 0.0, 1.0)
				var distance: float = at.distance_to(nearest)
				if distance > half:
					continue
				var pixel: Vector2i = Vector2i(x, y)
				if not best.has(pixel) or distance < best[pixel].x:
					var across: float = (at - nearest).dot(left)
					best[pixel] = Vector3(distance, clampi(floori(half - across), 0, width - 1), starts[i] + sqrt(length_squared) * clampf(t, 0.0, 1.0))
	var seam: Dictionary[Vector2i, String] = {}
	for i: int in a.pixels.size():
		seam[a.pixels[i]] = _layout.placements[a.placement].oriented.tile_at(a.pixels[i] - _layout.placements[a.placement].offset)
	for i: int in b.pixels.size():
		seam[b.pixels[i]] = _layout.placements[b.placement].oriented.tile_at(b.pixels[i] - _layout.placements[b.placement].offset)
	var pixels: Array[Vector2i] = best.keys()
	pixels.sort_custom(func(m: Vector2i, n: Vector2i) -> bool: return m.y < n.y or (m.y == n.y and m.x < n.x))
	var region_rect: Rect2i = Rect2i(Vector2i.ZERO, _region.size)
	var corridor: Layout.Corridor = Layout.Corridor.new()
	var covered: int = 0
	for pixel: Vector2i in pixels:
		var tile: String = a.strip[int(best[pixel].y)]
		if not region_rect.has_point(pixel) or _taken.has(pixel):
			return null
		if seam.has(pixel):
			if seam[pixel] != tile:
				return null
			covered += 1
		elif _in_room(pixel):
			return null
		corridor.pixels.append(pixel)
		corridor.tiles.append(tile)
		corridor.heights.append(a.height if seam.has(pixel) and a.pixels.has(pixel) else (b.height if seam.has(pixel) else roundi(lerpf(a.height, b.height, best[pixel].z / length))))
	if covered != seam.size():
		return null
	corridor.a = a.placement
	corridor.a_connector = a.connector
	corridor.b = b.placement
	corridor.b_connector = b.connector
	corridor.points = points
	corridor.strip = a.strip
	corridor.length = length
	corridor.a_height = a.height
	corridor.b_height = b.height
	_add_spawns(corridor, width)
	return corridor


func _in_room(pixel: Vector2i) -> bool:
	for placed: Layout.Placement in _layout.placements:
		if placed.bounds().has_point(pixel) and placed.oriented.is_inside(pixel - placed.offset):
			return true
	return false


## Spawn groups about every region.spawn_spacing metres along the corridor, nudged a
## little along it.
func _add_spawns(corridor: Layout.Corridor, width: int) -> void:
	var spacing: int = _region.spawn_spacing
	if spacing <= 0 or corridor.length < spacing:
		return
	var count: int = floori(corridor.length / spacing)
	var step: float = corridor.length / count
	for k: int in count:
		var along: float = (k + 0.5 + _rng.randf_range(-0.25, 0.25)) * step
		var marker: OrientedRoom.Marker = OrientedRoom.Marker.new()
		marker.type = "spawn_group"
		marker.at = Vector2i(_point_along(corridor.points, along).floor())
		marker.radius = maxi(1, width / 3)
		corridor.markers.append(marker)


static func _point_along(points: PackedVector2Array, along: float) -> Vector2:
	var left: float = along
	for i: int in points.size() - 1:
		var piece: float = points[i].distance_to(points[i + 1])
		if left <= piece and piece > 0.0:
			return points[i].lerp(points[i + 1], left / piece)
		left -= piece
	return points[points.size() - 1]
