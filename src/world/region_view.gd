class_name RegionView
extends Node3D
## Builds a RegionMap in 3D (E6), one floor and one wall mesh per active chunk, plus
## collision and features. Presentation only: it reads the map and never changes it.
##
## - Floors: a quad per walkable pixel on the map's corner heights (smooth slopes, sheer
##   ledges), with skirts where neighbouring quads don't meet. With a feature kit
##   (FeatureKit, E8), colours are the kit's ground colours, blended at each corner
##   between the pixels around it; without one, the tiles' editor colours.
## - Walls: non-walkable pixels stand WALL_HEIGHT metres above their floor, rounded to
##   whole metres so neighbouring tops merge into rectangles; sides face the floor and
##   lower tops.
## - Tiles the kit fills (a dense forest) are no blocks: features stand on a forest floor
##   near walkable ground (ChunkDressing), under a canopy roof farther in, and invisible
##   walls keep fighters out. Features are MultiMesh instances, one per chunk and variant.
## - Collision (Fighter.LAYER_WORLD): one-sided faces. Wall sides block; a ledge blocks
##   from below only, so it can be dropped off but not climbed. Floor that ends at
##   nothing (the region's edge) gets an invisible wall.

const WALL_HEIGHT: float = 4.0
## Wall sides are darker than their tops.
const SIDE_SHADE: float = 0.55

var map: RegionMap
## Shared by every chunk (the occlusion fade sets their parameters).
var materials: WorldMaterials
## Null for plain blocks and editor colours.
var kit: FeatureKit
var region_seed: int = 0
## Every walkable floor triangle (skirts included, the forest floor not), for baking
## navigation (RegionNavigation).
var nav_source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()


class Surface:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()


	## Corners in clockwise order seen from the front (Godot's front face).
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
		var normal: Vector3 = (d - a).cross(b - a).normalized()
		var base: int = vertices.size()
		vertices.append_array(PackedVector3Array([a, b, c, d]))
		normals.append_array(PackedVector3Array([normal, normal, normal, normal]))
		colors.append_array(PackedColorArray([color, color, color, color]))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


	## Like quad, with a colour per corner.
	func blended_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, corner_colors: PackedColorArray) -> void:
		quad(a, b, c, d, Color.WHITE)
		var base: int = colors.size() - 4
		for k: int in 4:
			colors[base + k] = corner_colors[k]


	## The triangles as a flat list of corners.
	func triangles() -> PackedVector3Array:
		var out: PackedVector3Array = PackedVector3Array()
		out.resize(indices.size())
		for i: int in indices.size():
			out[i] = vertices[indices[i]]
		return out


	func mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var out: ArrayMesh = ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out


## Collision triangles, wound like Surface.quad.
static func _face(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append_array(PackedVector3Array([a, b, c, a, c, d]))


## `feature_kit` dresses the tiles it names (null for editor colours and plain blocks);
## `seed_value` picks the region's feature variants and their placement.
static func build(region_map: RegionMap, tiles: TileRegistry, world_materials: WorldMaterials = null, feature_kit: FeatureKit = null, seed_value: int = 0) -> RegionView:
	var view: RegionView = RegionView.new()
	view.name = "RegionView"
	view.map = region_map
	view.materials = world_materials if world_materials != null else WorldMaterials.new()
	view.kit = feature_kit
	view.region_seed = seed_value
	var colors: PackedColorArray = PackedColorArray([Color.MAGENTA])
	var dresses: Array[FeatureKit.TileDress] = ChunkDressing.dresses_by_code(region_map, feature_kit)
	for code: int in range(1, dresses.size()):
		var id: String = region_map.tile_ids[code - 1]
		colors.append(dresses[code].ground if dresses[code] != null else (tiles.get_tile(id).color if tiles.has(id) else Color.MAGENTA))
	for cy: int in region_map.chunks.y:
		for cx: int in region_map.chunks.x:
			if region_map.is_active_chunk(Vector2i(cx, cy)):
				view._build_chunk(Vector2i(cx, cy), colors, dresses)
	return view


## Top of the wall standing on pixel `at`, in metres.
func wall_top(at: Vector2i) -> float:
	return roundf(map.height_at(at) * RoomDef.HEIGHT_STEP) + WALL_HEIGHT


func _build_chunk(chunk: Vector2i, colors: PackedColorArray, dresses: Array[FeatureKit.TileDress]) -> void:
	var grid: ChunkGrid = ChunkGrid.new(map, chunk)
	var ground: Surface = Surface.new()
	var walls: Surface = Surface.new()
	var faces: PackedVector3Array = PackedVector3Array()
	var merged: PackedByteArray = PackedByteArray()
	merged.resize(grid.w * grid.h)
	var w: int = grid.w
	var dressing: ChunkDressing = ChunkDressing.build(map, kit, region_seed, chunk) if kit != null else null
	if dressing != null:
		grid.blend(colors)
	# Canopy roof and forest floor pixels, with their heights in steps; the rest count
	# as merged.
	var roof_merged: PackedByteArray = PackedByteArray()
	roof_merged.resize(grid.w * grid.h)
	roof_merged.fill(1)
	var roof_tops: PackedInt32Array = PackedInt32Array()
	roof_tops.resize(grid.w * grid.h)
	var under_merged: PackedByteArray = roof_merged.duplicate()
	for j: int in range(ChunkGrid.BORDER, ChunkGrid.BORDER + grid.size.y):
		for i: int in range(ChunkGrid.BORDER, ChunkGrid.BORDER + grid.size.x):
			var p: int = j * w + i
			var code: int = grid.codes[p]
			if code == 0:
				continue
			var x: float = grid.ox + i
			var z: float = grid.oy + j
			if grid.walk[p] == 1:
				_floor(grid, i, j, x, z, colors[code], ground, faces)
				_edges(grid, p, x, z, faces)
				continue
			if dressing != null and dresses[code] != null and dresses[code].fills():
				var away: float = dressing.metres(i - ChunkGrid.BORDER, j - ChunkGrid.BORDER)
				_filled(grid, p, x, z, faces)
				if away >= ChunkDressing.ROOF_GAP:
					roof_merged[p] = 0
					# Whole metres, so the roof steps rarely where the floor below it does.
					var steps_per_metre: int = roundi(1.0 / RoomDef.HEIGHT_STEP)
					roof_tops[p] = roundi(grid.heights[p] * RoomDef.HEIGHT_STEP + dresses[code].canopy_height) * steps_per_metre
				if away < ChunkDressing.FLOOR_BAND:
					under_merged[p] = 0
				continue
			var top: int = grid.tops[p]
			var color: Color = colors[code]
			var shade: Color = color * SIDE_SHADE
			for side: int in 4:
				var n: int = p + [1, -1, -w, w][side]
				var next_code: int = grid.codes[n]
				if next_code == 0 or (grid.walk[n] == 0 and grid.tops[n] >= top):
					continue
				var left: Vector2 = [Vector2(x + 1, z + 1), Vector2(x, z), Vector2(x + 1, z), Vector2(x, z + 1)][side]
				var right: Vector2 = [Vector2(x + 1, z), Vector2(x, z + 1), Vector2(x, z), Vector2(x + 1, z + 1)][side]
				if grid.walk[n] == 1:
					var c: PackedFloat32Array = grid.corners(n % w, n / w)
					var under_left: int = [3, 1, 2, 0][side]
					var under_right: int = [0, 2, 3, 1][side]
					_skirt(Vector3(left.x, 0, left.y), Vector3(right.x, 0, right.y), top, top, c[under_right], c[under_left], shade, walls, faces, true)
				else:
					_skirt(Vector3(left.x, 0, left.y), Vector3(right.x, 0, right.y), top, top, grid.tops[n], grid.tops[n], shade, walls, faces, false)
			if merged[p] == 0:
				_wall_top(grid, i, j, merged, grid.tops, 1.0, color, walls)
	# Navigation gets the walkable floor only: the forest floor below joins the same mesh,
	# but fighters can't stand on it.
	var walkable: PackedVector3Array = ground.triangles()
	var roofed: PackedByteArray = roof_merged.duplicate()
	for j: int in range(ChunkGrid.BORDER, ChunkGrid.BORDER + grid.size.y):
		for i: int in range(ChunkGrid.BORDER, ChunkGrid.BORDER + grid.size.x):
			var p: int = j * w + i
			if roofed[p] == 0:
				_roof_edges(grid, p, roofed, roof_tops, dresses[grid.codes[p]].canopy, walls)
			if roof_merged[p] == 0:
				_wall_top(grid, i, j, roof_merged, roof_tops, RoomDef.HEIGHT_STEP, dresses[grid.codes[p]].canopy, walls)
			if under_merged[p] == 0:
				_wall_top(grid, i, j, under_merged, grid.heights, RoomDef.HEIGHT_STEP, dresses[grid.codes[p]].ground, ground)
	var holder: Node3D = Node3D.new()
	holder.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	add_child(holder)
	if not walkable.is_empty():
		nav_source.add_faces(walkable, Transform3D.IDENTITY)
	if not ground.vertices.is_empty():
		var floor_mesh: MeshInstance3D = MeshInstance3D.new()
		floor_mesh.name = "Floor"
		floor_mesh.mesh = ground.mesh()
		floor_mesh.material_override = materials.floor
		holder.add_child(floor_mesh)
	if not walls.vertices.is_empty():
		var wall_mesh: MeshInstance3D = MeshInstance3D.new()
		wall_mesh.name = "Walls"
		wall_mesh.mesh = walls.mesh()
		wall_mesh.material_override = materials.walls
		holder.add_child(wall_mesh)
	if dressing != null:
		_add_features(dressing, holder)
	if not faces.is_empty():
		var body: StaticBody3D = StaticBody3D.new()
		body.name = "Collision"
		body.collision_layer = Fighter.LAYER_WORLD
		body.collision_mask = 0
		var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		shape.backface_collision = false
		shape.set_faces(faces)
		var collider: CollisionShape3D = CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		holder.add_child(body)


## A chunk's codes, heights and wall tops with a border around it, and its floor corner
## heights, in local arrays: building meshes from these is much faster than asking the
## map pixel by pixel. Corners match RegionMap.corner_heights.
class ChunkGrid:
	## Wide enough that border pixels' corners see all their neighbours.
	const BORDER: int = 2

	var size: Vector2i
	var ox: int = 0
	var oy: int = 0
	var w: int = 0
	var h: int = 0
	var codes: PackedInt32Array = PackedInt32Array()
	var heights: PackedInt32Array = PackedInt32Array()
	var walk: PackedByteArray = PackedByteArray()
	## Wall tops in whole metres.
	var tops: PackedInt32Array = PackedInt32Array()
	## Per corner point ((w + 1) per row; point (i, j) is pixel (i, j)'s top-left): the
	## average floor height in metres, and 1 if every pixel around it is within
	## STEP_LIMIT of the others, so all of them share that average.
	var average: PackedFloat32Array = PackedFloat32Array()
	var even: PackedByteArray = PackedByteArray()


	func _init(map: RegionMap, chunk: Vector2i) -> void:
		var origin: Vector2i = chunk * RegionMap.CHUNK
		size = Vector2i(mini(map.size.x, origin.x + RegionMap.CHUNK), mini(map.size.y, origin.y + RegionMap.CHUNK)) - origin
		ox = origin.x - BORDER
		oy = origin.y - BORDER
		w = size.x + 2 * BORDER
		h = size.y + 2 * BORDER
		codes.resize(w * h)
		heights.resize(w * h)
		walk.resize(w * h)
		tops.resize(w * h)
		for j: int in h:
			var y: int = oy + j
			if y < 0 or y >= map.size.y:
				continue
			for i: int in w:
				var x: int = ox + i
				if x < 0 or x >= map.size.x:
					continue
				var src: int = y * map.size.x + x
				var p: int = j * w + i
				codes[p] = map.codes[src]
				heights[p] = map.heights[src]
				walk[p] = map.walkable_codes[codes[p]]
				tops[p] = roundi(heights[p] * RoomDef.HEIGHT_STEP + WALL_HEIGHT)
		average.resize((w + 1) * (h + 1))
		even.resize((w + 1) * (h + 1))
		for j: int in range(1, h):
			for i: int in range(1, w):
				var total: int = 0
				var count: int = 0
				var low: int = 1 << 30
				var high: int = -(1 << 30)
				var p: int = (j - 1) * w + i - 1
				for k: int in 4:
					if codes[p] != 0:
						var height: int = heights[p]
						total += height
						count += 1
						low = mini(low, height)
						high = maxi(high, height)
					# Top-left, top-right, bottom-left, bottom-right.
					p += 1 if k != 1 else w - 1
				var c: int = j * (w + 1) + i
				if count > 0:
					average[c] = float(total) / count * RoomDef.HEIGHT_STEP
					even[c] = 1 if high - low <= RegionMap.STEP_LIMIT else 0


	## Per corner point, the average colour of the realized pixels around it (blend).
	var corner_colors: PackedColorArray = PackedColorArray()


	## Fills corner_colors from a colour per tile code.
	func blend(colors: PackedColorArray) -> void:
		corner_colors.resize((w + 1) * (h + 1))
		for j: int in range(1, h):
			for i: int in range(1, w):
				var total: Color = Color(0, 0, 0, 0)
				var count: int = 0
				var p: int = (j - 1) * w + i - 1
				for k: int in 4:
					var code: int = codes[p]
					if code != 0:
						total += colors[code]
						count += 1
					p += 1 if k != 1 else w - 1
				if count > 0:
					corner_colors[j * (w + 1) + i] = total / count


	## Pixel (i, j)'s blended corner colours, in corners() order.
	func colors_at(i: int, j: int) -> PackedColorArray:
		var c: int = j * (w + 1) + i
		return PackedColorArray([corner_colors[c], corner_colors[c + 1], corner_colors[c + w + 2], corner_colors[c + w + 1]])


	## Pixel (i, j)'s corner heights: [top-left, top-right, bottom-right, bottom-left].
	func corners(i: int, j: int) -> PackedFloat32Array:
		var out: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		var own: int = heights[j * w + i]
		var k: int = 0
		for corner: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
			var c: int = corner.y * (w + 1) + corner.x
			if even[c] == 1:
				out[k] = average[c]
			else:
				var total: int = 0
				var count: int = 0
				for p: int in [(corner.y - 1) * w + corner.x - 1, (corner.y - 1) * w + corner.x, corner.y * w + corner.x - 1, corner.y * w + corner.x]:
					if codes[p] != 0 and absi(heights[p] - own) <= RegionMap.STEP_LIMIT:
						total += heights[p]
						count += 1
				out[k] = float(total) / maxi(1, count) * RoomDef.HEIGHT_STEP
			k += 1
		return out


## A walkable pixel's quad, and skirts (with ledge collision) toward its east and south
## neighbours where their floors don't meet.
func _floor(grid: ChunkGrid, i: int, j: int, x: float, z: float, color: Color, surface: Surface, faces: PackedVector3Array) -> void:
	var c: PackedFloat32Array = grid.corners(i, j)
	if grid.corner_colors.is_empty():
		surface.quad(Vector3(x, c[0], z), Vector3(x + 1, c[1], z), Vector3(x + 1, c[2], z + 1), Vector3(x, c[3], z + 1), color)
	else:
		surface.blended_quad(Vector3(x, c[0], z), Vector3(x + 1, c[1], z), Vector3(x + 1, c[2], z + 1), Vector3(x, c[3], z + 1), grid.colors_at(i, j))
	var p: int = j * grid.w + i
	var own: int = grid.heights[p]
	var shade: Color = color * SIDE_SHADE
	# East: our right edge (top-right, bottom-right) against their left (top-left, bottom-left).
	if grid.walk[p + 1] == 1:
		var e: PackedFloat32Array = grid.corners(i + 1, j)
		var ledge: bool = absi(grid.heights[p + 1] - own) > RegionMap.STEP_LIMIT
		if c[1] > e[0] + 0.001 or c[2] > e[3] + 0.001:
			# We're higher: the face looks east, its left end at the south.
			_skirt(Vector3(x + 1, 0, z + 1), Vector3(x + 1, 0, z), c[2], c[1], e[0], e[3], shade, surface, faces, ledge)
		elif e[0] > c[1] + 0.001 or e[3] > c[2] + 0.001:
			_skirt(Vector3(x + 1, 0, z), Vector3(x + 1, 0, z + 1), e[0], e[3], c[2], c[1], shade, surface, faces, ledge)
	if grid.walk[p + grid.w] == 1:
		var s: PackedFloat32Array = grid.corners(i, j + 1)
		var ledge: bool = absi(grid.heights[p + grid.w] - own) > RegionMap.STEP_LIMIT
		if c[3] > s[0] + 0.001 or c[2] > s[1] + 0.001:
			# We're higher: the face looks south, its left end at the west.
			_skirt(Vector3(x, 0, z + 1), Vector3(x + 1, 0, z + 1), c[3], c[2], s[1], s[0], shade, surface, faces, ledge)
		elif s[0] > c[3] + 0.001 or s[1] > c[2] + 0.001:
			_skirt(Vector3(x + 1, 0, z + 1), Vector3(x, 0, z + 1), s[1], s[0], c[3], c[2], shade, surface, faces, ledge)


## A pixel of a tile the kit fills: invisible walls toward walkable neighbours, as tall
## as a wall.
func _filled(grid: ChunkGrid, p: int, x: float, z: float, faces: PackedVector3Array) -> void:
	var w: int = grid.w
	var top: int = grid.tops[p]
	for side: int in 4:
		var n: int = p + [1, -1, -w, w][side]
		if grid.walk[n] != 1:
			continue
		var left: Vector2 = [Vector2(x + 1, z + 1), Vector2(x, z), Vector2(x + 1, z), Vector2(x, z + 1)][side]
		var right: Vector2 = [Vector2(x + 1, z), Vector2(x, z + 1), Vector2(x, z), Vector2(x + 1, z + 1)][side]
		var c: PackedFloat32Array = grid.corners(n % w, n / w)
		var under_left: int = [3, 1, 2, 0][side]
		var under_right: int = [0, 2, 3, 1][side]
		_skirt(Vector3(left.x, 0, left.y), Vector3(right.x, 0, right.y), top, top, c[under_right], c[under_left], Color.WHITE, null, faces, true)


## Curtains hanging from a canopy roof pixel's edges, down to its floor where the roof
## ends and to a lower neighbouring roof, so no gap shows between them. `roofed` is 0
## where there's roof.
func _roof_edges(grid: ChunkGrid, p: int, roofed: PackedByteArray, roof_tops: PackedInt32Array, color: Color, surface: Surface) -> void:
	var w: int = grid.w
	var x: float = grid.ox + p % w
	var z: float = grid.oy + p / w
	var top: float = roof_tops[p] * RoomDef.HEIGHT_STEP
	var floor_at: float = grid.heights[p] * RoomDef.HEIGHT_STEP
	for side: int in 4:
		var n: int = p + [1, -1, -w, w][side]
		var bottom: float = floor_at
		if roofed[n] == 0:
			if roof_tops[n] >= roof_tops[p]:
				continue
			bottom = roof_tops[n] * RoomDef.HEIGHT_STEP
		var left: Vector2 = [Vector2(x + 1, z + 1), Vector2(x, z), Vector2(x + 1, z), Vector2(x, z + 1)][side]
		var right: Vector2 = [Vector2(x + 1, z), Vector2(x, z + 1), Vector2(x, z), Vector2(x + 1, z + 1)][side]
		_skirt(Vector3(left.x, 0, left.y), Vector3(right.x, 0, right.y), top, top, bottom, bottom, color, surface, PackedVector3Array(), false)


## One MultiMesh per feature variant the chunk holds.
func _add_features(dressing: ChunkDressing, holder: Node3D) -> void:
	var groups: Dictionary[String, Array] = {}
	for placement: ChunkDressing.Placement in dressing.placements:
		var key: String = "%s/%d" % [placement.feature, placement.variant]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(placement)
	var keys: Array[String] = groups.keys()
	keys.sort()
	for key: String in keys:
		var group: Array = groups[key]
		var first: ChunkDressing.Placement = group[0]
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = kit.variant_mesh(first.feature, first.variant, region_seed)
		multimesh.instance_count = group.size()
		for k: int in group.size():
			var placement: ChunkDressing.Placement = group[k]
			var basis: Basis = Basis(Vector3.UP, placement.yaw).scaled(Vector3.ONE * placement.scale)
			multimesh.set_instance_transform(k, Transform3D(basis, placement.position))
			multimesh.set_instance_color(k, Color(placement.shade, placement.shade, placement.shade))
		var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
		instance.name = key.replace("/", "_")
		instance.multimesh = multimesh
		instance.material_override = materials.features
		holder.add_child(instance)


## Invisible walls on the sides of floor pixel `p` that face nothing.
static func _edges(grid: ChunkGrid, p: int, x: float, z: float, faces: PackedVector3Array) -> void:
	var floor_at: float = grid.heights[p] * RoomDef.HEIGHT_STEP
	var top: float = floor_at + WALL_HEIGHT
	var bottom: float = floor_at - WALL_HEIGHT
	# [neighbour, left end, right end], each face looking back at this pixel.
	for side: Array in [[1, Vector2(x + 1, z), Vector2(x + 1, z + 1)], [-1, Vector2(x, z + 1), Vector2(x, z)], [-grid.w, Vector2(x, z), Vector2(x + 1, z)], [grid.w, Vector2(x + 1, z + 1), Vector2(x, z + 1)]]:
		if grid.codes[p + int(side[0])] != 0:
			continue
		var left: Vector2 = side[1]
		var right: Vector2 = side[2]
		_face(faces, Vector3(left.x, top, left.y), Vector3(right.x, top, right.y), Vector3(right.x, bottom, right.y), Vector3(left.x, bottom, left.y))


## A vertical face from `left` to `right` (seen from the front), tops and bottoms given
## per end; collision only when `surface` is null.
static func _skirt(left: Vector3, right: Vector3, top_left: float, top_right: float, bottom_right: float, bottom_left: float, color: Color, surface: Surface, faces: PackedVector3Array, collide: bool) -> void:
	var a: Vector3 = Vector3(left.x, top_left, left.z)
	var b: Vector3 = Vector3(right.x, top_right, right.z)
	var c: Vector3 = Vector3(right.x, bottom_right, right.z)
	var d: Vector3 = Vector3(left.x, bottom_left, left.z)
	if surface != null:
		surface.quad(a, b, c, d, color)
	if collide:
		_face(faces, a, b, c, d)


## The largest rectangle of unmerged pixels of this tile and top, starting at pixel (i, j)
## and staying inside the chunk: a wall top, canopy roof or forest floor. A top is
## `tops[p] * unit` metres.
func _wall_top(grid: ChunkGrid, i: int, j: int, merged: PackedByteArray, tops: PackedInt32Array, unit: float, color: Color, surface: Surface) -> void:
	var w: int = grid.w
	var start: int = j * w + i
	var code: int = grid.codes[start]
	var top: int = tops[start]
	var last_i: int = ChunkGrid.BORDER + grid.size.x
	var last_j: int = ChunkGrid.BORDER + grid.size.y
	var right: int = i + 1
	while right < last_i:
		var p: int = j * w + right
		if grid.codes[p] != code or tops[p] != top or merged[p] == 1:
			break
		right += 1
	var bottom: int = j + 1
	while bottom < last_j:
		var full: bool = true
		for k: int in range(i, right):
			var p: int = bottom * w + k
			if grid.codes[p] != code or tops[p] != top or merged[p] == 1:
				full = false
				break
		if not full:
			break
		bottom += 1
	for jj: int in range(j, bottom):
		for ii: int in range(i, right):
			merged[jj * w + ii] = 1
	var x0: float = grid.ox + i
	var z0: float = grid.oy + j
	var x1: float = grid.ox + right
	var z1: float = grid.oy + bottom
	var y: float = top * unit
	surface.quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), color)
