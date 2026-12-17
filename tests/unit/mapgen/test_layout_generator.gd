extends GutTest
## LayoutGenerator (E5): critical paths between exit zones, branches, repair, and the
## invariants every layout keeps. Uses text rooms, so content edits don't move the
## golden hash; one test runs the shipped forest set.

## Hash of describe() for seeds 0 to 2. A changed hash must be intentional.
const GOLDEN: String = "cffb92c3516ead5c642eb09f5223afab21dbd1f30b7d3297f106c82ba2eb22d1"
const SEEDS: int = 12

var rooms: Array[RoomDef] = []
var region: RegionDef


func before_all() -> void:
	var registry: TileRegistry = TextRooms.tiles()
	rooms = [
		TextRooms.room("cross", TextRooms.CROSS, {"weight": 0.5}, registry),
		TextRooms.room("corner", TextRooms.CORNER, {}, registry),
		TextRooms.room("straight", TextRooms.STRAIGHT, {"weight": 2}, registry, TextRooms.ramp(2, 0)),
		TextRooms.room("end", TextRooms.END, {"weight": 0.5, "max_count": 2}, registry),
		TextRooms.room("exit_a", TextRooms.END, {"exit": "a", "max_count": 1}, registry),
		TextRooms.room("exit_b", TextRooms.END, {"exit": "b", "max_count": 1}, registry),
	]
	region = _region({})


func _region(changes: Dictionary) -> RegionDef:
	var data: Dictionary = {
		"format_version": 1,
		"room_set": "test",
		"size": [120, 120],
		"rooms": 12,
		"exits": [
			{"destination": "a", "side": "s", "span": [0.25, 0.75]},
			{"destination": "b", "side": "n", "span": [0.25, 0.75]},
		],
	}
	data.merge(changes, true)
	var result: RegionDef.Result = RegionDef.parse("test_region", JSON.stringify(data))
	assert_eq(result.errors, PackedStringArray())
	return result.region


func test_layouts_reach_every_exit_zone() -> void:
	for s: int in SEEDS:
		var layout: Layout = LayoutGenerator.generate(region, rooms, s)
		assert_true(layout.ok, "seed %d: %s" % [s, layout.errors])
		for exit: RegionDef.Exit in region.exits:
			assert_true(layout.exits.has(exit.destination), "seed %d places the exit to %s" % [s, exit.destination])
			var placed: Layout.Placement = layout.placements[layout.exits.get(exit.destination, 0)]
			assert_true(exit.zone(region.size).encloses(placed.bounds()), "seed %d: exit %s inside its zone" % [s, exit.destination])
			assert_eq(placed.oriented.room.exit, exit.destination)


func test_the_first_exit_sits_on_its_side_and_opens_inward() -> void:
	for s: int in SEEDS:
		var layout: Layout = LayoutGenerator.generate(region, rooms, s)
		var placed: Layout.Placement = layout.placements[layout.exits["a"]]
		assert_eq(placed.bounds().end.y, region.size.y, "seed %d: flush with the south side" % s)
		assert_eq(placed.oriented.connectors[0].facing, "n", "seed %d" % s)
		assert_eq(layout.exits["a"], 0)


func test_exits_are_joined_by_a_critical_path() -> void:
	for s: int in SEEDS:
		var layout: Layout = LayoutGenerator.generate(region, rooms, s)
		var at: int = layout.exits["b"]
		var steps: int = 0
		while layout.placements[at].parent >= 0 and steps < 100:
			at = layout.placements[at].parent
			steps += 1
			if at != layout.exits["a"]:
				assert_eq(layout.placements[at].role, "path", "seed %d: rooms between the exits are path rooms" % s)
		assert_eq(at, layout.exits["a"], "seed %d: exit b's parents lead back to exit a" % s)


func test_links_join_matching_connectors() -> void:
	for s: int in SEEDS:
		var layout: Layout = LayoutGenerator.generate(region, rooms, s)
		assert_eq(layout.links.size(), layout.placements.size() - 1, "seed %d: a tree" % s)
		for link: Layout.Link in layout.links:
			var a: OrientedRoom.Connector = layout.placements[link.a].oriented.connectors[link.a_connector]
			var b: OrientedRoom.Connector = layout.placements[link.b].oriented.connectors[link.b_connector]
			assert_eq(a.key, b.key, "seed %d: same shape and tiles" % s)
			assert_eq(OrientedRoom.OPPOSITE[a.facing], b.facing, "seed %d: facing each other" % s)
			assert_eq(layout.connector_pixels(link.a, link.a_connector), layout.connector_pixels(link.b, link.b_connector), "seed %d: overlaid" % s)


func test_joined_connectors_meet_level() -> void:
	var varied: bool = false
	for s: int in SEEDS:
		var layout: Layout = LayoutGenerator.generate(region, rooms, s)
		for link: Layout.Link in layout.links:
			var a: Layout.Placement = layout.placements[link.a]
			var b: Layout.Placement = layout.placements[link.b]
			var seam: Vector2i = layout.connector_pixels(link.a, link.a_connector)[0]
			assert_eq(a.height_at(seam), b.height_at(seam), "seed %d: link %d.%d-%d.%d" % [s, link.a, link.a_connector, link.b, link.b_connector])
			varied = varied or a.height != b.height
	assert_true(varied, "ramps raise and lower rooms")


func test_rooms_overlap_only_at_seams_and_stay_in_the_region() -> void:
	for s: int in SEEDS:
		var layout: Layout = LayoutGenerator.generate(region, rooms, s)
		var seams: Dictionary[Vector2i, bool] = {}
		for link: Layout.Link in layout.links:
			for at: Vector2i in layout.connector_pixels(link.a, link.a_connector):
				seams[at] = true
		var cover: Dictionary[Vector2i, int] = {}
		var outside: int = 0
		for placed: Layout.Placement in layout.placements:
			for y: int in placed.oriented.size.y:
				for x: int in placed.oriented.size.x:
					if placed.oriented.is_inside(Vector2i(x, y)):
						var at: Vector2i = Vector2i(x, y) + placed.offset
						cover[at] = cover.get(at, 0) + 1
						if not Rect2i(Vector2i.ZERO, region.size).has_point(at):
							outside += 1
		var clashes: int = 0
		for at: Vector2i in cover:
			if cover[at] > 2 or (cover[at] == 2 and not seams.has(at)):
				clashes += 1
		for corridor: Layout.Corridor in layout.corridors:
			var ends: Dictionary[Vector2i, bool] = {}
			for at: Vector2i in layout.connector_pixels(corridor.a, corridor.a_connector) + layout.connector_pixels(corridor.b, corridor.b_connector):
				ends[at] = true
			for at: Vector2i in corridor.pixels:
				if cover.has(at) and not ends.has(at):
					clashes += 1
				cover[at] = cover.get(at, 0) + 1
		assert_eq(clashes, 0, "seed %d: pixels shared outside seams (rooms and corridors)" % s)
		assert_eq(outside, 0, "seed %d: pixels outside the region" % s)


func test_counts_and_target() -> void:
	for s: int in SEEDS:
		var layout: Layout = LayoutGenerator.generate(region, rooms, s)
		var counts: Dictionary[String, int] = {}
		for placed: Layout.Placement in layout.placements:
			counts[placed.oriented.room.name] = counts.get(placed.oriented.room.name, 0) + 1
		assert_lte(counts.get("end", 0), 2, "seed %d: max_count" % s)
		assert_eq(counts.get("exit_a", 0), 1)
		assert_eq(counts.get("exit_b", 0), 1)
		assert_gte(layout.placements.size(), region.rooms, "seed %d: branches grow to the target" % s)


func test_same_seed_same_layout() -> void:
	var first: String = LayoutGenerator.generate(region, rooms, 7).describe()
	assert_eq(LayoutGenerator.generate(region, rooms, 7).describe(), first)
	var reordered: Array[RoomDef] = rooms.duplicate()
	reordered.reverse()
	assert_eq(LayoutGenerator.generate(region, reordered, 7).describe(), first, "room order doesn't matter")
	var differ: bool = false
	for s: int in range(1, 6):
		if LayoutGenerator.generate(region, rooms, s).describe().get_slice("\n", 1) != first.get_slice("\n", 1):
			differ = true
	assert_true(differ, "other seeds give other layouts")


func test_golden() -> void:
	var text: String = ""
	for s: int in 3:
		text += LayoutGenerator.generate(region, rooms, s).describe() + "\n"
	assert_eq(Golden.sha256_hex(text.to_utf8_buffer()), GOLDEN, text)


func test_orientation_tags_are_respected() -> void:
	var registry: TileRegistry = TextRooms.tiles()
	var opens_south: Array[String] = TextRooms.END.duplicate()
	opens_south.reverse()
	var fixed: Array[String] = ["no_rotate", "no_mirror_ew", "no_mirror_ns"]
	var set_rooms: Array[RoomDef] = rooms.filter(func(room: RoomDef) -> bool: return room.exit == "")
	set_rooms.append(TextRooms.room("exit_a", TextRooms.END, {"exit": "a", "max_count": 1, "tags": fixed}, registry))
	set_rooms.append(TextRooms.room("exit_b", opens_south, {"exit": "b", "max_count": 1, "tags": fixed}, registry))
	for s: int in 4:
		var layout: Layout = LayoutGenerator.generate(region, set_rooms, s)
		assert_true(layout.ok, "seed %d: %s" % [s, layout.errors])
		for destination: String in ["a", "b"]:
			var placed: Layout.Placement = layout.placements[layout.exits.get(destination, 0)]
			assert_eq([placed.oriented.turns, placed.oriented.mirror], [0, false], "seed %d: exit %s unturned" % [s, destination])


func test_only_the_region_set_is_used() -> void:
	var other: RoomDef = TextRooms.room("cross", TextRooms.CROSS)
	other.set_name = "elsewhere"
	var mixed: Array[RoomDef] = rooms.duplicate()
	mixed.append(other)
	var layout: Layout = LayoutGenerator.generate(region, mixed, 3)
	for placed: Layout.Placement in layout.placements:
		assert_eq(placed.oriented.room.set_name, "test")


func test_failures_say_why() -> void:
	var no_exit: Array[RoomDef] = rooms.filter(func(room: RoomDef) -> bool: return room.exit != "b")
	var layout: Layout = LayoutGenerator.generate(region, no_exit, 0)
	assert_false(layout.ok)
	assert_eq(layout.errors, PackedStringArray(["no room in set \"test\" is the exit to \"b\""]))

	var shallow: RegionDef = _region({"exits": [{"destination": "a", "side": "s", "depth": 5}, {"destination": "b", "side": "n"}]})
	layout = LayoutGenerator.generate(shallow, rooms, 0)
	assert_false(layout.ok)
	assert_eq(layout.attempts, LayoutGenerator.ATTEMPTS)
	assert_eq(layout.errors, PackedStringArray(["the exit room for \"a\" doesn't fit its zone, in all %d attempts" % LayoutGenerator.ATTEMPTS]))

	var dead_ends: Array[RoomDef] = rooms.filter(func(room: RoomDef) -> bool: return room.name in ["end", "exit_a", "exit_b"])
	layout = LayoutGenerator.generate(region, dead_ends, 0)
	assert_false(layout.ok)
	assert_string_contains(layout.errors[0], "couldn't grow a path from \"a\" to \"b\"")
	assert_string_contains(layout.errors[0], "dead end")

	# Rooms enough, but a target too low to span the region.
	var far: RegionDef = _region({"size": [400, 400], "rooms": 2})
	layout = LayoutGenerator.generate(far, rooms, 0)
	assert_false(layout.ok)
	assert_eq(layout.errors, PackedStringArray(["couldn't grow a path from \"a\" to \"b\": it reached the region's room target (\"rooms\": 2) before the exit zone; raise it, add longer rooms, or make the region smaller, in all %d attempts" % LayoutGenerator.ATTEMPTS]))


## Grass rooms from exit a, path rooms to exit b, and one bridge room between them with
## weight `bridge_weight`: the forest's Meadow_Woods_Transition, in text.
func _bridged_rooms(bridge_weight: float) -> Array[RoomDef]:
	var registry: TileRegistry = TextRooms.tiles()
	var south_path: Array[String] = TextRooms.STRAIGHT.duplicate()
	south_path[10] = south_path[10].replace("GGG", "PPP")
	var both_path: Array[String] = south_path.duplicate()
	both_path[0] = both_path[0].replace("GGG", "PPP")
	var end_path: Array[String] = TextRooms.END.duplicate()
	end_path[0] = end_path[0].replace("GGG", "PPP")
	return [
		TextRooms.room("corner", TextRooms.CORNER, {}, registry),
		TextRooms.room("straight", TextRooms.STRAIGHT, {}, registry),
		TextRooms.room("bridge", south_path, {"weight": bridge_weight, "max_count": 1, "tags": ["lair"]}, registry),
		TextRooms.room("path_straight", both_path, {}, registry),
		TextRooms.room("exit_a", TextRooms.END, {"exit": "a", "max_count": 1}, registry),
		TextRooms.room("exit_b", end_path, {"exit": "b", "max_count": 1}, registry),
	]


## Where the bridge sits along each seed's critical path, 0 at exit a to 1 at exit b.
func _bridge_positions(bridge_weight: float, modifiers: GenModifiers = null) -> Array[float]:
	var tall: RegionDef = _region({"size": [60, 200], "rooms": 20})
	var positions: Array[float] = []
	for s: int in SEEDS:
		var layout: Layout = LayoutGenerator.generate(tall, _bridged_rooms(bridge_weight), s, modifiers)
		assert_true(layout.ok, "seed %d: %s" % [s, layout.errors])
		if not layout.ok:
			continue
		var path: Array[String] = []
		for placed: Layout.Placement in layout.placements:
			if placed.role == "path":
				path.append(placed.oriented.room.name)
		assert_true(path.has("bridge"), "seed %d: the bridge is on the path" % s)
		positions.append(path.find("bridge") / maxf(1.0, path.size() - 1))
	return positions


func test_weights_steer_critical_paths() -> void:
	var light: Array[float] = _bridge_positions(0.2)
	var heavy: Array[float] = _bridge_positions(5.0)
	var mean: Callable = func(values: Array[float]) -> float: return values.reduce(func(sum: float, v: float) -> float: return sum + v, 0.0) / maxf(1.0, values.size())
	assert_gt(mean.call(light), mean.call(heavy) + 0.2, "a light bridge comes later: %s vs %s" % [light, heavy])


func test_a_zero_weight_never_breaks_a_critical_path() -> void:
	var zeroed: GenModifiers = GenModifiers.parse([{"type": "room_tag_weight", "tag": "lair", "factor": 0}]).modifiers
	assert_eq(_bridge_positions(1.0, zeroed).size(), SEEDS, "the only bridge is still used")


func test_the_forest_test_region_generates() -> void:
	var tiles: TileRegistry = TileRegistry.load_dir()
	var forest: Array[RoomDef] = []
	for result: RoomLoader.Result in RoomLoader.load_all(tiles):
		if result.room != null:
			forest.append(result.room)
	var forest_test: RegionDef = RegionDef.load_file("res://data/regions/forest_test.json").region
	for s: int in 8:
		var layout: Layout = LayoutGenerator.generate(forest_test, forest, s)
		assert_true(layout.ok, "seed %d: %s" % [s, layout.errors])

