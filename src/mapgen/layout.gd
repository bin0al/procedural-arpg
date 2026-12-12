class_name Layout
extends RefCounted
## A region's layout (E5): which rooms go where, in which orientation, and which
## connectors join. Pure data from LayoutGenerator; E6 builds the 3D scene from it.
## Coordinates are region metres, x right and y down, like room pixels.


class Placement:
	var oriented: OrientedRoom
	## Region position of the oriented room's top-left pixel.
	var offset: Vector2i = Vector2i.ZERO
	## "exit", "path" (on a critical path between exits) or "branch".
	var role: String = ""
	## The placement this one was attached to, or -1 for the first exit.
	var parent: int = -1
	## Added to the room's own heights, in height steps (RoomDef.HEIGHT_STEP), so its
	## connectors meet the rooms they join at the same level. The first exit is at 0.
	var height: int = 0


	## The floor height at a region position this placement covers, in steps.
	func height_at(at: Vector2i) -> int:
		return oriented.height_at(at - offset) + height


	func bounds() -> Rect2i:
		return Rect2i(offset, oriented.size)


## Two connectors overlaid into one seam.
class Link:
	var a: int = 0
	var a_connector: int = 0
	var b: int = 0
	var b_connector: int = 0


## A generated passage closing a loop between two open connectors (mapgen.md). It
## sweeps the first connector's strip of tiles along a centreline.
class Corridor:
	var a: int = 0
	var a_connector: int = 0
	var b: int = 0
	var b_connector: int = 0
	## Region metres, from the centre of a's connector to the centre of b's.
	var points: PackedVector2Array = PackedVector2Array()
	var length: float = 0.0
	## Tiles across, left to right walking from a to b.
	var strip: PackedStringArray = PackedStringArray()
	## Every pixel, in reading order, with its tile and floor height (in height steps).
	## The end rows overlay both connectors.
	var pixels: Array[Vector2i] = []
	var tiles: PackedStringArray = PackedStringArray()
	var heights: PackedInt32Array = PackedInt32Array()
	## The connectors' floor heights in steps, at a and at b. The floor slopes evenly
	## between them along the centreline.
	var a_height: int = 0
	var b_height: int = 0
	## Spawn groups along it, in region metres.
	var markers: Array[OrientedRoom.Marker] = []


var region: RegionDef
var seed_value: int = 0
## The modifiers it was generated with (Q29). With the seed, they rebuild it exactly, so
## saves keep them rather than recomputing them from whoever is in the session.
var modifiers: GenModifiers = GenModifiers.new()
var placements: Array[Placement] = []
var links: Array[Link] = []
var corridors: Array[Corridor] = []
## Destination -> index into placements.
var exits: Dictionary[String, int] = {}
## False if generation gave up; `errors` says why.
var ok: bool = false
## Attempts used, counting the one that worked.
var attempts: int = 0
var errors: PackedStringArray = PackedStringArray()


func is_linked(placement: int, connector: int) -> bool:
	for link: Link in links:
		if (link.a == placement and link.a_connector == connector) or (link.b == placement and link.b_connector == connector):
			return true
	for corridor: Corridor in corridors:
		if (corridor.a == placement and corridor.a_connector == connector) or (corridor.b == placement and corridor.b_connector == connector):
			return true
	return false


## Unjoined connectors as [placement, connector] pairs, in order. Realization seals them.
func open_connectors() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p: int in placements.size():
		for c: int in placements[p].oriented.connectors.size():
			if not is_linked(p, c):
				out.append(Vector2i(p, c))
	return out


## A connector's pixels in region metres.
func connector_pixels(placement: int, connector: int) -> Array[Vector2i]:
	var placed: Placement = placements[placement]
	var out: Array[Vector2i] = []
	for p: Vector2i in placed.oriented.connectors[connector].pixels:
		out.append(p + placed.offset)
	return out


## The tile at a region position: the first placement that covers it, then corridors,
## or "".
func tile_at(at: Vector2i) -> String:
	for placed: Placement in placements:
		if placed.bounds().has_point(at):
			var tile: String = placed.oriented.tile_at(at - placed.offset)
			if tile != "":
				return tile
	for corridor: Corridor in corridors:
		var i: int = corridor.pixels.find(at)
		if i >= 0:
			return corridor.tiles[i]
	return ""


## A line per placement and link, for golden hashes and for reading in test failures.
func describe() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("%s seed %d: %s after %d attempts" % [region.name if region else "?", seed_value, "ok" if ok else "failed", attempts])
	if not modifiers.is_empty():
		lines.append("modifiers " + modifiers.describe())
	for i: int in placements.size():
		var placed: Placement = placements[i]
		lines.append("%d %s t%d%s at %d,%d h%d %s from %d" % [i, placed.oriented.room.id(), placed.oriented.turns, " m" if placed.oriented.mirror else "", placed.offset.x, placed.offset.y, placed.height, placed.role, placed.parent])
	for link: Link in links:
		lines.append("link %d.%d-%d.%d" % [link.a, link.a_connector, link.b, link.b_connector])
	for corridor: Corridor in corridors:
		var at: PackedStringArray = PackedStringArray()
		for p: Vector2 in corridor.points:
			at.append("%d,%d" % [roundi(p.x), roundi(p.y)])
		lines.append("corridor %d.%d-%d.%d h%d-%d %d px, %d spawns: %s" % [corridor.a, corridor.a_connector, corridor.b, corridor.b_connector, corridor.a_height, corridor.b_height, corridor.pixels.size(), corridor.markers.size(), " ".join(at)])
	for error: String in errors:
		lines.append("error " + error)
	return "\n".join(lines)
