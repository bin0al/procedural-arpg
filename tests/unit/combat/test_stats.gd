extends GutTest
## The stat model (docs/systems/stats.md, Q37): attribute points, stacking, crits and
## damage reduction layers.


func test_the_shipped_table_loads() -> void:
	var result: StatTable.Result = StatTable.load_file()
	assert_eq(result.errors, PackedStringArray())
	assert_not_null(result.table)
	for class_id: String in ["knight", "barbarian", "ranger", "scholar"]:
		var points: int = 0
		for attribute: Variant in result.table.spread_for(class_id):
			points += int(result.table.spread_for(class_id)[attribute])
		assert_eq(points, 10, "%s starts with 10 points" % class_id)


func test_a_major_point_is_three_minor_points() -> void:
	var table: StatTable = StatTable.shared()
	var might: StatSheet = table.sheet_for({Stat.MIGHT: 1})
	assert_almost_eq(might.bonus(Stat.MELEE_DAMAGE), 0.03, 0.00001)
	assert_almost_eq(might.bonus(Stat.MAX_HP), 0.01, 0.00001)


func test_points_add_within_a_stat() -> void:
	# Alacrity and Cunning both raise move speed and crit damage as minors.
	var sheet: StatSheet = StatTable.shared().sheet_for({Stat.ALACRITY: 2, Stat.CUNNING: 3})
	assert_almost_eq(sheet.bonus(Stat.MOVE_SPEED), 0.05, 0.00001)
	assert_almost_eq(sheet.bonus(Stat.CRIT_DAMAGE), 0.05, 0.00001)
	assert_almost_eq(sheet.bonus(Stat.CRIT_RATE), 0.09, 0.00001)


func test_cunning_and_finesse_lower_threat() -> void:
	var sheet: StatSheet = StatTable.shared().sheet_for({Stat.CUNNING: 2, Stat.FINESSE: 3, Stat.MIGHT: 1})
	assert_almost_eq(sheet.bonus(Stat.BASE_THREAT), -0.04, 0.00001)


func test_attribute_caps_limit_attributes_only() -> void:
	var sheet: StatSheet = StatTable.shared().sheet_for({Stat.WIT: 500})
	assert_almost_eq(sheet.bonus(Stat.SKILL_WIND_UP), 0.6, 0.00001, "attributes alone stop at 60%")
	sheet.add(Stat.SKILL_WIND_UP, 0.4)
	assert_almost_eq(sheet.wind_up_factor(), 0.0, 0.00001, "gear can take the rest")


func test_parse_reports_bad_data() -> void:
	var text: String = JSON.stringify({
		"format_version": 1,
		"attributes": {"mgt": {"major": {"melee_damge": 0.03}}, "luck": {}},
		"class_spreads": {"knight": {"mgt": 1.5}},
		"colour": 1,
	})
	var result: StatTable.Result = StatTable.parse(text, "stats.json")
	assert_null(result.table)
	var joined: String = "\n".join(result.errors)
	assert_string_contains(joined, "melee_damge is not a stat")
	assert_string_contains(joined, "luck is not an attribute")
	assert_string_contains(joined, "attribute alc is missing")
	assert_string_contains(joined, "knight.mgt must be a whole number")
	assert_string_contains(joined, "unknown field colour")


func test_penalties_stop_at_the_floor() -> void:
	var sheet: StatSheet = StatSheet.new()
	sheet.add(Stat.MOVE_SPEED, -0.5)
	sheet.add(Stat.MOVE_SPEED, -0.7)
	assert_almost_eq(sheet.multiplier(Stat.MOVE_SPEED), StatSheet.FLOOR, 0.00001)


func test_damage_bonuses_for_a_hits_tags_add() -> void:
	var sheet: StatSheet = StatSheet.new()
	sheet.add(Stat.MELEE_DAMAGE, 0.09)
	sheet.add(Stat.MAGIC_DAMAGE, 0.5)
	sheet.add(Stat.DAMAGE, 0.2)
	assert_almost_eq(sheet.damage_multiplier([DamageTag.MELEE]), 1.29, 0.00001)
	assert_almost_eq(sheet.damage_multiplier([DamageTag.RANGED]), 1.2, 0.00001)


func test_melee_attack_speed_only_speeds_melee() -> void:
	var sheet: StatSheet = StatSheet.new()
	sheet.add(Stat.ATTACK_SPEED, 0.1)
	sheet.add(Stat.MELEE_ATTACK_SPEED, 0.05)
	assert_almost_eq(sheet.attack_speed([DamageTag.MELEE]), 1.15, 0.00001)
	assert_almost_eq(sheet.attack_speed([DamageTag.RANGED]), 1.1, 0.00001)


func test_crit_rate_is_a_share_of_the_base() -> void:
	# A dagger with a 20% base and +50% crit rate crits 30% of the time (stats.md).
	var sheet: StatSheet = StatSheet.new()
	sheet.add(Stat.CRIT_RATE, 0.5)
	assert_almost_eq(sheet.crit_chance(0.2), 0.3, 0.00001)
	assert_almost_eq(sheet.crit_chance(0.0), 0.0, 0.00001, "a spell with no base never crits")


func test_crit_tiers() -> void:
	assert_eq(DamageRules.crit_tier(0.3, 0.29), 1)
	assert_eq(DamageRules.crit_tier(0.3, 0.31), 0)
	assert_eq(DamageRules.crit_tier(0.0, 0.0), 0)
	assert_eq(DamageRules.crit_tier(1.0, 0.99), 1, "100% always crits, never supercrits")
	assert_eq(DamageRules.crit_tier(1.3, 0.2), 2, "the excess is the supercrit chance")
	assert_eq(DamageRules.crit_tier(1.3, 0.5), 1)
	assert_eq(DamageRules.crit_tier(2.1, 0.05), 3, "past 200% a third tier starts")


func test_crit_damage_applies_again_per_tier() -> void:
	var sheet: StatSheet = StatSheet.new()
	assert_almost_eq(sheet.crit_damage(), 0.5, 0.00001)
	assert_almost_eq(DamageRules.crit_multiplier(0, 0.5), 1.0, 0.00001)
	assert_almost_eq(DamageRules.crit_multiplier(1, 0.5), 1.5, 0.00001)
	assert_almost_eq(DamageRules.crit_multiplier(2, 0.5), 2.25, 0.00001)


func test_reduction_layers_multiply() -> void:
	var tags: Array[StringName] = [DamageTag.MELEE]
	var layers: Array[ReductionLayer] = [ReductionLayer.new(0.2), ReductionLayer.new(0.1)]
	assert_almost_eq(DamageRules.reduce(100.0, layers, tags), 72.0, 0.0001)
	# 40% armour and a 50% block take 70% off (stats.md).
	var blocked: Array[ReductionLayer] = [ReductionLayer.new(0.4), ReductionLayer.new(0.5)]
	assert_almost_eq(DamageRules.reduce(100.0, blocked, tags), 30.0, 0.0001)
	var parried: Array[ReductionLayer] = [ReductionLayer.new(0.4), ReductionLayer.new(1.0)]
	assert_almost_eq(DamageRules.reduce(100.0, parried, tags), 0.0, 0.0001)


func test_tag_modifiers_live_inside_a_layer() -> void:
	var armour: ReductionLayer = ReductionLayer.new(0.4, {&"lightning": -0.1})
	assert_almost_eq(armour.against([DamageTag.MAGIC, &"lightning"]), 0.3, 0.00001)
	assert_almost_eq(armour.against([DamageTag.MELEE]), 0.4, 0.00001)
	var weak: ReductionLayer = ReductionLayer.new(0.0, {DamageTag.MAGIC: -0.25})
	assert_almost_eq(DamageRules.reduce(100.0, [weak], [DamageTag.MAGIC]), 125.0, 0.0001, "negative adds damage")
