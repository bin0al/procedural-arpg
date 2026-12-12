extends ContactSheetSource
## Contact sheet for LayoutGenerator (E5): one region layout per seed, drawn at 1 px per
## metre. Tiles use the registry's editor colours. Room outlines show the role: gold for
## exits, white for critical paths, blue for branches. Exit zones are tinted, open
## connectors are red and joined seams yellow. Corridors use their tiles, with their spawn
## groups as pink dots. A failed layout shows its error.

const ROLE_COLORS: Dictionary[String, Color] = {
	"exit": Color(1.0, 0.78, 0.2),
	"path": Color(0.95, 0.95, 0.95),
	"branch": Color(0.35, 0.6, 1.0),
}
const BACKGROUND: Color = Color(0.07, 0.08, 0.1)
const ZONE: Color = Color(1.0, 0.78, 0.2, 0.14)
const OPEN: Color = Color(1.0, 0.15, 0.15)
const SEAM: Color = Color(1.0, 0.95, 0.2)
const SPAWN: Color = Color(1.0, 0.3, 0.85)

@export_file("*.json") var region_path: String = "res://data/regions/forest_test.json"

var _region: RegionDef
var _rooms: Array[RoomDef] = []
var _tiles: TileRegistry
var _last: Layout
## From `-- --modifier=type,key=value,...` (Q29), for comparing a steered sheet with a plain one.
var _modifiers: GenModifiers


func build_cell(seed_value: int) -> Node:
	_load()
	if _region == null:
		return _message("no region: %s" % region_path)
	if _modifiers == null:
		return _message("bad --modifier")
	_last = LayoutGenerator.generate(_region, _rooms, seed_value, _modifiers)
	if not _last.ok:
		return _message("\n".join(_last.errors))
	return image_cell(render(_last, _tiles))


func cell_title(seed_value: int) -> String:
	if _last == null or _last.seed_value != seed_value:
		return "seed %d" % seed_value
	var tagged: int = 0
	for placed: Layout.Placement in _last.placements:
		if _modifiers.room_weight(placed.oriented.room) != 1.0:
			tagged += 1
	var steered: String = "" if _modifiers.is_empty() else ", %d modified" % tagged
	return "seed %d: %d rooms, %d corridors, %d open%s%s" % [seed_value, _last.placements.size(), _last.corridors.size(), _last.open_connectors().size(), steered, "" if _last.attempts <= 1 else ", attempt %d" % _last.attempts]


func sheet_title() -> String:
	_load()
	var steered: String = "" if _modifiers == null or _modifiers.is_empty() else " " + _modifiers.describe()
	return "layout: %s%s" % [region_path.get_file().get_basename(), steered]


static func render(layout: Layout, tiles: TileRegistry) -> Image:
	var size: Vector2i = layout.region.size
	var image: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(BACKGROUND)
	for exit: RegionDef.Exit in layout.region.exits:
		var zone: Rect2i = exit.zone(size)
		for y: int in range(zone.position.y, zone.end.y):
			for x: int in range(zone.position.x, zone.end.x):
				image.set_pixel(x, y, BACKGROUND.blend(ZONE))
	for placed: Layout.Placement in layout.placements:
		var oriented: OrientedRoom = placed.oriented
		var colors: Array[Color] = []
		for id: String in oriented.room.tile_ids:
			colors.append(tiles.get_tile(id).color if tiles.has(id) else Color.MAGENTA)
		var outline: Color = ROLE_COLORS.get(placed.role, Color.WHITE)
		for y: int in oriented.size.y:
			for x: int in oriented.size.x:
				var at: Vector2i = Vector2i(x, y)
				if not oriented.is_inside(at):
					continue
				var edge: bool = not (oriented.is_inside(at + Vector2i.LEFT) and oriented.is_inside(at + Vector2i.RIGHT) and oriented.is_inside(at + Vector2i.UP) and oriented.is_inside(at + Vector2i.DOWN))
				var color: Color = outline if edge else colors[oriented.codes[y * oriented.size.x + x] - 1]
				image.set_pixelv(at + placed.offset, color)
	for corridor: Layout.Corridor in layout.corridors:
		for i: int in corridor.pixels.size():
			image.set_pixelv(corridor.pixels[i], tiles.get_tile(corridor.tiles[i]).color if tiles.has(corridor.tiles[i]) else Color.MAGENTA)
	for p: int in layout.placements.size():
		for c: int in layout.placements[p].oriented.connectors.size():
			var color: Color = SEAM if layout.is_linked(p, c) else OPEN
			for at: Vector2i in layout.connector_pixels(p, c):
				image.set_pixelv(at, color)
	for corridor: Layout.Corridor in layout.corridors:
		for marker: OrientedRoom.Marker in corridor.markers:
			for dy: int in range(-2, 3):
				for dx: int in range(-2, 3):
					var at: Vector2i = marker.at + Vector2i(dx, dy)
					if dx * dx + dy * dy <= 5 and Rect2i(Vector2i.ZERO, size).has_point(at):
						image.set_pixelv(at, SPAWN)
	return image


func _load() -> void:
	if _tiles != null:
		return
	_tiles = TileRegistry.load_dir()
	for result: RoomLoader.Result in RoomLoader.load_all(_tiles):
		if result.room != null:
			_rooms.append(result.room)
	_region = RegionDef.load_file(region_path).region
	var parsed: GenModifiers.Result = GenModifiers.from_args(OS.get_cmdline_user_args())
	_modifiers = parsed.modifiers
	if _modifiers == null:
		push_error("Modifiers: %s" % "; ".join(parsed.errors))


static func _message(text: String) -> Control:
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
