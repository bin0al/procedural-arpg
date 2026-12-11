extends GutTest
## OrientedRoom: which orientations Q23 allows, and that turning and mirroring move
## pixels, connectors and markers consistently.

## Asymmetric and not square, so every orientation differs.
const ODD: Array[String] = [
	"GGgww",
	"gpgw.",
	"wwg..",
]


func test_orientations_follow_the_tags() -> void:
	var counts: Dictionary = {
		"": 8,
		"no_rotate": 4,
		"no_mirror_ew": 8,
		"no_mirror_ew no_mirror_ns": 4,
		"no_rotate no_mirror_ew": 2,
		"no_rotate no_mirror_ns": 2,
		"no_rotate no_mirror_ew no_mirror_ns": 1,
	}
	for tags: String in counts:
		var room: RoomDef = TextRooms.room("odd", ODD, {"tags": Array(tags.split(" ", false))})
		assert_eq(OrientedRoom.orientations(room).size(), counts[tags], "tags \"%s\"" % tags)
	var fixed_turns: RoomDef = TextRooms.room("odd", ODD, {"tags": ["no_rotate"]})
	assert_eq(OrientedRoom.orientations(fixed_turns), [Vector2i(0, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(2, 1)] as Array[Vector2i], "both mirrors without turns include a 180° turn")
	var only_ns: RoomDef = TextRooms.room("odd", ODD, {"tags": ["no_rotate", "no_mirror_ew"]})
	assert_eq(OrientedRoom.orientations(only_ns), [Vector2i(0, 0), Vector2i(2, 1)] as Array[Vector2i], "a north-south mirror is an east-west one turned twice")


func test_native_orientation_matches_orient_point() -> void:
	var room: RoomDef = TextRooms.room("odd", ODD)
	for orientation: Vector2i in OrientedRoom.orientations(room):
		var oriented: OrientedRoom = OrientedRoom.make(room, orientation.x, orientation.y == 1)
		var what: String = oriented.describe()
		assert_eq(oriented.size, room.size if orientation.x % 2 == 0 else Vector2i(room.size.y, room.size.x), what)
		var all_match: bool = true
		for y: int in room.size.y:
			for x: int in room.size.x:
				var to: Vector2i = OrientedRoom.orient_point(Vector2i(x, y), room.size, orientation.x, orientation.y == 1)
				if oriented.tile_at(to) != room.tile_at(Vector2i(x, y)) or oriented.is_connector(to) != room.is_connector(Vector2i(x, y)):
					all_match = false
		assert_true(all_match, "%s: every pixel lands where orient_point says" % what)


func test_spans_cover_the_inside() -> void:
	var room: RoomDef = TextRooms.room("odd", ODD)
	for orientation: Vector2i in OrientedRoom.orientations(room):
		var oriented: OrientedRoom = OrientedRoom.make(room, orientation.x, orientation.y == 1)
		var inside: int = 0
		var solid: int = 0
		for y: int in oriented.size.y:
			for x: int in oriented.size.x:
				if oriented.is_inside(Vector2i(x, y)):
					inside += 1
					if not oriented.is_connector(Vector2i(x, y)):
						solid += 1
		assert_eq(_span_total(oriented.inside_spans), inside, oriented.describe())
		assert_eq(_span_total(oriented.solid_spans), solid, oriented.describe())


func test_connectors_turn_with_the_room() -> void:
	var corner: RoomDef = TextRooms.room("corner", TextRooms.CORNER)
	assert_eq(_facings(OrientedRoom.make(corner, 0, false)), ["n", "e"])
	assert_eq(_facings(OrientedRoom.make(corner, 1, false)), ["e", "s"])
	assert_eq(_facings(OrientedRoom.make(corner, 0, true)), ["n", "w"])
	assert_eq(_facings(OrientedRoom.make(corner, 2, true)), ["s", "e"], "mirrored north-south")
	var turned: OrientedRoom = OrientedRoom.make(corner, 1, false)
	assert_eq(turned.connectors[0].key, "0,0:test.grass 0,1:test.grass 0,2:test.grass", "a north connector turned east is vertical")
	assert_eq(turned.connectors[0].bounds, Rect2i(10, 4, 1, 3))


func test_markers_move_and_chests_turn() -> void:
	var room: RoomDef = TextRooms.room("corner", TextRooms.CORNER, {"markers": [
		{"type": "chest", "at": [2, 3], "facing": "e"},
		{"type": "spawn_group", "at": [5, 5], "radius": 2},
	]})
	var turned: OrientedRoom = OrientedRoom.make(room, 1, true)
	assert_eq(turned.markers[0].at, OrientedRoom.orient_point(Vector2i(2, 3), room.size, 1, true))
	assert_eq(turned.markers[0].facing, "n", "east mirrored is west, turned is north")
	assert_eq(turned.markers[1].radius, 2)
	assert_eq(turned.markers[1].facing, "")


static func _span_total(spans: Array[PackedInt32Array]) -> int:
	var total: int = 0
	for row: PackedInt32Array in spans:
		for i: int in range(0, row.size(), 2):
			total += row[i + 1] - row[i]
	return total


static func _facings(oriented: OrientedRoom) -> Array[String]:
	var out: Array[String] = []
	for connector: OrientedRoom.Connector in oriented.connectors:
		out.append(connector.facing)
	return out


func test_angled_connectors_join_their_half_turn() -> void:
	var room: RoomDef = TextRooms.room("diagonal", TextRooms.DIAGONAL)
	var identity: OrientedRoom = OrientedRoom.make(room, 0, false)
	assert_eq(identity.connectors[0].bounds.size, Vector2i(5, 5), "one 45° blob")
	assert_eq(identity.connectors[0].facing, "n", "a tie between north and east resolves north-south")
	var half: OrientedRoom = OrientedRoom.make(room, 2, false)
	assert_eq(half.connectors[0].key, identity.connectors[0].key, "the same shape after a half turn")
	assert_eq(half.connectors[0].facing, "s", "facing the other way, so the two can join")
	for orientation: Vector2i in OrientedRoom.orientations(room):
		var a: OrientedRoom = OrientedRoom.make(room, orientation.x, orientation.y == 1)
		var b: OrientedRoom = OrientedRoom.make(room, (orientation.x + 2) % 4, orientation.y == 1)
		assert_eq(OrientedRoom.OPPOSITE[a.connectors[0].facing], b.connectors[0].facing, a.describe())
