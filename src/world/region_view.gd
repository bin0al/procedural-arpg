class_name RegionView
extends Node3D
## Builds a RegionMap in 3D (E6), one floor and one wall mesh per active chunk, plus
## collision. Presentation only: it reads the map and never changes it.
##
## - Floors: a quad per walkable pixel on the map's corner heights (smooth slopes, sheer
##   ledges), with skirts where neighbouring quads don't meet. Vertex colours are the
##   tiles' editor colours until the style test (E8) picks a look.
## - Walls: non-walkable pixels stand WALL_HEIGHT metres above their floor, rounded to
##   whole metres so neighbouring tops merge into rectangles; sides face the floor and
##   lower tops.
## - Collision (Fighter.LAYER_WORLD): one-sided faces. Wall sides block; a ledge blocks
##   from below only, so it can be dropped off but not climbed. Floor that ends at
##   nothing (the region's edge) gets an invisible wall.

const WALL_HEIGHT: float = 4.0
## Wall sides are darker than their tops.
const SIDE_SHADE: float = 0.55

var map: RegionMap
## The material every wall chunk shares (the occlusion fade sets its parameters).
var wall_material: Material
var floor_material: Material
## Every floor triangle (skirts included), for baking navigation (RegionNavigation).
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


static func build(region_map: RegionMap, tiles: TileRegistry, walls: Material = null) -> RegionView:
	var view: RegionView = RegionView.new()
	view.name = "RegionView"
	view.map = region_map
	var floor_shader: StandardMaterial3D = StandardMaterial3D.new()
	floor_shader.vertex_color_use_as_albedo = true
	floor_shader.roughness = 1.0
	view.floor_material = floor_shader
	if walls == null:
		var plain: StandardMaterial3D = StandardMaterial3D.new()
		plain.vertex_color_use_as_albedo = true
		plain.roughness = 1.0
		walls = plain
	view.wall_material = walls
	var colors: PackedColorArray = PackedColorArray([Color.MAGENTA])
	for id: String in region_map.tile_ids:
		colors.append(tiles.get_tile(id).color if tiles.has(id) else Color.MAGENTA)
	for cy: int in region_map.chunks.y:
		for cx: int in region_map.chunks.x:
			if region_map.is_active_chunk(Vector2i(cx, cy)):
				view._build_chunk(Vector2i(cx, cy), colors)
	return view


## Top of the wall standing on pixel `at`, in metres.
func wall_top(at: Vector2i) -> float:
	return roundf(map.height_at(at) * RoomDef.HEIGHT_STEP) + WALL_HEIGHT


func _build_chunk(chunk: Vector2i, colors: PackedColorArray) -> void:
	var grid: ChunkGrid = ChunkGrid.new(map, chunk)
	var ground: Surface = Surface.new()
	var walls: Surface = Surface.new()
	var faces: PackedVector3Array = PackedVector3Array()
	var merged: PackedByteArray = PackedByteArray()
	merged.resize(grid.w * grid.h)
	var w: int = grid.w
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
				_wall_top(grid, i, j, merged, color, walls)
	var holder: Node3D = Node3D.new()
	holder.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	add_child(holder)
	if not ground.vertices.is_empty():
		nav_source.add_faces(ground.triangles(), Transform3D.IDENTITY)
		var floor_mesh: MeshInstance3D = MeshInstance3D.new()
		floor_mesh.name = "Floor"
		floor_mesh.mesh = ground.mesh()
		floor_mesh.material_override = floor_material
		holder.add_child(floor_mesh)
	if not walls.vertices.is_empty():
		var wall_mesh: MeshInstance3D = MeshInstance3D.new()
		wall_mesh.name = "Walls"
		wall_mesh.mesh = walls.mesh()
		wall_mesh.material_override = wall_material
		holder.add_child(wall_mesh)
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
				for p: int in [(j - 1) * w + i - 1, (j - 1) * w + i, j * w + i - 1, j * w + i]:
					if codes[p] != 0:
						total += heights[p]
						count += 1
						low = mini(low, heights[p])
						high = maxi(high, heights[p])
				var c: int = j * (w + 1) + i
				if count > 0:
					average[c] = float(total) / count * RoomDef.HEIGHT_STEP
					even[c] = 1 if high - low <= RegionMap.STEP_LIMIT else 0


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
	surface.quad(Vector3(x, c[0], z), Vector3(x + 1, c[1], z), Vector3(x + 1, c[2], z + 1), Vector3(x, c[3], z + 1), color)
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
## per end.
static func _skirt(left: Vector3, right: Vector3, top_left: float, top_right: float, bottom_right: float, bottom_left: float, color: Color, surface: Surface, faces: PackedVector3Array, collide: bool) -> void:
	var a: Vector3 = Vector3(left.x, top_left, left.z)
	var b: Vector3 = Vector3(right.x, top_right, right.z)
	var c: Vector3 = Vector3(right.x, bottom_right, right.z)
	var d: Vector3 = Vector3(left.x, bottom_left, left.z)
	surface.quad(a, b, c, d, color)
	if collide:
		_face(faces, a, b, c, d)


## The largest rectangle of unmerged wall pixels of this tile and top, starting at
## pixel (i, j) and staying inside the chunk.
func _wall_top(grid: ChunkGrid, i: int, j: int, merged: PackedByteArray, color: Color, surface: Surface) -> void:
	var w: int = grid.w
	var start: int = j * w + i
	var code: int = grid.codes[start]
	var top: int = grid.tops[start]
	var last_i: int = ChunkGrid.BORDER + grid.size.x
	var last_j: int = ChunkGrid.BORDER + grid.size.y
	var right: int = i + 1
	while right < last_i:
		var p: int = j * w + right
		if grid.codes[p] != code or grid.tops[p] != top or merged[p] == 1:
			break
		right += 1
	var bottom: int = j + 1
	while bottom < last_j:
		var full: bool = true
		for k: int in range(i, right):
			var p: int = bottom * w + k
			if grid.codes[p] != code or grid.tops[p] != top or merged[p] == 1:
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
	surface.quad(Vector3(x0, top, z0), Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x0, top, z1), color)
