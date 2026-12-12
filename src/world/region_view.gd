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
## - Ground details: with a kit, floor vertices carry how much of each `detail` (grass,
##   pebbles) they have in UV, blended at corners like the colours; the floor material
##   draws them. Kit `scatter` features stand on walkable floor (ChunkDressing).
## - Low tiles (RegionMap.low_codes: water) sink RegionMap.LOW_DROP below their floor.
##   Shore pixels around them are drawn on ShoreField's finer grid, their floor dipping
##   under the surface along a smooth, seeded waterline, and the surface carries on under
##   them; where the ground can't dip (a ledge, a forest) a bank drops to the surface.
##   Water tiles (registry material "water") get the water material, with UV.x marking a
##   pale rim along the line; other low tiles the floor's.
## - Palettes (Q5): every mesh and feature is split by its tile's dither palette
##   (RegionPalettes), each part drawn with that palette's materials, which mark its
##   pixels for WorldStyle.
## - Collision (Fighter.LAYER_WORLD): one-sided faces. Wall sides block; a ledge blocks
##   from below only, so it can be dropped off but not climbed. Floor that ends at
##   nothing (the region's edge) gets an invisible wall. Low tiles are fenced by
##   barriers on Fighter.LAYER_BARRIER instead, which stop fighters but not sight, aim
##   or projectiles: along the waterline across shore pixels, on the pixel edge at a
##   ledge.

const WALL_HEIGHT: float = 4.0
## Wall sides are darker than their tops.
const SIDE_SHADE: float = 0.55

var map: RegionMap
## Shared by every chunk (the occlusion fade sets their parameters).
var materials: WorldMaterials
## Null for plain blocks and editor colours.
var kit: FeatureKit
var region_seed: int = 0
## The dither palettes the region uses, and each tile code's.
var palettes: RegionPalettes
## Per tile code: its ground detail weights (x grass, y pebbles), and 1 for water.
var _details: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
var _water_codes: PackedByteArray = PackedByteArray([0])
## Every walkable floor triangle (skirts included, the forest floor not), for baking
## navigation (RegionNavigation).
var nav_source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()

## The chunk being built's surfaces, by palette number.
var _ground: Dictionary[int, Surface] = {}
var _walls: Dictionary[int, Surface] = {}
## Low tiles' surfaces and banks, kept off the navigation mesh.
var _sunken: Dictionary[int, Surface] = {}
var _water: Dictionary[int, Surface] = {}


class Surface:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()


	## Corners in clockwise order seen from the front (Godot's front face).
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
		var normal: Vector3 = (d - a).cross(b - a).normalized()
		var base: int = vertices.size()
		vertices.append_array(PackedVector3Array([a, b, c, d]))
		normals.append_array(PackedVector3Array([normal, normal, normal, normal]))
		colors.append_array(PackedColorArray([color, color, color, color]))
		uvs.append_array(PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


	## Like quad, with a colour per corner, and optionally a UV per corner.
	func blended_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, corner_colors: PackedColorArray, corner_uvs: PackedVector2Array = PackedVector2Array()) -> void:
		quad(a, b, c, d, Color.WHITE)
		var base: int = colors.size() - 4
		for k: int in 4:
			colors[base + k] = corner_colors[k]
		if not corner_uvs.is_empty():
			for k: int in 4:
				uvs[base + k] = corner_uvs[k]


	## Replaces the last quad's normals, one per corner.
	func set_last_normals(corner_normals: PackedVector3Array) -> void:
		var base: int = normals.size() - 4
		for k: int in 4:
			normals[base + k] = corner_normals[k]


	## Appends another surface's triangles.
	func append(other: Surface) -> void:
		var base: int = vertices.size()
		vertices.append_array(other.vertices)
		normals.append_array(other.normals)
		colors.append_array(other.colors)
		uvs.append_array(other.uvs)
		for index: int in other.indices:
			indices.append(base + index)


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
		arrays[Mesh.ARRAY_TEX_UV] = uvs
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
	view.palettes = RegionPalettes.build(region_map, feature_kit)
	var colors: PackedColorArray = PackedColorArray([Color.MAGENTA])
	var dresses: Array[FeatureKit.TileDress] = ChunkDressing.dresses_by_code(region_map, feature_kit)
	for code: int in range(1, dresses.size()):
		var id: String = region_map.tile_ids[code - 1]
		colors.append(dresses[code].ground if dresses[code] != null else (tiles.get_tile(id).color if tiles.has(id) else Color.MAGENTA))
		var detail: String = dresses[code].detail if dresses[code] != null else ""
		view._details.append(Vector2(1.0 if detail == "grass" else 0.0, 1.0 if detail == "pebbles" else 0.0))
		view._water_codes.append(1 if region_map.is_low_code(code) and tiles.has(id) and tiles.get_tile(id).material == "water" else 0)
	for cy: int in region_map.chunks.y:
		for cx: int in region_map.chunks.x:
			if region_map.is_active_chunk(Vector2i(cx, cy)):
				view._build_chunk(Vector2i(cx, cy), colors, dresses)
	return view


## Top of the wall standing on pixel `at`, in metres.
func wall_top(at: Vector2i) -> float:
	return roundf(map.height_at(at) * RoomDef.HEIGHT_STEP) + WALL_HEIGHT


## The surface for palette `palette` in one of the chunk's tables, made on first use.
static func _part(table: Dictionary[int, Surface], palette: int) -> Surface:
	if not table.has(palette):
		table[palette] = Surface.new()
	return table[palette]


func _build_chunk(chunk: Vector2i, colors: PackedColorArray, dresses: Array[FeatureKit.TileDress]) -> void:
	var grid: ChunkGrid = ChunkGrid.new(map, chunk)
	_ground = {}
	_walls = {}
	_sunken = {}
	_water = {}
	var by_code: PackedInt32Array = palettes.by_code
	var faces: PackedVector3Array = PackedVector3Array()
	var barriers: PackedVector3Array = PackedVector3Array()
	var merged: PackedByteArray = PackedByteArray()
	merged.resize(grid.w * grid.h)
	var w: int = grid.w
	var dressing: ChunkDressing = ChunkDressing.build(map, kit, region_seed, chunk) if kit != null else null
	if dressing != null:
		grid.blend(colors, _details)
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
				var cell: ShoreField.Cell = map.shore_cell(Vector2i(grid.ox + i, grid.oy + j))
				if cell != null:
					_shore_floor(grid, i, j, x, z, colors[code], cell, by_code[code])
					_shore_water(cell, x, z, colors[cell.code], _part(_water if _water_codes[cell.code] == 1 else _sunken, by_code[cell.code]))
					_waterline(cell, x, z, barriers)
				_floor(grid, i, j, x, z, colors[code], cell == null, faces)
				_edges(grid, p, x, z, faces)
				continue
			if grid.low[p] == 1:
				_low(grid, p, x, z, colors, dresses, barriers)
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
			var walls: Surface = _part(_walls, by_code[code])
			var shade: Color = color * SIDE_SHADE
			for side: int in 4:
				var n: int = p + [1, -1, -w, w][side]
				var next_code: int = grid.codes[n]
				if next_code == 0 or (grid.walk[n] == 0 and grid.low[n] == 0 and grid.tops[n] >= top):
					continue
				var left: Vector2 = [Vector2(x + 1, z + 1), Vector2(x, z), Vector2(x + 1, z), Vector2(x, z + 1)][side]
				var right: Vector2 = [Vector2(x + 1, z), Vector2(x, z + 1), Vector2(x, z), Vector2(x + 1, z + 1)][side]
				if grid.walk[n] == 1:
					var c: PackedFloat32Array = grid.corners(n % w, n / w)
					var under_left: int = [3, 1, 2, 0][side]
					var under_right: int = [0, 2, 3, 1][side]
					_skirt(Vector3(left.x, 0, left.y), Vector3(right.x, 0, right.y), top, top, c[under_right], c[under_left], shade, walls, faces, true)
				elif grid.low[n] == 1:
					var level: float = grid.heights[n] * RoomDef.HEIGHT_STEP - RegionMap.LOW_DROP
					_skirt(Vector3(left.x, 0, left.y), Vector3(right.x, 0, right.y), top, top, level, level, shade, walls, faces, true)
				else:
					_skirt(Vector3(left.x, 0, left.y), Vector3(right.x, 0, right.y), top, top, grid.tops[n], grid.tops[n], shade, walls, faces, false)
			if merged[p] == 0:
				_wall_top(grid, i, j, merged, grid.tops, 1.0, color, walls)
	# Navigation gets the walkable floor only: the forest floor below joins the same mesh,
	# but fighters can't stand on it.
	var walkable: PackedVector3Array = PackedVector3Array()
	for palette: int in _ground:
		walkable.append_array(_ground[palette].triangles())
	for palette: int in _sunken:
		_part(_ground, palette).append(_sunken[palette])
	var roofed: PackedByteArray = roof_merged.duplicate()
	for j: int in range(ChunkGrid.BORDER, ChunkGrid.BORDER + grid.size.y):
		for i: int in range(ChunkGrid.BORDER, ChunkGrid.BORDER + grid.size.x):
			var p: int = j * w + i
			var palette: int = by_code[grid.codes[p]]
			if roofed[p] == 0:
				_roof_edges(grid, p, roofed, roof_tops, dresses[grid.codes[p]].canopy, _part(_walls, palette))
			if roof_merged[p] == 0:
				_wall_top(grid, i, j, roof_merged, roof_tops, RoomDef.HEIGHT_STEP, dresses[grid.codes[p]].canopy, _part(_walls, palette))
			if under_merged[p] == 0:
				_wall_top(grid, i, j, under_merged, grid.heights, RoomDef.HEIGHT_STEP, dresses[grid.codes[p]].ground, _part(_ground, palette))
	var holder: Node3D = Node3D.new()
	holder.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	add_child(holder)
	if not walkable.is_empty():
		nav_source.add_faces(walkable, Transform3D.IDENTITY)
	for palette: int in range(maxi(1, palettes.names.size())):
		var group: WorldMaterials.Group = materials.group(palette)
		_add_mesh(holder, "Floor", palette, _ground.get(palette), group.floor)
		_add_mesh(holder, "Water", palette, _water.get(palette), group.water)
		_add_mesh(holder, "Walls", palette, _walls.get(palette), group.walls)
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
	if not barriers.is_empty():
		var fence: StaticBody3D = StaticBody3D.new()
		fence.name = "Barriers"
		fence.collision_layer = Fighter.LAYER_BARRIER
		fence.collision_mask = 0
		var fence_shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		fence_shape.backface_collision = false
		fence_shape.set_faces(barriers)
		var fence_collider: CollisionShape3D = CollisionShape3D.new()
		fence_collider.shape = fence_shape
		fence.add_child(fence_collider)
		holder.add_child(fence)


## A mesh of `surface` named `base` (with "_<palette>" after palette 0), if it has any.
static func _add_mesh(holder: Node3D, base: String, palette: int, surface: Surface, material: ShaderMaterial) -> void:
	if surface == null or surface.vertices.is_empty():
		return
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = base if palette == 0 else "%s_%d" % [base, palette]
	instance.mesh = surface.mesh()
	instance.material_override = material
	holder.add_child(instance)


## A chunk's codes, heights and wall tops with a border around it, and its floor corner
## heights, in local arrays: building meshes from these is much faster than asking the
## map pixel by pixel. Corners match RegionMap.corner_heights.
class ChunkGrid:
	## Wide enough that border pixels' corners see all their neighbours.
	const BORDER: int = 2

	var size: Vector2i
	var map: RegionMap
	var ox: int = 0
	var oy: int = 0
	var w: int = 0
	var h: int = 0
	var codes: PackedInt32Array = PackedInt32Array()
	var heights: PackedInt32Array = PackedInt32Array()
	var walk: PackedByteArray = PackedByteArray()
	## 1 for low tiles (RegionMap.low_codes).
	var low: PackedByteArray = PackedByteArray()
	## Wall tops in whole metres.
	var tops: PackedInt32Array = PackedInt32Array()
	## Per corner point ((w + 1) per row; point (i, j) is pixel (i, j)'s top-left): the
	## average floor height in metres, and 1 if every pixel around it is within
	## STEP_LIMIT of the others, so all of them share that average.
	var average: PackedFloat32Array = PackedFloat32Array()
	var even: PackedByteArray = PackedByteArray()


	func _init(region_map: RegionMap, chunk: Vector2i) -> void:
		map = region_map
		var origin: Vector2i = chunk * RegionMap.CHUNK
		size = Vector2i(mini(map.size.x, origin.x + RegionMap.CHUNK), mini(map.size.y, origin.y + RegionMap.CHUNK)) - origin
		ox = origin.x - BORDER
		oy = origin.y - BORDER
		w = size.x + 2 * BORDER
		h = size.y + 2 * BORDER
		codes.resize(w * h)
		heights.resize(w * h)
		walk.resize(w * h)
		low.resize(w * h)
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
				low[p] = 1 if map.is_low_code(codes[p]) else 0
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


	## Per corner point, the average colour and ground detail weights of the realized
	## pixels around it (blend). Low tiles don't count, so water never tints its banks.
	var corner_colors: PackedColorArray = PackedColorArray()
	var corner_details: PackedVector2Array = PackedVector2Array()


	## Fills corner_colors and corner_details from a colour and detail weights per tile
	## code.
	func blend(colors: PackedColorArray, details: PackedVector2Array) -> void:
		corner_colors.resize((w + 1) * (h + 1))
		corner_details.resize((w + 1) * (h + 1))
		for j: int in range(1, h):
			for i: int in range(1, w):
				var total: Color = Color(0, 0, 0, 0)
				var detail: Vector2 = Vector2.ZERO
				var count: int = 0
				var p: int = (j - 1) * w + i - 1
				for k: int in 4:
					var code: int = codes[p]
					if code != 0 and low[p] == 0:
						total += colors[code]
						detail += details[code]
						count += 1
					p += 1 if k != 1 else w - 1
				if count > 0:
					corner_colors[j * (w + 1) + i] = total / count
					corner_details[j * (w + 1) + i] = detail / count


	## Pixel (i, j)'s blended corner colours, in corners() order.
	func colors_at(i: int, j: int) -> PackedColorArray:
		var c: int = j * (w + 1) + i
		return PackedColorArray([corner_colors[c], corner_colors[c + 1], corner_colors[c + w + 2], corner_colors[c + w + 1]])


	## Pixel (i, j)'s blended corner detail weights, in corners() order.
	func details_at(i: int, j: int) -> PackedVector2Array:
		var c: int = j * (w + 1) + i
		return PackedVector2Array([corner_details[c], corner_details[c + 1], corner_details[c + w + 2], corner_details[c + w + 1]])


	## Pixel (i, j)'s corner heights: [top-left, top-right, bottom-right, bottom-left],
	## like RegionMap.corner_heights (shore pixels from their ShoreField grid).
	func corners(i: int, j: int) -> PackedFloat32Array:
		if walk[j * w + i] == 1 and map.shore_cell(Vector2i(ox + i, oy + j)) != null:
			return map.corner_heights(Vector2i(ox + i, oy + j))
		var out: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		var own: int = heights[j * w + i]
		var k: int = 0
		for corner: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
			var c: int = corner.y * (w + 1) + corner.x
			var around: Array[int] = [(corner.y - 1) * w + corner.x - 1, (corner.y - 1) * w + corner.x, corner.y * w + corner.x - 1, corner.y * w + corner.x]
			if even[c] == 1:
				out[k] = average[c]
			else:
				var total: int = 0
				var count: int = 0
				for p: int in around:
					if codes[p] != 0 and absi(heights[p] - own) <= RegionMap.STEP_LIMIT:
						total += heights[p]
						count += 1
				out[k] = float(total) / maxi(1, count) * RoomDef.HEIGHT_STEP
			k += 1
		return out


## A walkable pixel's quad (if `quad`: shore pixels draw their own), and skirts (with
## ledge collision) toward its east and south neighbours where their floors don't meet.
func _floor(grid: ChunkGrid, i: int, j: int, x: float, z: float, color: Color, quad: bool, faces: PackedVector3Array) -> void:
	var c: PackedFloat32Array = grid.corners(i, j)
	var p: int = j * grid.w + i
	var surface: Surface = _part(_ground, palettes.by_code[grid.codes[p]])
	if quad and grid.corner_colors.is_empty():
		surface.quad(Vector3(x, c[0], z), Vector3(x + 1, c[1], z), Vector3(x + 1, c[2], z + 1), Vector3(x, c[3], z + 1), color)
	elif quad:
		surface.blended_quad(Vector3(x, c[0], z), Vector3(x + 1, c[1], z), Vector3(x + 1, c[2], z + 1), Vector3(x, c[3], z + 1), grid.colors_at(i, j), grid.details_at(i, j))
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


## A shore pixel's floor on ShoreField's grid, colours and details blended across it.
## Sub-quads that reach under the water go with the sunken floor, off the navigation mesh.
func _shore_floor(grid: ChunkGrid, i: int, j: int, x: float, z: float, color: Color, cell: ShoreField.Cell, palette: int) -> void:
	var blended: bool = not grid.corner_colors.is_empty()
	var corner_colors: PackedColorArray = grid.colors_at(i, j) if blended else PackedColorArray([color, color, color, color])
	var corner_details: PackedVector2Array = grid.details_at(i, j) if blended else PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var sub: int = ShoreField.SUB
	for b: int in sub:
		for a: int in sub:
			var points: Array[Vector2i] = [Vector2i(a, b), Vector2i(a + 1, b), Vector2i(a + 1, b + 1), Vector2i(a, b + 1)]
			var vertices: PackedVector3Array = PackedVector3Array()
			var quad_colors: PackedColorArray = PackedColorArray()
			var quad_details: PackedVector2Array = PackedVector2Array()
			var wet: bool = false
			for point: Vector2i in points:
				var u: float = float(point.x) / sub
				var v: float = float(point.y) / sub
				vertices.append(Vector3(x + u, cell.heights[cell.at(point.x, point.y)], z + v))
				quad_colors.append(corner_colors[0].lerp(corner_colors[1], u).lerp(corner_colors[3].lerp(corner_colors[2], u), v))
				quad_details.append(corner_details[0].lerp(corner_details[1], u).lerp(corner_details[3].lerp(corner_details[2], u), v))
				wet = wet or cell.g[cell.at(point.x, point.y)] <= 0.0
			var target: Surface = _part(_sunken if wet else _ground, palette)
			target.blended_quad(vertices[0], vertices[1], vertices[2], vertices[3], quad_colors, quad_details)
			target.set_last_normals(_cell_normals(cell, points))


## The water under a shore pixel, on its grid, wherever it reaches the line, with the
## pale rim (UV.x) along it.
static func _shore_water(cell: ShoreField.Cell, x: float, z: float, tint: Color, surface: Surface) -> void:
	var sub: int = ShoreField.SUB
	var tints: PackedColorArray = PackedColorArray([tint, tint, tint, tint])
	for b: int in sub:
		for a: int in sub:
			var points: Array[Vector2i] = [Vector2i(a, b), Vector2i(a + 1, b), Vector2i(a + 1, b + 1), Vector2i(a, b + 1)]
			var lowest: float = INF
			var rims: PackedVector2Array = PackedVector2Array()
			var vertices: PackedVector3Array = PackedVector3Array()
			for point: Vector2i in points:
				var g: float = cell.g[cell.at(point.x, point.y)]
				lowest = minf(lowest, g)
				rims.append(Vector2(ShoreField.rim(g), 0.0))
				vertices.append(Vector3(x + float(point.x) / sub, cell.level, z + float(point.y) / sub))
			if lowest < 0.05:
				surface.blended_quad(vertices[0], vertices[1], vertices[2], vertices[3], tints, rims)


## The land the line rounds into a low shore pixel (and the floor just under the water
## beside it), coloured and dithered like the land next to it. Off the navigation mesh.
func _wet_floor(grid: ChunkGrid, p: int, x: float, z: float, cell: ShoreField.Cell, colors: PackedColorArray) -> void:
	var w: int = grid.w
	var land_code: int = 0
	for n: int in [p - w, p + 1, p + w, p - 1, p - w - 1, p - w + 1, p + w - 1, p + w + 1]:
		if grid.walk[n] == 1:
			land_code = grid.codes[n]
			break
	if land_code == 0:
		return
	# Corners touching no land have no blended colour: take the others'.
	var corner_colors: PackedColorArray = PackedColorArray([colors[land_code], colors[land_code], colors[land_code], colors[land_code]])
	if not grid.corner_colors.is_empty():
		var blended: PackedColorArray = grid.colors_at(p % w, p / w)
		var total: Color = Color(0, 0, 0, 0)
		var count: int = 0
		for color: Color in blended:
			if color.a > 0.0:
				total += color
				count += 1
		if count > 0:
			for k: int in 4:
				corner_colors[k] = blended[k] if blended[k].a > 0.0 else total / count
	var surface: Surface = _part(_sunken, palettes.by_code[land_code])
	var sub: int = ShoreField.SUB
	for b: int in sub:
		for a: int in sub:
			var points: Array[Vector2i] = [Vector2i(a, b), Vector2i(a + 1, b), Vector2i(a + 1, b + 1), Vector2i(a, b + 1)]
			var highest: float = -INF
			var vertices: PackedVector3Array = PackedVector3Array()
			var quad_colors: PackedColorArray = PackedColorArray()
			for point: Vector2i in points:
				var u: float = float(point.x) / sub
				var v: float = float(point.y) / sub
				highest = maxf(highest, cell.g[cell.at(point.x, point.y)])
				vertices.append(Vector3(x + u, cell.heights[cell.at(point.x, point.y)], z + v))
				quad_colors.append(corner_colors[0].lerp(corner_colors[1], u).lerp(corner_colors[3].lerp(corner_colors[2], u), v))
			if highest > -0.3:
				surface.blended_quad(vertices[0], vertices[1], vertices[2], vertices[3], quad_colors)
				surface.set_last_normals(_cell_normals(cell, points))


## Smooth normals at grid points of a shore cell, from its heights (one-sided at its
## edges), so banks shade smoothly instead of facet by facet.
static func _cell_normals(cell: ShoreField.Cell, points: Array[Vector2i]) -> PackedVector3Array:
	var sub: int = ShoreField.SUB
	var out: PackedVector3Array = PackedVector3Array()
	for point: Vector2i in points:
		var left: int = maxi(point.x - 1, 0)
		var right: int = mini(point.x + 1, sub)
		var up: int = maxi(point.y - 1, 0)
		var down: int = mini(point.y + 1, sub)
		var slope_x: float = (cell.heights[cell.at(right, point.y)] - cell.heights[cell.at(left, point.y)]) * sub / (right - left)
		var slope_z: float = (cell.heights[cell.at(point.x, down)] - cell.heights[cell.at(point.x, up)]) * sub / (down - up)
		out.append(Vector3(-slope_x, 1.0, -slope_z).normalized())
	return out


## Barriers along the waterline across a shore pixel (marching squares on its grid),
## facing the land.
static func _waterline(cell: ShoreField.Cell, x: float, z: float, barriers: PackedVector3Array) -> void:
	var sub: int = ShoreField.SUB
	var bottom: float = cell.level - 1.0
	var top: float = cell.level + WALL_HEIGHT + 1.0
	for b: int in sub:
		for a: int in sub:
			var points: Array[Vector2i] = [Vector2i(a, b), Vector2i(a + 1, b), Vector2i(a + 1, b + 1), Vector2i(a, b + 1)]
			var g: PackedFloat32Array = PackedFloat32Array()
			for point: Vector2i in points:
				g.append(cell.g[cell.at(point.x, point.y)])
			# Where each side (top, right, bottom, left) crosses the line, in the pixel.
			var crossings: PackedVector2Array = PackedVector2Array()
			for side: int in 4:
				var next: int = (side + 1) % 4
				if (g[side] > 0.0) != (g[next] > 0.0):
					var t: float = g[side] / (g[side] - g[next])
					crossings.append(Vector2(points[side]).lerp(Vector2(points[next]), t) / sub)
			var segments: Array[PackedVector2Array] = []
			if crossings.size() == 2:
				segments.append(PackedVector2Array([crossings[0], crossings[1]]))
			elif crossings.size() == 4:
				# A saddle: the middle decides which corners the line cuts off.
				if ((g[0] + g[1] + g[2] + g[3]) > 0.0) == (g[0] > 0.0):
					segments.append_array([PackedVector2Array([crossings[0], crossings[1]]), PackedVector2Array([crossings[2], crossings[3]])])
				else:
					segments.append_array([PackedVector2Array([crossings[3], crossings[0]]), PackedVector2Array([crossings[1], crossings[2]])])
			for segment: PackedVector2Array in segments:
				var from: Vector2 = segment[0]
				var to: Vector2 = segment[1]
				var across: Vector2 = Vector2(from.y - to.y, to.x - from.x).normalized() * 0.01
				var middle: Vector2 = (from + to) * 0.5
				if cell.g_at(middle.x + across.x, middle.y + across.y) < cell.g_at(middle.x - across.x, middle.y - across.y):
					var swap: Vector2 = from
					from = to
					to = swap
				_face(barriers, Vector3(x + from.x, top, z + from.y), Vector3(x + to.x, top, z + to.y), Vector3(x + to.x, bottom, z + to.y), Vector3(x + from.x, bottom, z + from.y))


## A low pixel (water): its surface LOW_DROP below its floor on `surface`, a step down to
## lower low neighbours, banks (on `banks`) down from the floor around it, and barriers
## toward walkable neighbours. Walls draw their own sides down to it.
func _low(grid: ChunkGrid, p: int, x: float, z: float, colors: PackedColorArray, dresses: Array[FeatureKit.TileDress], barriers: PackedVector3Array) -> void:
	var w: int = grid.w
	var code: int = grid.codes[p]
	var surface: Surface = _part(_water if _water_codes[code] == 1 else _sunken, palettes.by_code[code])
	var level: float = grid.heights[p] * RoomDef.HEIGHT_STEP - RegionMap.LOW_DROP
	var flat: PackedColorArray = PackedColorArray([colors[code], colors[code], colors[code], colors[code]])
	var pixel: Vector2i = Vector2i(grid.ox + p % w, grid.oy + p / w)
	var cell: ShoreField.Cell = map.shore_cell(pixel)
	if cell != null:
		_shore_water(cell, x, z, colors[code], surface)
		_wet_floor(grid, p, x, z, cell, colors)
		_waterline(cell, x, z, barriers)
	else:
		# At least a metre from any land: no rim.
		surface.blended_quad(Vector3(x, level, z), Vector3(x + 1, level, z), Vector3(x + 1, level, z + 1), Vector3(x, level, z + 1), flat)
	for side: int in 4:
		var n: int = p + [1, -1, -w, w][side]
		var next_code: int = grid.codes[n]
		if next_code == 0:
			continue
		# Faces from `left` to `right` look from this pixel toward the neighbour; banks are
		# drawn the other way round, looking into the water.
		var left: Vector2 = [Vector2(x + 1, z + 1), Vector2(x, z), Vector2(x + 1, z), Vector2(x, z + 1)][side]
		var right: Vector2 = [Vector2(x + 1, z), Vector2(x, z + 1), Vector2(x, z), Vector2(x + 1, z + 1)][side]
		if grid.low[n] == 1:
			var next_level: float = grid.heights[n] * RoomDef.HEIGHT_STEP - RegionMap.LOW_DROP
			if next_level < level - 0.001:
				_skirt(Vector3(left.x, 0, left.y), Vector3(right.x, 0, right.y), level, level, next_level, next_level, colors[code] * SIDE_SHADE, surface, barriers, false)
			continue
		if grid.walk[n] == 1:
			var c: PackedFloat32Array = grid.corners(n % w, n / w)
			var under_left: int = [3, 1, 2, 0][side]
			var under_right: int = [0, 2, 3, 1][side]
			var shore: bool = absi(grid.heights[n] - grid.heights[p]) <= RegionMap.STEP_LIMIT
			# Shore pixels meet the water on their grids (ShoreField); a ledge needs a bank.
			if not shore and (c[under_left] > level + 0.001 or c[under_right] > level + 0.001):
				_skirt(Vector3(right.x, 0, right.y), Vector3(left.x, 0, left.y), maxf(c[under_right], level), maxf(c[under_left], level), level, level, colors[next_code] * SIDE_SHADE, _part(_sunken, palettes.by_code[next_code]), barriers, false)
			# Shore pixels fence the waterline (ShoreField); a ledge is fenced here.
			if not shore:
				var top: float = maxf(c[under_left], c[under_right]) + WALL_HEIGHT
				_skirt(Vector3(left.x, 0, left.y), Vector3(right.x, 0, right.y), top, top, level - 1.0, level - 1.0, Color.WHITE, null, barriers, true)
		elif dresses[next_code] != null and dresses[next_code].fills():
			var floor_at: float = grid.heights[n] * RoomDef.HEIGHT_STEP
			_skirt(Vector3(right.x, 0, right.y), Vector3(left.x, 0, left.y), floor_at, floor_at, level, level, dresses[next_code].ground * SIDE_SHADE, _part(_sunken, palettes.by_code[next_code]), barriers, false)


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
## The palette a feature draws in: its pixel's, or for shore features its land's.
func _feature_palette(placement: ChunkDressing.Placement) -> int:
	if placement.palette_pixel.x >= 0:
		return palettes.by_code[map.code_at(placement.palette_pixel)]
	return palettes.at_point(map, placement.position.x, placement.position.z)


func _add_features(dressing: ChunkDressing, holder: Node3D) -> void:
	var groups: Dictionary[String, Array] = {}
	for placement: ChunkDressing.Placement in dressing.placements:
		var palette: int = _feature_palette(placement)
		var key: String = "%s/%d%s%s" % [placement.feature, placement.variant, "/s" if placement.scatter else "", "/p%d" % palette if palette != 0 else ""]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(placement)
	var keys: Array[String] = groups.keys()
	keys.sort()
	for key: String in keys:
		var group: Array = groups[key]
		var first: ChunkDressing.Placement = group[0]
		var plant: bool = kit.features[first.feature].is_plant()
		var group_materials: WorldMaterials.Group = materials.group(_feature_palette(first))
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
		instance.material_override = group_materials.plants if plant else group_materials.features
		if plant or first.scatter:
			# Small things: their shadows would cost more than they show.
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if plant:
			# The plants material moves vertices sideways: keep swaying plants at the
			# chunk's edge from being culled.
			instance.extra_cull_margin = 1.0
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
