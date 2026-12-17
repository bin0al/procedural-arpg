extends GutTest
## Generation modifiers (E14, Q29): parsing, canonical order, and a room tag weight
## steering LayoutGenerator end to end. Uses text rooms, so content edits don't move
## the golden hash.

## Hash of describe() for seeds 0 to 2 with lairs weighted 4x. A changed hash must be
## intentional.
const GOLDEN: String = "fa94b9c4a7aa5b12cf47dc636fb449ae525e72552e38cb4ce2fdb4afe03199b2"
const SEEDS: int = 24

var rooms: Array[RoomDef] = []
var region: RegionDef


func before_all() -> void:
	var registry: TileRegistry = TextRooms.tiles()
	rooms = [
		TextRooms.room("cross", TextRooms.CROSS, {"weight": 0.5}, registry),
		TextRooms.room("corner", TextRooms.CORNER, {}, registry),
		TextRooms.room("straight", TextRooms.STRAIGHT, {"weight": 2}, registry),
		TextRooms.room("den", TextRooms.CORNER, {"tags": ["lair"]}, registry),
		TextRooms.room("end", TextRooms.END, {"weight": 0.5, "max_count": 2}, registry),
		TextRooms.room("exit_a", TextRooms.END, {"exit": "a", "max_count": 1}, registry),
		TextRooms.room("exit_b", TextRooms.END, {"exit": "b", "max_count": 1}, registry),
	]
	var result: RegionDef.Result = RegionDef.parse("test_region", JSON.stringify({
		"format_version": 1,
		"room_set": "test",
		"size": [120, 120],
		"rooms": 14,
		"exits": [
			{"destination": "a", "side": "s", "span": [0.25, 0.75]},
			{"destination": "b", "side": "n", "span": [0.25, 0.75]},
		],
	}))
	assert_eq(result.errors, PackedStringArray())
	region = result.region


func _lair(factor: float) -> GenModifiers:
	var result: GenModifiers.Result = GenModifiers.parse([{"type": "room_tag_weight", "tag": "lair", "factor": factor}])
	assert_eq(result.errors, PackedStringArray())
	return result.modifiers


## Lair rooms placed over SEEDS layouts: as side branches only, or anywhere.
func _lairs(modifiers: GenModifiers, branches_only: bool = false) -> int:
	var count: int = 0
	for s: int in SEEDS:
		var layout: Layout = LayoutGenerator.generate(region, rooms, s, modifiers)
		assert_true(layout.ok, "seed %d: %s" % [s, layout.errors])
		for placed: Layout.Placement in layout.placements:
			if (placed.role == "branch" or not branches_only) and placed.oriented.room.tags.has("lair"):
				count += 1
	return count


func test_parse_reads_a_room_tag_weight() -> void:
	var modifiers: GenModifiers = _lair(3)
	assert_eq(modifiers.list.size(), 1)
	var weight: RoomTagWeight = modifiers.list[0] as RoomTagWeight
	assert_eq(weight.tag, "lair")
	assert_eq(weight.factor, 3.0)
	assert_eq(modifiers.to_data(), [{"type": "room_tag_weight", "tag": "lair", "factor": 3.0}])
	assert_eq(GenModifiers.parse(modifiers.to_data()).modifiers.describe(), modifiers.describe(), "to_data round-trips")


func test_parse_rejects_bad_records() -> void:
	var cases: Dictionary[String, Variant] = {
		"modifiers must be a list": {"type": "room_tag_weight"},
		"modifier 0: must be an object": ["lair"],
		"modifier 0: unknown type \"lair_weight\"": [{"type": "lair_weight"}],
		"modifier 0 (room_tag_weight): \"tag\" must be a room tag": [{"type": "room_tag_weight", "tag": "lairs", "factor": 2}],
		"modifier 0 (room_tag_weight): \"factor\" must be a number": [{"type": "room_tag_weight", "tag": "lair", "factor": -1}],
		"modifier 0 (room_tag_weight): unknown field \"facotr\"": [{"type": "room_tag_weight", "tag": "lair", "factor": 2, "facotr": 2}],
	}
	for expected: String in cases:
		var result: GenModifiers.Result = GenModifiers.parse(cases[expected])
		assert_null(result.modifiers, expected)
		assert_eq(result.errors.size(), 1, expected)
		if result.errors.size() == 1:
			assert_string_starts_with(result.errors[0], expected)


func test_from_args_reads_command_line_modifiers() -> void:
	var args: PackedStringArray = PackedStringArray(["--demo", "--modifier=room_tag_weight,tag=treasure,factor=2.5", "--modifier=room_tag_weight,tag=lair,factor=0"])
	var result: GenModifiers.Result = GenModifiers.from_args(args)
	assert_eq(result.errors, PackedStringArray())
	assert_eq(result.modifiers.to_data(), [
		{"type": "room_tag_weight", "tag": "lair", "factor": 0.0},
		{"type": "room_tag_weight", "tag": "treasure", "factor": 2.5},
	], "in canonical order")
	assert_true(GenModifiers.from_args(PackedStringArray(["--demo"])).modifiers.is_empty())
	assert_null(GenModifiers.from_args(PackedStringArray(["--modifier=room_tag_weight,tag=lair"])).modifiers, "factor is required")


func test_weights_multiply_and_untagged_rooms_keep_theirs() -> void:
	var den: RoomDef = rooms[3]
	var corner: RoomDef = rooms[1]
	var sets: Array[GenModifiers] = [_lair(3), _lair(2)]
	var both: GenModifiers = GenModifiers.combine(sets)
	assert_eq(both.room_weight(den), 6.0)
	assert_eq(both.room_weight(corner), 1.0)
	assert_eq(GenModifiers.new().room_weight(den), 1.0)


func test_combine_is_the_same_whoever_hosts() -> void:
	var treasure: GenModifiers = GenModifiers.parse([{"type": "room_tag_weight", "tag": "treasure", "factor": 1.5}]).modifiers
	var host_first: Array[GenModifiers] = [_lair(3), treasure, null]
	var guest_first: Array[GenModifiers] = [treasure, _lair(3)]
	assert_eq(GenModifiers.combine(host_first).describe(), GenModifiers.combine(guest_first).describe())


func test_no_modifiers_change_nothing() -> void:
	for s: int in 4:
		var plain: String = LayoutGenerator.generate(region, rooms, s).describe()
		assert_eq(LayoutGenerator.generate(region, rooms, s, GenModifiers.new()).describe(), plain, "seed %d: an empty set" % s)
		var lines: PackedStringArray = LayoutGenerator.generate(region, rooms, s, _lair(1)).describe().split("\n")
		lines.remove_at(1)
		assert_eq("\n".join(lines), plain, "seed %d: a factor of 1 (bar its modifiers line)" % s)


func test_a_tag_weight_makes_tagged_rooms_likelier() -> void:
	# Branches and critical paths both follow weights.
	var plain: int = _lairs(null)
	var steered: int = _lairs(_lair(8))
	assert_gt(steered, plain * 3 / 2, "lairs: %d plain, %d weighted 8x" % [plain, steered])


func test_a_zero_factor_rules_tagged_rooms_out_of_branches() -> void:
	# Critical paths only try them last, so no modifier can make a path fail.
	assert_gt(_lairs(null, true), 0, "lairs appear unweighted")
	assert_eq(_lairs(_lair(0), true), 0)


func test_layouts_record_their_modifiers() -> void:
	var modifiers: GenModifiers = _lair(4)
	var layout: Layout = LayoutGenerator.generate(region, rooms, 3, modifiers)
	assert_eq(layout.modifiers.describe(), modifiers.describe())
	assert_string_contains(layout.describe(), "modifiers " + modifiers.describe())
	assert_true(LayoutGenerator.generate(region, rooms, 3).modifiers.is_empty())


func test_golden() -> void:
	var text: String = ""
	for s: int in 3:
		text += LayoutGenerator.generate(region, rooms, s, _lair(4)).describe() + "\n"
	assert_eq(Golden.sha256_hex(text.to_utf8_buffer()), GOLDEN, text)
