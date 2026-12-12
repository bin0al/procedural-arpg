class_name ExploredMap
extends RefCounted
## Which parts of a region this machine's players have seen, for the map's fog of war:
## unexplored parts are left off the map entirely. A grid of CELL-pixel cells, revealed
## within a radius of each player. Pure data. The campaign save keeps it per region
## (CampaignSave.RegionRecord), through encode() and decode().

## Map pixels (metres) per cell side.
const CELL: int = 4
## How far around a player the map reveals, in metres: about what the camera shows.
const RADIUS: float = 18.0

var cells: Vector2i = Vector2i.ZERO
## One byte per cell, row-major: 255 explored, 0 not.
var seen: PackedByteArray = PackedByteArray()
## Bumped whenever a cell is revealed, so views redraw only on change.
var version: int = 0


func _init(map_size: Vector2i = Vector2i.ZERO) -> void:
	cells = Vector2i(ceili(map_size.x / float(CELL)), ceili(map_size.y / float(CELL)))
	seen.resize(cells.x * cells.y)


## Reveals every cell whose centre lies within `radius` metres of `point` (world x, z).
## Returns whether anything new was revealed.
func reveal(point: Vector2, radius: float = RADIUS) -> bool:
	var changed: bool = false
	var low: Vector2i = Vector2i(floori((point.x - radius) / CELL), floori((point.y - radius) / CELL)).max(Vector2i.ZERO)
	var high: Vector2i = Vector2i(floori((point.x + radius) / CELL), floori((point.y + radius) / CELL)).min(cells - Vector2i.ONE)
	for cy: int in range(low.y, high.y + 1):
		for cx: int in range(low.x, high.x + 1):
			var centre: Vector2 = (Vector2(cx, cy) + Vector2(0.5, 0.5)) * CELL
			if centre.distance_squared_to(point) > radius * radius:
				continue
			var i: int = cy * cells.x + cx
			if seen[i] == 0:
				seen[i] = 255
				changed = true
	if changed:
		version += 1
	return changed


func is_explored(pixel: Vector2i) -> bool:
	var cell: Vector2i = pixel / CELL
	if cell.x < 0 or cell.y < 0 or cell.x >= cells.x or cell.y >= cells.y:
		return false
	return seen[cell.y * cells.x + cell.x] != 0


## The mask as a one-channel image, a pixel per cell.
func image() -> Image:
	return Image.create_from_data(cells.x, cells.y, false, Image.FORMAT_L8, seen)


## The mask, compressed and in Base64, for saves.
func encode() -> String:
	return Marshalls.raw_to_base64(seen.compress(FileAccess.COMPRESSION_DEFLATE))


## Restores a mask encode() made for a map of the same size. Returns false (and keeps
## nothing) if it doesn't fit.
func decode(text: String) -> bool:
	if text.is_empty() or text.length() % 4 != 0:
		return false
	for c: String in text:
		if not (c.is_valid_identifier() or c.is_valid_int() or c in ["+", "/", "="]):
			return false
	var packed: PackedByteArray = Marshalls.base64_to_raw(text)
	if packed.is_empty():
		return false
	var bytes: PackedByteArray = packed.decompress(seen.size(), FileAccess.COMPRESSION_DEFLATE)
	if bytes.size() != seen.size():
		return false
	seen = bytes
	version += 1
	return true
