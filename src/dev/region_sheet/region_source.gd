extends ContactSheetSource
## Contact sheet for RegionMap (E6): one realized region per seed, top-down at 1 px per
## metre. Tiles use the registry's editor colours, hill-shaded by floor height (light
## from the north-west), so slopes and ledges read; black is outside the active chunks.
## Spawn groups are pink, chests gold, arrivals white. Each enemy of the spawn plan
## (SpawnPlan, E7, with the arena's seed) is a dot in its enemy's colour.

const BACKGROUND: Color = Color(0.07, 0.08, 0.1)
const SPAWN: Color = Color(1.0, 0.3, 0.85)
const CHEST: Color = Color(1.0, 0.8, 0.2)
const ARRIVAL: Color = Color(1.0, 1.0, 1.0)
## Shading per metre of height difference across a pixel.
const RELIEF: float = 0.6

@export_file("*.json") var region_path: String = "res://data/regions/forest_test.json"

var _region: RegionDef
var _rooms: Array[RoomDef] = []
var _tiles: TileRegistry
var _last: RegionMap
var _last_seed: int = -1
var _last_layout: Layout
var _last_members: int = 0


func build_cell(seed_value: int) -> Node:
	_load()
	if _region == null:
		return _message("no region: %s" % region_path)
	_last_layout = LayoutGenerator.generate(_region, _rooms, seed_value)
	_last_seed = seed_value
	if not _last_layout.ok:
		_last = null
		return _message("\n".join(_last_layout.errors))
	_last = RegionMap.build(_last_layout, _tiles)
	var image: Image = render(_last, _tiles)
	var members: Array[SpawnPlan.Member] = SpawnPlan.plan(_last, _region, Seeds.derive(Seeds.derive_named(seed_value, "region.spawns"), 0))
	_last_members = members.size()
	for member: SpawnPlan.Member in members:
		var enemy: EnemyDef = EnemyDef.load_id(member.enemy_id)
		_dot(image, member.position, enemy.color if enemy != null else Color.MAGENTA, 1)
	return image_cell(image)


func cell_title(seed_value: int) -> String:
	if _last == null or _last_seed != seed_value:
		return "seed %d" % seed_value
	var low: int = 1 << 30
	var high: int = -(1 << 30)
	for i: int in _last.codes.size():
		if _last.codes[i] != 0:
			low = mini(low, _last.heights[i])
			high = maxi(high, _last.heights[i])
	return "seed %d: %d spawns, %d enemies, %.1f m of height" % [seed_value, _last.spawns.size(), _last_members, (high - low) * RoomDef.HEIGHT_STEP]


func sheet_title() -> String:
	return "region map: %s" % region_path.get_file().get_basename()


static func render(map: RegionMap, tiles: TileRegistry) -> Image:
	var image: Image = Image.create_empty(map.size.x, map.size.y, false, Image.FORMAT_RGBA8)
	image.fill(BACKGROUND)
	var colors: Array[Color] = [BACKGROUND]
	for id: String in map.tile_ids:
		colors.append(tiles.get_tile(id).color if tiles.has(id) else Color.MAGENTA)
	for y: int in map.size.y:
		for x: int in map.size.x:
			var at: Vector2i = Vector2i(x, y)
			var code: int = map.code_at(at)
			if code == 0:
				continue
			var here: int = map.height_at(at)
			var west: int = map.height_at(at + Vector2i.LEFT) if map.code_at(at + Vector2i.LEFT) != 0 else here
			var north: int = map.height_at(at + Vector2i.UP) if map.code_at(at + Vector2i.UP) != 0 else here
			var slope: float = ((here - west) + (here - north)) * RoomDef.HEIGHT_STEP
			var shade: float = clampf(1.0 + slope * RELIEF, 0.4, 1.5)
			var base: Color = colors[code]
			image.set_pixel(x, y, Color(base.r * shade, base.g * shade, base.b * shade))
	for spawn: RegionMap.Spawn in map.spawns:
		_dot(image, spawn.position, SPAWN)
	for chest: RegionMap.Chest in map.chests:
		_dot(image, chest.position, CHEST)
	for at: Vector3 in map.arrivals.values():
		_dot(image, at, ARRIVAL)
	return image


static func _dot(image: Image, at: Vector3, color: Color, half: int = 2) -> void:
	for dy: int in range(-half, half + 1):
		for dx: int in range(-half, half + 1):
			var p: Vector2i = Vector2i(floori(at.x) + dx, floori(at.z) + dy)
			if p.x >= 0 and p.y >= 0 and p.x < image.get_width() and p.y < image.get_height():
				image.set_pixelv(p, color)


func _load() -> void:
	if _tiles != null:
		return
	_tiles = TileRegistry.load_dir()
	for result: RoomLoader.Result in RoomLoader.load_all(_tiles):
		if result.room != null:
			_rooms.append(result.room)
	var loaded: RegionDef.Result = RegionDef.load_file(region_path)
	_region = loaded.region


func _message(text: String) -> Node:
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
