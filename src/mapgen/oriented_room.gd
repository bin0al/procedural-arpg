class_name OrientedRoom
extends RefCounted
## A room in one orientation (Q23): mirrored east-west first if `mirror`, then turned
## `turns` quarter turns clockwise. Holds what layout needs in the oriented frame:
## which pixels are inside, connectors with their facing and key, markers, and per-row
## spans for quick collision tests. Matches the room editor's connectors.js, so the
## editor and layout agree on which connectors join.

const TURN: Dictionary[String, String] = {"n": "e", "e": "s", "s": "w", "w": "n"}
const MIRROR: Dictionary[String, String] = {"n": "n", "s": "s", "e": "w", "w": "e"}
const OPPOSITE: Dictionary[String, String] = {"n": "s", "s": "n", "e": "w", "w": "e"}


class Connector:
	## In reading order, oriented.
	var pixels: Array[Vector2i] = []
	var tiles: PackedStringArray = PackedStringArray()
	## "n", "e", "s" or "w": the side the connector opens to.
	var facing: String = ""
	## Shape plus tiles, as in the room editor: "x,y:tile x,y:tile ...".
	var key: String = ""
	var bounds: Rect2i = Rect2i()
	## In height steps (RoomDef.HEIGHT_STEP), relative to the room.
	var height: int = 0


class Marker:
	var type: String = ""
	var at: Vector2i = Vector2i.ZERO
	var radius: int = 0
	var count: int = 0
	var enemy: String = ""
	var facing: String = ""


var room: RoomDef
var turns: int = 0
var mirror: bool = false
var size: Vector2i = Vector2i.ZERO
## Per oriented pixel (y * width + x): an index into room.tile_ids plus 1, or 0 outside.
var codes: PackedByteArray = PackedByteArray()
## Per oriented pixel: 1 on connectors.
var connector_cells: PackedByteArray = PackedByteArray()
## Per oriented pixel: the floor height in steps, relative to the room.
var heights: PackedByteArray = PackedByteArray()
var connectors: Array[Connector] = []
var markers: Array[Marker] = []
## Per row: [start, end) pairs of inside pixels, and of inside pixels that aren't
## connectors ("solid").
var inside_spans: Array[PackedInt32Array] = []
var solid_spans: Array[PackedInt32Array] = []


## The orientations layout may use for `room` (Q23), as [turns, mirror] pairs, sorted.
## A north-south mirror is an east-west one turned twice; with turns allowed, either
## mirror gives all 8.
static func orientations(room: RoomDef) -> Array[Vector2i]:
	var flips: Array[Vector2i] = [Vector2i(0, 0)]
	if room.can_mirror_ew():
		flips.append(Vector2i(0, 1))
	if room.can_mirror_ns():
		flips.append(Vector2i(2, 1))
	if flips.size() == 3:
		flips.append(Vector2i(2, 0))
	var out: Array[Vector2i] = []
	for flip: Vector2i in flips:
		for t: int in ([0, 1, 2, 3] if room.can_rotate() else [0]):
			var orientation: Vector2i = Vector2i((flip.x + t) % 4, flip.y)
			if not out.has(orientation):
				out.append(orientation)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


## Where pixel `at` of a `source_size` room goes.
static func orient_point(at: Vector2i, source_size: Vector2i, t: int, m: bool) -> Vector2i:
	var p: Vector2i = at
	var w: int = source_size.x
	var h: int = source_size.y
	if m:
		p.x = w - 1 - p.x
	for i: int in t:
		p = Vector2i(h - 1 - p.y, p.x)
		var old_w: int = w
		w = h
		h = old_w
	return p


static func orient_facing(facing: String, t: int, m: bool) -> String:
	var f: String = MIRROR[facing] if m else facing
	for i: int in t:
		f = TURN[f]
	return f


## `source` in one orientation. Pass `masks` from source_masks() when orienting one
## room several times.
static func make(source: RoomDef, t: int, m: bool, masks: Array[PackedByteArray] = []) -> OrientedRoom:
	if masks.is_empty():
		masks = source_masks(source)
	var oriented: OrientedRoom = OrientedRoom.new()
	oriented.room = source
	oriented.turns = t
	oriented.mirror = m
	oriented.size = source.size if t % 2 == 0 else Vector2i(source.size.y, source.size.x)
	# Turned and mirrored natively, one byte mask at a time. Image's flip_x and clockwise
	# rotate_90 match orient_point (tests check it).
	var oriented_masks: Array[PackedByteArray] = []
	for mask: PackedByteArray in masks:
		var image: Image = Image.create_from_data(source.size.x, source.size.y, false, Image.FORMAT_L8, mask)
		if m:
			image.flip_x()
		oriented_masks.append(_turned(image, t).get_data())
	oriented.codes = oriented_masks[0]
	oriented.connector_cells = oriented_masks[1]
	oriented.heights = oriented_masks[4]
	for connector: RoomDef.Connector in source.connectors:
		oriented.connectors.append(oriented._orient_connector(connector))
	for marker: RoomDef.Marker in source.markers:
		var moved: Marker = Marker.new()
		moved.type = marker.type
		moved.at = orient_point(marker.at, source.size, t, m)
		moved.radius = marker.radius
		moved.count = marker.count
		moved.enemy = marker.enemy
		moved.facing = orient_facing(marker.facing, t, m) if marker.facing != "" else ""
		oriented.markers.append(moved)
	oriented.inside_spans = oriented._spans(oriented_masks[2])
	oriented.solid_spans = oriented._spans(oriented_masks[3])
	return oriented


## Every orientation of `source` that layout may use, without duplicates: a symmetric
## room keeps only the first of the orientations that look the same.
static func all_of(source: RoomDef) -> Array[OrientedRoom]:
	var masks: Array[PackedByteArray] = source_masks(source)
	var out: Array[OrientedRoom] = []
	for orientation: Vector2i in orientations(source):
		var oriented: OrientedRoom = make(source, orientation.x, orientation.y == 1, masks)
		var seen: bool = false
		for other: OrientedRoom in out:
			if other.looks_like(oriented):
				seen = true
				break
		if not seen:
			out.append(oriented)
	return out


## Same size, tiles, connectors and markers.
func looks_like(other: OrientedRoom) -> bool:
	if size != other.size or codes != other.codes or connector_cells != other.connector_cells or heights != other.heights or markers.size() != other.markers.size():
		return false
	for i: int in markers.size():
		if markers[i].at != other.markers[i].at or markers[i].facing != other.markers[i].facing:
			return false
	return true


## `image` turned `t` quarter turns clockwise. Image.rotate_90 is fast only on squares,
## so a non-square image is padded to one, turned, and cropped back.
static func _turned(image: Image, t: int) -> Image:
	if t == 0:
		return image
	var w: int = image.get_width()
	var h: int = image.get_height()
	var n: int = maxi(w, h)
	var square: Image = image
	if w != h:
		square = Image.create_empty(n, n, false, image.get_format())
		square.blit_rect(image, Rect2i(0, 0, w, h), Vector2i.ZERO)
	for i: int in t:
		square.rotate_90(CLOCKWISE)
	if w == h:
		return square
	var a: Vector2i = orient_point(Vector2i.ZERO, Vector2i(n, n), t, false)
	var b: Vector2i = orient_point(Vector2i(w - 1, h - 1), Vector2i(n, n), t, false)
	var low: Vector2i = Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var high: Vector2i = Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	return square.get_region(Rect2i(low, high - low + Vector2i.ONE))


## Byte masks of `source`, unoriented: tile codes, connectors, inside, solid (inside
## but not a connector) and heights.
static func source_masks(source: RoomDef) -> Array[PackedByteArray]:
	var count: int = source.size.x * source.size.y
	var tile_codes: PackedByteArray = PackedByteArray()
	var inside: PackedByteArray = PackedByteArray()
	var solid: PackedByteArray = PackedByteArray()
	tile_codes.resize(count)
	inside.resize(count)
	solid.resize(count)
	for i: int in count:
		var cell: int = source.cells[i]
		if cell != RoomDef.OUTSIDE:
			tile_codes[i] = cell + 1
			inside[i] = 1
			solid[i] = 1 - source.connector_cells[i]
	var heights: PackedByteArray = source.heights
	if heights.size() != count:
		heights = PackedByteArray()
		heights.resize(count)
	return [tile_codes, source.connector_cells, inside, solid, heights]


func is_inside(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y and codes[at.y * size.x + at.x] != 0


## The floor height at `at` in steps, relative to the room, or 0 outside.
func height_at(at: Vector2i) -> int:
	return heights[at.y * size.x + at.x] if is_inside(at) else 0


func is_connector(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y and connector_cells[at.y * size.x + at.x] == 1


## The tile at `at`, or "" outside.
func tile_at(at: Vector2i) -> String:
	return room.tile_ids[codes[at.y * size.x + at.x] - 1] if is_inside(at) else ""


## "Tee_ESW_1 turned 90°" and the like.
func describe() -> String:
	var parts: PackedStringArray = PackedStringArray()
	if mirror:
		parts.append("mirrored east-west")
	if turns:
		parts.append("turned %d°" % (turns * 90))
	return room.id() + (" " + ", ".join(parts) if not parts.is_empty() else "")


func _orient_connector(source: RoomDef.Connector) -> Connector:
	var connector: Connector = Connector.new()
	var order: Array[int] = []
	var moved: Array[Vector2i] = []
	for i: int in source.pixels.size():
		moved.append(orient_point(source.pixels[i], room.size, turns, mirror))
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return moved[a].y < moved[b].y or (moved[a].y == moved[b].y and moved[a].x < moved[b].x))
	var low: Vector2i = moved[order[0]]
	var high: Vector2i = moved[order[0]]
	for i: int in order:
		connector.pixels.append(moved[i])
		connector.tiles.append(source.tiles[i])
		low = Vector2i(mini(low.x, moved[i].x), mini(low.y, moved[i].y))
		high = Vector2i(maxi(high.x, moved[i].x), maxi(high.y, moved[i].y))
	connector.bounds = Rect2i(low, high - low + Vector2i.ONE)
	connector.height = source.height
	var parts: PackedStringArray = PackedStringArray()
	for i: int in connector.pixels.size():
		var p: Vector2i = connector.pixels[i] - low
		parts.append("%d,%d:%s" % [p.x, p.y, connector.tiles[i]])
	connector.key = " ".join(parts)
	# Facing: the sum of the directions in which its pixels see the outside.
	var sum: Vector2i = Vector2i.ZERO
	for p: Vector2i in connector.pixels:
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			if not is_inside(p + d):
				sum += d
	if absi(sum.y) >= absi(sum.x):
		connector.facing = "n" if sum.y < 0 else "s"
	else:
		connector.facing = "w" if sum.x < 0 else "e"
	return connector


## Per row, [start, end) pairs of the runs of 1 in `mask`.
func _spans(mask: PackedByteArray) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	for y: int in size.y:
		var row: PackedByteArray = mask.slice(y * size.x, (y + 1) * size.x)
		var runs: PackedInt32Array = PackedInt32Array()
		var x: int = row.find(1)
		while x >= 0:
			var end: int = row.find(0, x)
			if end < 0:
				end = size.x
			runs.append_array([x, end])
			x = row.find(1, end)
		out.append(runs)
	return out
