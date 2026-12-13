extends GutTest
## XP and levels (E17, Q40): data/progression.json and the rules ProgressionTable reads
## from it. The numbers checked are progression.md's placeholders; when tuning changes
## the data, these change with it.

var table: ProgressionTable


func before_all() -> void:
	var loaded: ProgressionTable.Result = ProgressionTable.load_file()
	assert_eq(loaded.errors, PackedStringArray(), "the shipped data loads")
	table = loaded.table


func test_the_xp_curve() -> void:
	assert_eq(table.xp_to_next(1), 100)
	assert_eq(table.xp_to_next(10), 10000)
	assert_eq(table.xp_to_next(100), 1000000)
	assert_eq(table.xp_to_next(1000000), 100000000000000, "no cap, and far inside 64 bits")


func test_enemy_xp_grows_slower_than_the_curve() -> void:
	assert_almost_eq(table.enemy_base_xp(1), 10.0, 0.001)
	assert_almost_eq(table.enemy_base_xp(10), 316.23, 0.01)
	assert_almost_eq(table.enemy_base_xp(100), 10000.0, 0.01)
	assert_almost_eq(table.enemy_base_xp(10, 5.0), 1581.14, 0.01, "a boss's own multiplier")
	for level: int in [1, 10, 100]:
		var kills: float = table.xp_to_next(level) / table.enemy_base_xp(level)
		assert_almost_eq(kills, 10.0 * sqrt(level), 0.01, "kills per level grow as 10 × √L")


func test_level_difference() -> void:
	var expected: Dictionary[int, float] = {5: 1.0, 0: 1.0, -1: 1.0, -2: 1.0, -3: 0.75, -4: 0.5, -5: 0.3, -6: 0.2, -7: 0.12, -8: 0.05, -40: 0.05}
	for difference: int in expected:
		assert_almost_eq(table.level_difference_multiplier(20 + difference, 20), expected[difference], 0.0001, "enemy %+d" % difference)


func test_awards() -> void:
	assert_eq(table.enemy_award(1, 1.0, 1), 20, "base 10, doubled for early builds")
	assert_eq(table.enemy_award(12, 1.0, 10), roundi(table.enemy_base_xp(12) * 2.0), "a higher enemy gives its own level's XP, no bonus")
	assert_eq(table.enemy_award(10, 1.0, 15), roundi(316.2278 * 0.3 * 2.0))
	assert_eq(table.quest_award(50, 0.25, 4), roundi((50.0 + 0.25 * 1600.0) * 2.0), "flat plus a share of the level's whole requirement")


func test_overflow_carries_over() -> void:
	var progress: ProgressionTable.Progress = table.add_xp(1, 40, 560)
	assert_eq(progress.level, 3, "100 to level 2, 400 to level 3")
	assert_eq(progress.xp, 100)
	assert_eq(progress.levels_gained, 2)
	progress = table.add_xp(3, 100, 0)
	assert_eq([progress.level, progress.xp, progress.levels_gained], [3, 100, 0])
	assert_almost_eq(table.level_fraction(3, 450), 0.5, 0.0001)


func test_points_per_level() -> void:
	var attribute: Dictionary[int, int] = {1: 0, 2: 1, 10: 9, 11: 11, 30: 49, 31: 52, 80: 199, 81: 203, 100: 279}
	for level: int in attribute:
		assert_eq(table.attribute_points_at(level), attribute[level], "attribute points by level %d" % level)
	var skill: Dictionary[int, int] = {1: 0, 10: 9, 11: 11, 30: 49, 31: 51, 80: 149, 81: 152}
	for level: int in skill:
		assert_eq(table.skill_points_at(level), skill[level], "skill points by level %d" % level)
	assert_eq(table.unspent_attribute_points(11, {Stat.MIGHT: 4, Stat.WIT: 3}), 4)
	assert_eq(table.unspent_attribute_points(2, {Stat.MIGHT: 4}), 0, "never below 0")


func test_hp_grows_with_level() -> void:
	assert_almost_eq(1000.0 * table.hp_factor(1), 1000.0, 0.001)
	assert_almost_eq(1000.0 * table.hp_factor(10), 1900.0, 0.001)
	assert_almost_eq(1000.0 * table.hp_factor(100), 10900.0, 0.001)
	assert_almost_eq(table.enemy_factor(3), 1.2, 0.0001)
	assert_true(table.refill_on_level_up)


func test_bad_data_is_reported() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProgressionTable.PATH))
	var cases: Dictionary[String, Callable] = {
		"unknown field": func(d: Dictionary) -> void: d["xp_cap"] = 99,
		"\"enemy_xp\" is required": func(d: Dictionary) -> void: d.erase("enemy_xp"),
		"xp_to_next.power": func(d: Dictionary) -> void: d["xp_to_next"]["power"] = "two",
		"\"from\" must start at 2 or more and rise": func(d: Dictionary) -> void: d["points_per_level"][1]["from"] = 2,
		"level_difference.below[]": func(d: Dictionary) -> void: d["level_difference"]["below"] = [1.5],
		"refill_on_level_up": func(d: Dictionary) -> void: d["refill_on_level_up"] = 1,
	}
	for expected: String in cases:
		var data: Dictionary = good.duplicate(true)
		cases[expected].call(data)
		var result: ProgressionTable.Result = ProgressionTable.parse(JSON.stringify(data), "progression.json")
		assert_null(result.table, expected)
		assert_string_contains(" ".join(result.errors), expected)
