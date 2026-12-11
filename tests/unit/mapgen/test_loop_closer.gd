extends GutTest
## LoopCloser (E5): which connector pairs get a corridor, how corridors are routed and
## swept, and their spawn groups. Layouts are built by hand from text rooms.

## Hash of describe() for the curved two-room layout. A changed hash must be intentional.
const GOLDEN: String = "17d1368be1491db7c6c24042c8232bfe8631b88720111ec95dcb4b6f88eb3d40"

var registry: TileRegistry
var straight: RoomDef
var blocker: RoomDef


func before_all() -> void:
	registry = TextRooms.tiles()
	straight = TextRooms.room("straight", TextRooms.STRAIGHT, {}, registry)
	# Path-tile connectors: a different strip, so never paired with grass ones.
	var rows: Array[String] = []
	for row: String in TextRooms.STRAIGHT:
		rows.append(row.replace("G", "P"))
	blocker = TextRooms.room("blocker", rows, {}, registry)


func _region(corridors: Dictionary) -> RegionDef:
	var data: Dictionary = {
		"format_version": 1, "room_set": "test", "size": [200, 140], "rooms": 2,
		"exits": [{"destination": "a", "side": "s"}],
		"corridors": {"reach": 125, "spawn_spacing": 20},
	}
	(data.corridors as Dictionary).merge(corridors, true)
	var result: RegionDef.Result = RegionDef.parse("loops", JSON.stringify(data))
	assert_eq(result.errors, PackedStringArray())
	return result.region


## Rooms as [room, turns, offset]; links as Vector4i(a, a connector, b, b connector).
func _layout(region: RegionDef, rooms: Array, links: Array[Vector4i] = []) -> Layout:
	var layout: Layout = Layout.new()
	layout.region = region
	for entry: Array in rooms:
		var placed: Layout.Placement = Layout.Placement.new()
		placed.oriented = OrientedRoom.make(entry[0], entry[1], false)
		placed.offset = entry[2]
		placed.role = "branch"
		placed.height = entry[3] if entry.size() > 3 else 0
		layout.placements.append(placed)
	for l: Vector4i in links:
		var link: Layout.Link = Layout.Link.new()
		link.a = l.x
		link.a_connector = l.y
		link.b = l.z
		link.b_connector = l.w
		layout.links.append(link)
	return layout


## Two east-west rooms on one line, 120 m apart between the facing connectors; b raised
## by `b_height` steps.
func _pair(region: RegionDef, b_offset: Vector2i = Vector2i(150, 50), extra: Array = [], b_height: int = 0) -> Layout:
	var rooms: Array = [[straight, 1, Vector2i(20, 50)], [straight, 1, b_offset, b_height]]
	rooms.append_array(extra)
	var layout: Layout = _layout(region, rooms)
	LoopCloser.close(layout, region, 11.0, Seeds.make_rng(5))
	return layout


func _assert_clean(layout: Layout) -> void:
	var seams: Dictionary[Vector2i, String] = {}
	for corridor: Layout.Corridor in layout.corridors:
		for slot: Vector2i in [Vector2i(corridor.a, corridor.a_connector), Vector2i(corridor.b, corridor.b_connector)]:
			for at: Vector2i in layout.connector_pixels(slot.x, slot.y):
				seams[at] = layout.placements[slot.x].oriented.tile_at(at - layout.placements[slot.x].offset)
	var seen: Dictionary[Vector2i, bool] = {}
	var bad: int = 0
	var matched: int = 0
	for corridor: Layout.Corridor in layout.corridors:
		for i: int in corridor.pixels.size():
			var at: Vector2i = corridor.pixels[i]
			if seen.has(at) or not Rect2i(Vector2i.ZERO, layout.region.size).has_point(at):
				bad += 1
			seen[at] = true
			if seams.has(at):
				if seams[at] == corridor.tiles[i]:
					matched += 1
				continue
			for placed: Layout.Placement in layout.placements:
				if placed.oriented.is_inside(at - placed.offset):
					bad += 1
	assert_eq(bad, 0, "corridor pixels outside the region, doubled or inside rooms")
	assert_eq(matched, seams.size(), "every seam pixel is covered by a matching tile")


func test_a_corridor_joins_the_facing_connectors() -> void:
	var layout: Layout = _pair(_region({}))
	assert_eq(layout.corridors.size(), 1, "only the facing pair is within reach")
	var corridor: Layout.Corridor = layout.corridors[0]
	assert_eq([corridor.a, corridor.a_connector, corridor.b, corridor.b_connector], [0, 0, 1, 1], "a's east to b's west")
	assert_eq(corridor.points[0], Vector2(30.5, 55.5))
	assert_eq(corridor.points[corridor.points.size() - 1], Vector2(150.5, 55.5))
	assert_eq(corridor.strip, PackedStringArray(["test.grass", "test.grass", "test.grass"]))
	assert_false(layout.open_connectors().has(Vector2i(0, 0)), "joined connectors aren't open")
	_assert_clean(layout)


func test_curved_corridors_bend_even_when_aligned() -> void:
	var corridor: Layout.Corridor = _pair(_region({"style": "curved"})).corridors[0]
	var most: float = 0.0
	for p: Vector2 in corridor.points:
		most = maxf(most, absf(p.y - 55.5))
	assert_gt(most, 1.0, "the centreline leaves the straight line")
	assert_eq(corridor.points[1].y, 55.5, "but leaves each connector straight")


func test_straight_corridors_turn_at_right_angles() -> void:
	var layout: Layout = _pair(_region({"style": "straight"}), Vector2i(150, 80))
	assert_eq(layout.corridors.size(), 1)
	var corridor: Layout.Corridor = layout.corridors[0]
	assert_gt(corridor.points.size(), 3, "it has to turn")
	for i: int in corridor.points.size() - 1:
		var d: Vector2 = corridor.points[i + 1] - corridor.points[i]
		assert_true(is_zero_approx(d.x) or is_zero_approx(d.y), "segment %d is axis-aligned: %s" % [i, d])
	_assert_clean(layout)


func test_corridors_route_around_rooms() -> void:
	for style: String in ["curved", "straight"]:
		var layout: Layout = _pair(_region({"style": style}), Vector2i(150, 50), [[blocker, 0, Vector2i(85, 45)]])
		assert_eq(layout.corridors.size(), 1, style)
		_assert_clean(layout)


func test_spawn_groups_along_corridors() -> void:
	var corridor: Layout.Corridor = _pair(_region({})).corridors[0]
	assert_eq(corridor.markers.size(), floori(corridor.length / 20.0))
	for marker: OrientedRoom.Marker in corridor.markers:
		assert_eq(marker.type, "spawn_group")
		assert_true(corridor.pixels.has(marker.at), "on the corridor: %s" % marker.at)
	assert_eq(_pair(_region({"spawn_spacing": 0})).corridors[0].markers.size(), 0, "spacing 0 means none")
	assert_eq(_pair(_region({"spawn_spacing": 500})).corridors[0].markers.size(), 0, "too short for one")


func test_pairs_need_a_detour_and_reach() -> void:
	assert_eq(_pair(_region({"reach": 100})).corridors.size(), 0, "beyond reach")
	var region: RegionDef = _region({"reach": 500})
	# Joined side by side: their outer connectors are as close on foot as in a line.
	var joined: Layout = _layout(region, [[straight, 1, Vector2i(20, 50)], [straight, 1, Vector2i(30, 50)]], [Vector4i(0, 0, 1, 1)])
	LoopCloser.close(joined, region, 11.0, Seeds.make_rng(5))
	assert_eq(joined.corridors.size(), 0, "no detour, no corridor")


func test_same_seed_same_corridor() -> void:
	var first: String = _pair(_region({})).describe()
	assert_eq(_pair(_region({})).describe(), first)
	assert_eq(Golden.sha256_hex(first.to_utf8_buffer()), GOLDEN, first)


func test_angled_connectors_get_no_corridor() -> void:
	var region: RegionDef = _region({"reach": 500})
	var diagonal: RoomDef = TextRooms.room("diagonal", TextRooms.DIAGONAL, {}, registry)
	# North-east corner of one facing the south-west corner of the other, unjoined.
	var layout: Layout = _layout(region, [[diagonal, 0, Vector2i(20, 80)], [diagonal, 2, Vector2i(90, 20)]])
	LoopCloser.close(layout, region, 11.0, Seeds.make_rng(5))
	assert_eq(layout.corridors.size(), 0, "only straight connectors get corridors")
	assert_eq(layout.open_connectors().size(), 2, "they stay open, for realization to seal")


func test_corridors_slope_between_their_ends() -> void:
	var corridor: Layout.Corridor = _pair(_region({}), Vector2i(150, 50), [], 40).corridors[0]
	assert_eq([corridor.a_height, corridor.b_height], [0, 40])
	var by_x: Dictionary[int, int] = {}
	for i: int in corridor.pixels.size():
		by_x[corridor.pixels[i].x] = maxi(by_x.get(corridor.pixels[i].x, 0), corridor.heights[i])
	assert_eq(by_x[30], 0, "level with a at its seam")
	assert_eq(by_x[150], 40, "level with b at its seam")
	var rising: bool = true
	for x: int in range(31, 151):
		rising = rising and by_x[x] >= by_x[x - 1]
	assert_true(rising, "climbs steadily")
	# 25 m over about 120 m is steeper than MAX_GRADE.
	assert_eq(_pair(_region({}), Vector2i(150, 50), [], 100).corridors.size(), 0, "too steep")
