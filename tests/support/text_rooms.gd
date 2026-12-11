class_name TextRooms
extends RefCounted
## Rooms drawn as text, for tests that need rooms but not the content in content/rooms/
## (whose edits would change golden hashes). One character per pixel:
##   "." outside, "w" dense forest, "g" grass, "p" dirt path,
##   "W", "G", "P" the same tiles as connector pixels.

const TILES: String = """{
  "format_version": 1,
  "set": "test",
  "tiles": {
    "test.wall": { "name": "Wall", "walkable": "none", "blocks_sight": true, "material": "foliage" },
    "test.grass": { "name": "Grass", "walkable": "all", "blocks_sight": false, "material": "grass" },
    "test.path": { "name": "Path", "walkable": "all", "blocks_sight": false, "material": "earth" }
  }
}"""

## Character -> [colour, tile, connector].
const LEGEND: Dictionary[String, Array] = {
	"w": ["#043213", "test.wall", false],
	"g": ["#3bd46d", "test.grass", false],
	"p": ["#a59571", "test.path", false],
	"W": ["#3c00ff", "test.wall", true],
	"G": ["#00ff1e", "test.grass", true],
	"P": ["#ffb300", "test.path", true],
}

## 11 x 11 rooms: walls around grass, with a three-pixel grass connector in the middle of
## some sides. A one-pixel margin outside the walls means joined rooms share only their
## connector pixels.
## All four sides.
const CROSS: Array[String] = [
	"....GGG....",
	".wwwgggwww.",
	".wgggggggw.",
	".wgggggggw.",
	"GgggggggggG",
	"GgggggggggG",
	"GgggggggggG",
	".wgggggggw.",
	".wgggggggw.",
	".wwwgggwww.",
	"....GGG....",
]
## North and east.
const CORNER: Array[String] = [
	"....GGG....",
	".wwwgggwww.",
	".wgggggggw.",
	".wgggggggw.",
	".wggggggggG",
	".wggggggggG",
	".wggggggggG",
	".wgggggggw.",
	".wgggggggw.",
	".wwwwwwwww.",
	"...........",
]
## North and south.
const STRAIGHT: Array[String] = [
	"....GGG....",
	".wwwgggwww.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wwwgggwww.",
	"....GGG....",
]
## North only: exits and dead ends.
const END: Array[String] = [
	"....GGG....",
	".wwwgggwww.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wgggggggw.",
	".wwwwwwwww.",
	"...........",
]

## A 45° connector across the north-east corner.
const DIAGONAL: Array[String] = [
	"wwwwwwG....",
	"wggggggG...",
	"wgggggggG..",
	"wggggggggG.",
	"wgggggggggG",
	"wgggggggggw",
	"wgggggggggw",
	"wgggggggggw",
	"wgggggggggw",
	"wgggggggggw",
	"wwwwwwwwwww",
]

static func tiles() -> TileRegistry:
	var registry: TileRegistry = TileRegistry.new()
	registry.add_set(TILES, "test.json")
	return registry


## A room of set "test". `sidecar` fields (weight, max_count, exit, tags, markers) are
## merged into a default sidecar. `heights`, if given, is a height layer drawn the same
## way: a digit per pixel is its height in steps, "." is 0. Errors are pushed, which
## fails the test.
static func room(room_name: String, rows: Array[String], sidecar: Dictionary = {}, registry: TileRegistry = null, heights: Array[String] = []) -> RoomDef:
	var result: RoomLoader.Result = RoomLoader.parse(room_name, "test", png(rows), JSON.stringify(sidecar_for(sidecar)), registry if registry != null else tiles(), height_png(heights) if not heights.is_empty() else PackedByteArray())
	for error: String in result.errors:
		push_error(error)
	return result.room


static func png(rows: Array[String]) -> PackedByteArray:
	var image: Image = Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y: int in rows.size():
		for x: int in rows[y].length():
			var character: String = rows[y][x]
			if character == ".":
				image.set_pixel(x, y, Color(1.0, 0.0, 1.0, 0.0))
			else:
				image.set_pixel(x, y, Color.html(LEGEND[character][0]))
	return image.save_png_to_buffer()


static func height_png(rows: Array[String]) -> PackedByteArray:
	var image: Image = Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_L8)
	for y: int in rows.size():
		for x: int in rows[y].length():
			var level: int = 0 if rows[y][x] == "." else int(rows[y][x])
			image.set_pixel(x, y, Color8(level, level, level))
	return image.save_png_to_buffer()


## A height layer for an 11 x 11 room: `north` along the top rows, `south` along the
## bottom, a straight ramp between.
static func ramp(north: int, south: int) -> Array[String]:
	var rows: Array[String] = []
	for y: int in 11:
		var level: int = roundi(lerpf(north, south, float(y) / 10.0))
		rows.append(str(level).repeat(11))
	return rows


static func sidecar_for(changes: Dictionary) -> Dictionary:
	var palette: Dictionary = {}
	for character: String in LEGEND:
		var entry: Dictionary = {"tile": LEGEND[character][1]}
		if LEGEND[character][2]:
			entry["connector"] = true
		palette[LEGEND[character][0]] = entry
	var sidecar: Dictionary = {"format_version": 1, "palette": palette}
	sidecar.merge(changes, true)
	return sidecar
