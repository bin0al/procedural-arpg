class_name MapImage
extends RefCounted
## The region map's picture data (the map, src/ui/map_overlay.gd): the map's tile codes
## as a one-channel image, and which codes are walkable. The overlay's shader draws the
## walkable ground, so nothing loops over the map's pixels here. Pure.


## The tile codes, a byte per map pixel.
static func codes(map: RegionMap) -> Image:
	return Image.create_from_data(map.size.x, map.size.y, false, Image.FORMAT_L8, map.codes)


## 256 x 1, one byte per tile code: 255 where walkable, 0 where not (void included).
static func walkable(map: RegionMap) -> Image:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(256)
	for code: int in range(1, mini(map.walkable_codes.size(), 256)):
		bytes[code] = 255 if map.walkable_codes[code] == 1 else 0
	return Image.create_from_data(256, 1, false, Image.FORMAT_L8, bytes)


## The active chunks' bounds, in map pixels: the full map is scaled to fit them on screen.
static func active_bounds(map: RegionMap) -> Rect2i:
	var low: Vector2i = map.chunks
	var high: Vector2i = Vector2i(-1, -1)
	for cy: int in map.chunks.y:
		for cx: int in map.chunks.x:
			if map.is_active_chunk(Vector2i(cx, cy)):
				low = Vector2i(mini(low.x, cx), mini(low.y, cy))
				high = Vector2i(maxi(high.x, cx), maxi(high.y, cy))
	if high.x < 0:
		return Rect2i(Vector2i.ZERO, map.size)
	var start: Vector2i = low * RegionMap.CHUNK
	var end: Vector2i = ((high + Vector2i.ONE) * RegionMap.CHUNK).min(map.size)
	return Rect2i(start, end - start)
