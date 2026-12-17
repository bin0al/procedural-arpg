class_name RoomDef
extends RefCounted
## One room, loaded and validated (room format v1, docs/systems/room-format.md): which
## tile each pixel is, its connectors and its markers. Pure data; RoomLoader builds it.
## Coordinates are PNG pixels (metres): x right, y down.

const OUTSIDE: int = -1
## Metres per step of the height layer.
const HEIGHT_STEP: float = 0.25


## One 8-connected blob of connector pixels. Its key, for joining, is its shape plus
## the tile under each pixel (Q17).
class Connector:
	## In reading order (by row, then column).
	var pixels: Array[Vector2i] = []
	## The tile under each pixel, matching `pixels`.
	var tiles: PackedStringArray = PackedStringArray()
	var bounds: Rect2i = Rect2i()
	## In height-layer steps; every pixel of a connector has the same height.
	var height: int = 0


class Marker:
	## "spawn_group" or "chest".
	var type: String = ""
	var at: Vector2i = Vector2i.ZERO
	## spawn_group only.
	var radius: int = 0
	## spawn_group only: how many enemies, or 0 for the region's group size.
	var count: int = 0
	## spawn_group only: every member is this enemy (data/enemies/), or "" to roll each
	## from the region's mob pool.
	var enemy: String = ""
	## chest only: "n", "e", "s" or "w".
	var facing: String = ""


## The file name without its extension, and the folder it's in (its set).
var name: String = ""
var set_name: String = ""
var size: Vector2i = Vector2i.ZERO
## The tiles this room uses; `cells` index into it.
var tile_ids: PackedStringArray = PackedStringArray()
## Per pixel (y * width + x): an index into tile_ids, or OUTSIDE.
var cells: PackedInt32Array = PackedInt32Array()
## Per pixel: 1 where the pixel is a connector.
var connector_cells: PackedByteArray = PackedByteArray()
## Per pixel: the floor's height in steps of HEIGHT_STEP (0 outside), from the optional
## height layer. Relative: layout shifts each room so joined connectors meet level.
var heights: PackedByteArray = PackedByteArray()
var has_height_layer: bool = false
var connectors: Array[Connector] = []
var weight: float = 1.0
## The most copies in one region; 0 for no limit.
var max_count: int = 0
## A destination ID for exit rooms, else "".
var exit: String = ""
var tags: PackedStringArray = PackedStringArray()
var markers: Array[Marker] = []


## Layout may turn the room by quarter turns (Q23).
func can_rotate() -> bool:
	return not tags.has("no_rotate")


## Layout may mirror the room east-west, swapping east and west (Q23).
func can_mirror_ew() -> bool:
	return not tags.has("no_mirror_ew")


## Layout may mirror the room north-south, swapping north and south (Q23).
func can_mirror_ns() -> bool:
	return not tags.has("no_mirror_ns")


func id() -> String:
	return "%s/%s" % [set_name, name]


func has_pixel(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y


func is_inside(at: Vector2i) -> bool:
	return has_pixel(at) and cells[at.y * size.x + at.x] != OUTSIDE


## The tile at `at`, or "" outside the room.
func tile_at(at: Vector2i) -> String:
	if not is_inside(at):
		return ""
	return tile_ids[cells[at.y * size.x + at.x]]


## The floor height at `at` in steps, or 0 outside.
func height_at(at: Vector2i) -> int:
	return heights[at.y * size.x + at.x] if is_inside(at) else 0


func is_connector(at: Vector2i) -> bool:
	return has_pixel(at) and connector_cells[at.y * size.x + at.x] == 1
