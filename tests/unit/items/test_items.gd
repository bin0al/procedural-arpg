extends GutTest
## Items, affixes, equipment, gear stats and the drop roll (E11, Q38). The drop roll's
## golden hash uses the small catalog below, so tuning data/items/ never changes it.

const RULES: String = """{
  "format_version": 1,
  "slots": ["helmet", "chest", "mainhand", "offhand", "ring"],
  "jewelry": ["ring"],
  "rarities": [
    {"id": "common", "name": "Common", "share": 0.5, "color": "#ffffff"},
    {"id": "uncommon", "name": "Uncommon", "share": 0.25, "color": "#00ff00"},
    {"id": "rare", "name": "Rare", "share": 0.25, "color": "#0000ff"},
    {"id": "mythical", "name": "Mythical", "share": 0.1, "color": "#00ffff"}
  ],
  "own_pool_share": 0.7,
  "weapon_classes": {
    "sword": {"name": "Sword", "hand": "mainhand", "damage": 20, "speed": 1.0},
    "dagger": {"name": "Dagger", "hand": "light", "damage": 10, "speed": 2.0},
    "shield": {"name": "Shield", "hand": "offhand", "damage": 0, "speed": 0}
  },
  "weapon_combinations": {"fire=1": {"name": "Fire", "effects": {"damage": 0.1}}, "fire=2": {"name": "Hellfire", "effects": {"damage": 0.3}}},
  "gear_combinations": {"rune_a+rune_b": {"effects": {"magic_damage": 0.15}}}
}"""
const ITEMS: String = """{
  "format_version": 1,
  "items": {
    "cap": {"name": "Cap", "kind": "armour", "slot": "helmet", "rarity": "common", "global": true, "resistance": 0.1, "threat": 0.05, "affix_slots": 2},
    "vest": {"name": "Vest", "kind": "armour", "slot": "chest", "rarity": "common", "resistance": 0.2, "tag_resistances": {"magic": -0.1}},
    "sword": {"name": "Sword", "kind": "weapon", "weapon_class": "sword", "rarity": "uncommon", "global": true, "damage": 30, "speed": 1.5, "crit_rate": 0.1, "tags": ["melee"], "affix_slots": 2, "level": 3},
    "dagger": {"name": "Dagger", "kind": "weapon", "weapon_class": "dagger", "rarity": "common", "damage": 10, "speed": 2.0, "tags": ["melee"]},
    "shield": {"name": "Shield", "kind": "weapon", "weapon_class": "shield", "rarity": "uncommon", "resistance": 0.1},
    "ring": {"name": "Ring", "kind": "jewelry", "slot": "ring", "rarity": "rare", "global": true, "effects": {"mgt": 2, "melee_damage": 0.1}},
    "focus_ring": {"name": "Focus", "kind": "jewelry", "slot": "ring", "rarity": "rare", "effects": {"jewelry_strength": 0.5}},
    "strong_cap": {"name": "Strong Cap", "kind": "armour", "slot": "helmet", "rarity": "rare", "effects": {"jewelry_strength": 0.5}},
    "ember": {"name": "Ember", "kind": "affix", "rarity": "common", "fits": ["weapon"], "element": "fire"},
    "rune_a": {"name": "Rune A", "kind": "affix", "rarity": "common", "effects": {"spi": 2}},
    "rune_b": {"name": "Rune B", "kind": "affix", "rarity": "common", "effects": {"arc": 2}},
    "big_rune": {"name": "Big Rune", "kind": "affix", "rarity": "common", "size": 2, "effects": {"wit": 1}}
  }
}"""
## Drop roll output for TEST_SEED over 400 kills of `_loot()`.
const GOLDEN_DROPS: String = "3caa52142ab296f052b981b2e3f0254424b73410838f6dfd262041833afe054f"
const TEST_SEED: int = 20261214

var catalog: ItemCatalog


func before_each() -> void:
	var result: ItemCatalog.Result = ItemCatalog.parse(RULES, ITEMS)
	assert_eq(result.errors, PackedStringArray())
	catalog = result.catalog


func _loot(chance: float = 0.5) -> EnemyLoot:
	var loot: EnemyLoot = EnemyLoot.new()
	loot.drop_chance = chance
	loot.gold_min = 2
	loot.gold_max = 9
	loot.rarities = PackedStringArray(["common", "uncommon", "rare"])
	loot.items = PackedStringArray(["vest", "dagger", "shield"])
	return loot


func _item(item_id: String, seed_value: int = 1) -> Item:
	return Item.make(item_id, seed_value)


# --- Data ---------------------------------------------------------------------------------

func test_the_games_items_load_and_enemies_drop_real_ones() -> void:
	var result: ItemCatalog.Result = ItemCatalog.load_files()
	assert_eq(result.errors, PackedStringArray())
	var game: ItemCatalog = result.catalog
	assert_eq(game.slots.size(), 11, "eleven gear slots (Q38)")
	assert_eq(game.jewelry_slots, [&"earrings", &"ring", &"amulet", &"trinket"] as Array[StringName])
	assert_eq(game.rarities.size(), 7, "seven rarities")
	var total: float = 0.0
	for rarity: ItemCatalog.Rarity in game.rarities:
		total += rarity.share
	assert_almost_eq(total, 1.0, 0.0001)
	var light: Array[String] = []
	for class_id: String in game.weapon_classes:
		if game.weapon_classes[class_id].hand == "light":
			light.append(class_id)
	assert_eq(light, ["dagger"] as Array[String], "light weapons are the dual-wieldable class")
	for enemy_id: String in EnemyDef.all_ids():
		var enemy: EnemyDef = EnemyDef.load_id(enemy_id)
		assert_eq(enemy.loot.check(game), PackedStringArray(), enemy_id)
		assert_gt(enemy.loot.drop_chance, 0.0, "%s drops something" % enemy_id)
	for rarity: ItemCatalog.Rarity in game.rarities:
		var any: bool = not game.global_pool(rarity.id).is_empty()
		for enemy_id: String in EnemyDef.all_ids():
			any = any or not EnemyDef.load_id(enemy_id).loot.own_pool(rarity.id, game).is_empty()
		assert_true(any, "some %s item can drop" % rarity.id)


func test_bad_item_data_is_reported() -> void:
	var cases: Dictionary[String, String] = {
		'{"name": "X", "kind": "weapon", "weapon_class": "sword", "slot": "mainhand", "rarity": "common"}': "slot follows from its class",
		'{"name": "X", "kind": "jewelry", "slot": "helmet", "rarity": "common"}': "jewelry goes in the jewelry slots",
		'{"name": "X", "kind": "armour", "slot": "helmet", "rarity": "epic"}': "must be a rarity",
		'{"name": "X", "kind": "armour", "slot": "helmet", "rarity": "common", "effects": {"luck": 1}}': "neither an attribute nor a stat",
		'{"name": "X", "kind": "armour", "slot": "helmet", "rarity": "common", "effects": {"mgt": 1.5}}': "whole attribute points",
		'{"name": "X", "kind": "affix", "rarity": "common", "fits": ["weapon"], "element": "fire", "effects": {"damage": 1}}': "come from weapon_combinations",
		'{"name": "X", "kind": "armour", "slot": "helmet", "rarity": "common", "colour": "red"}': "unknown field",
	}
	for entry: String in cases:
		var result: ItemCatalog.Result = ItemCatalog.parse(RULES, '{"format_version": 1, "items": {"bad": %s}}' % entry)
		assert_null(result.catalog, entry)
		assert_string_contains(" ".join(result.errors), cases[entry])


func test_items_round_trip_and_junk_is_refused() -> void:
	var item: Item = _item("sword", 1234567890123456789)
	item.affixes = ["ember", ["rune_a", "rune_b"]]
	var again: Item = Item.parse(JSON.parse_string(JSON.stringify(item.to_data())))
	assert_eq(again.to_data(), item.to_data())
	assert_eq(again.seed_value, 1234567890123456789, "seeds survive JSON as strings")
	assert_null(Item.parse({"item": "sword", "seed": 5, "affixes": []}), "a seed is a string")
	assert_null(Item.parse({"item": "Sword", "seed": "5", "affixes": []}))
	assert_null(Item.parse({"item": "sword", "seed": "5", "affixes": [3]}))
	var unknown: Item = Item.parse({"item": "gone_now", "seed": "5", "affixes": []})
	assert_not_null(unknown, "an item whose kind left the data is kept")
	assert_string_contains(unknown.display_name(catalog), "Unknown")


# --- Drops --------------------------------------------------------------------------------

func test_unavailable_rarities_are_left_out_and_the_rest_keep_proportions() -> void:
	var loot: EnemyLoot = _loot()
	loot.rarities = PackedStringArray(["common", "uncommon", "rare", "mythical"])  # No mythical item exists.
	var weights: Dictionary[String, float] = DropRoll.rarity_weights(loot, catalog, 0.0)
	assert_false(weights.has("mythical"))
	assert_almost_eq(weights["common"], 0.5, 0.0001)
	assert_almost_eq(weights["uncommon"], 0.25, 0.0001)
	assert_almost_eq(weights["rare"], 0.25, 0.0001)
	loot.rarities = PackedStringArray(["common", "uncommon"])
	weights = DropRoll.rarity_weights(loot, catalog, 0.0)
	assert_almost_eq(weights["common"], 2.0 / 3.0, 0.0001)


func test_drop_rarity_shifts_towards_an_even_split_without_reaching_it() -> void:
	var loot: EnemyLoot = _loot()
	var half: Dictionary[String, float] = DropRoll.rarity_weights(loot, catalog, 1.0)  # t = 0.5
	assert_almost_eq(half["common"], 0.5 * 0.5 + 0.5 / 3.0, 0.0001)
	assert_almost_eq(half["rare"], 0.5 * 0.25 + 0.5 / 3.0, 0.0001)
	var huge: Dictionary[String, float] = DropRoll.rarity_weights(loot, catalog, 1000.0)
	assert_gt(huge["common"], 1.0 / 3.0, "never quite even")
	assert_almost_eq(huge["common"], 1.0 / 3.0, 0.001)


func test_drops_come_mostly_from_the_enemys_own_pool() -> void:
	var loot: EnemyLoot = _loot(1.0)
	loot.rarities = PackedStringArray(["common"])  # Own: vest, dagger. Global: cap.
	var item_rng: RandomNumberGenerator = Seeds.make_rng(1)
	var gold_rng: RandomNumberGenerator = Seeds.make_rng(2)
	var own: int = 0
	var count: int = 4000
	for i: int in count:
		var drop: DropRoll.Drop = DropRoll.roll(loot, catalog, item_rng, gold_rng)
		assert_true(drop.item_id in ["vest", "dagger", "cap"])
		if drop.item_id != "cap":
			own += 1
	assert_almost_eq(float(own) / count, 0.7, 0.03)
	loot.rarities = PackedStringArray(["uncommon"])  # Own: shield; global: sword.
	loot.items = PackedStringArray()
	for i: int in 50:
		assert_eq(DropRoll.roll(loot, catalog, item_rng, gold_rng).item_id, "sword", "no own items: the global pool")


func test_gold_rolls_in_range_and_the_bonus_scales_it() -> void:
	var loot: EnemyLoot = _loot(0.0)
	for i: int in 200:
		var drop: DropRoll.Drop = DropRoll.roll(loot, catalog, Seeds.make_rng(i), Seeds.make_rng(i + 1000))
		assert_true(drop.gold >= 2 and drop.gold <= 9)
		assert_eq(drop.item_id, "", "no item at chance 0")
		var boosted: DropRoll.Drop = DropRoll.roll(loot, catalog, Seeds.make_rng(i), Seeds.make_rng(i + 1000), 0.0, 0.6)
		assert_eq(boosted.gold, floori(drop.gold * 1.6))


func test_the_drop_roll_matches_its_golden_seed() -> void:
	var item_rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(TEST_SEED, "loot.items"))
	var gold_rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(TEST_SEED, "loot.gold"))
	var lines: PackedStringArray = PackedStringArray()
	for i: int in 400:
		var drop: DropRoll.Drop = DropRoll.roll(_loot(), catalog, item_rng, gold_rng, 0.25 * (i % 3), 0.1 * (i % 2))
		lines.append("%s %s %d %d" % [drop.item_id, drop.rarity, drop.item_seed, drop.gold])
	var text: String = "\n".join(lines)
	assert_eq(Golden.sha256_hex(text.to_utf8_buffer()), GOLDEN_DROPS)
	assert_string_contains(text, "dagger")


# --- Equipment ----------------------------------------------------------------------------

func test_hands_follow_the_weapon_class() -> void:
	var gear: Equipment = Equipment.new()
	var sword: Item = _item("sword")
	assert_string_contains(gear.equip_refusal(sword, &"mainhand", catalog, 1), "needs level 3")
	assert_eq(gear.equip_refusal(sword, &"mainhand", catalog, 3), "")
	assert_ne(gear.equip_refusal(sword, &"offhand", catalog, 3), "", "a mainhand class never goes in the offhand")
	assert_ne(gear.equip_refusal(_item("shield"), &"mainhand", catalog, 1), "")
	assert_eq(gear.equip_refusal(_item("shield"), &"offhand", catalog, 1), "")
	assert_ne(gear.equip_refusal(_item("cap"), &"chest", catalog, 1), "")
	assert_ne(gear.equip_refusal(_item("rune_a"), &"helmet", catalog, 1), "", "affixes aren't gear")


func test_light_weapons_dual_wield_and_the_offhand_follows_the_mainhand() -> void:
	var gear: Equipment = Equipment.new()
	var main_dagger: Item = _item("dagger", 1)
	var off_dagger: Item = _item("dagger", 2)
	assert_ne(gear.equip_refusal(off_dagger, &"offhand", catalog, 1), "", "not without a dagger in the mainhand")
	gear.equip(main_dagger, &"mainhand", catalog)
	assert_eq(gear.equip_refusal(off_dagger, &"offhand", catalog, 1), "")
	gear.equip(off_dagger, &"offhand", catalog)
	var other_dagger: Item = _item("dagger", 3)
	var left: Array[Item] = gear.equip(other_dagger, &"mainhand", catalog)
	assert_eq(left, [main_dagger] as Array[Item], "another dagger keeps the offhand one")
	left = gear.equip(_item("sword", 4), &"mainhand", catalog)
	assert_eq(left, [other_dagger, off_dagger] as Array[Item], "a sword returns the offhand dagger")
	gear.equip(_item("dagger", 5), &"mainhand", catalog)
	gear.equip(_item("dagger", 6), &"offhand", catalog)
	left = gear.unequip(&"mainhand", catalog)
	assert_eq(left.size(), 2, "taking the mainhand dagger off returns the offhand one")
	assert_true(gear.is_empty())
	gear.equip(_item("shield", 7), &"offhand", catalog)
	assert_eq(gear.unequip(&"mainhand", catalog).size(), 0)
	assert_not_null(gear.item_in(&"offhand"), "a shield doesn't depend on the mainhand")


func test_equipment_round_trips() -> void:
	var gear: Equipment = Equipment.new()
	gear.equip(_item("cap", 11), &"helmet", catalog)
	gear.equip(_item("ring", 12), &"ring", catalog)
	var again: Equipment = Equipment.parse(JSON.parse_string(JSON.stringify(gear.to_data())))
	assert_eq(again.to_data(), gear.to_data())
	assert_null(Equipment.parse({"helmet": {"item": "cap"}}))


# --- Affixes ------------------------------------------------------------------------------

func test_weapon_affixes_merge_by_element_count_and_refuse_undefined_ones() -> void:
	var sword: Item = _item("sword")
	var ember: ItemDef = catalog.item("ember")
	assert_true(sword.apply_affix(ember, catalog))
	assert_eq(sword.element_name(catalog), "Fire")
	assert_almost_eq(sword.affix_effects(catalog)[Stat.DAMAGE], 0.1, 0.0001)
	assert_true(sword.apply_affix(ember, catalog))
	assert_eq(sword.element_name(catalog), "Hellfire", "two fire merge, not stack")
	assert_almost_eq(sword.affix_effects(catalog)[Stat.DAMAGE], 0.3, 0.0001)
	var dagger: Item = _item("dagger")
	assert_string_contains(dagger.affix_refusal(ember, catalog), "no free affix slot")
	var three: Item = _item("sword", 2)
	three.affixes = ["ember", "ember"]
	catalog.items["sword"].affix_slots = 3
	assert_string_contains(three.affix_refusal(ember, catalog), "Nothing comes of", "no fire=3 combination")
	assert_eq(three.affixes.size(), 2, "and it isn't used up")
	assert_ne(_item("cap").affix_refusal(ember, catalog), "", "a weapon affix doesn't fit a cap")


func test_gear_affixes_merge_with_the_earliest_partner_or_keep_their_own() -> void:
	var cap: Item = _item("cap")
	assert_true(cap.apply_affix(catalog.item("rune_a"), catalog))
	assert_true(cap.apply_affix(catalog.item("rune_b"), catalog))
	assert_eq(cap.affixes, [["rune_a", "rune_b"]], "B merged into the earlier A")
	var effects: Dictionary[StringName, float] = cap.affix_effects(catalog)
	assert_almost_eq(effects[Stat.MAGIC_DAMAGE], 0.15, 0.0001)
	assert_false(effects.has(Stat.SPIRIT), "merged affixes give the combination instead")
	assert_eq(cap.used_affix_slots(catalog), 2)
	assert_string_contains(cap.affix_refusal(catalog.item("rune_a"), catalog), "no free affix slot")
	var other: Item = _item("cap", 2)
	other.apply_affix(catalog.item("rune_a"), catalog)
	assert_string_contains(other.affix_refusal(catalog.item("big_rune"), catalog), "no free affix slot", "a big affix takes two")
	other.affixes.clear()
	other.apply_affix(catalog.item("rune_a"), catalog)
	other.apply_affix(catalog.item("rune_a"), catalog)
	assert_eq(other.affixes, ["rune_a", "rune_a"], "without a combination each keeps its own")
	assert_almost_eq(other.affix_effects(catalog)[Stat.SPIRIT], 4.0, 0.0001)


# --- Gear stats ---------------------------------------------------------------------------

func test_gear_adds_layers_threat_attributes_and_a_weapon() -> void:
	var table: StatTable = StatTable.shared()
	var gear: Equipment = Equipment.new()
	gear.equip(_item("cap"), &"helmet", catalog)
	gear.equip(_item("vest"), &"chest", catalog)
	gear.equip(_item("sword"), &"mainhand", catalog)
	var stats: GearStats = GearStats.compute({Stat.MIGHT: 1}, gear, catalog, table)
	assert_eq(stats.layers.size(), 2, "one layer per armour piece")
	assert_almost_eq(DamageRules.reduce(100.0, stats.layers, [DamageTag.MELEE]), 100.0 * 0.9 * 0.8, 0.001)
	assert_almost_eq(DamageRules.reduce(100.0, stats.layers, [DamageTag.MAGIC]), 100.0 * 0.9 * 0.9, 0.001, "the vest's -10% magic")
	assert_almost_eq(stats.sheet.bonus(Stat.BASE_THREAT), table.sheet_for({Stat.MIGHT: 1}).bonus(Stat.BASE_THREAT) + 0.05, 0.0001)
	assert_almost_eq(stats.weapon.damage_factor, 1.5, 0.0001, "30 against the class's 20")
	assert_almost_eq(stats.weapon.speed_factor, 1.5, 0.0001)
	assert_almost_eq(stats.weapon.crit_rate, 0.1, 0.0001)


func test_jewelry_strength_scales_jewelry_but_jewelry_never_feeds_it() -> void:
	var table: StatTable = StatTable.shared()
	var gear: Equipment = Equipment.new()
	gear.equip(_item("ring"), &"ring", catalog)
	var plain: GearStats = GearStats.compute({}, gear, catalog, table)
	var mgt_per_point: float = table.sheet_for({Stat.MIGHT: 1}).bonus(Stat.MELEE_DAMAGE)
	assert_almost_eq(plain.sheet.bonus(Stat.MELEE_DAMAGE), 0.1 + 2.0 * mgt_per_point, 0.0001)
	gear.equip(_item("strong_cap"), &"helmet", catalog)
	var strong: GearStats = GearStats.compute({}, gear, catalog, table)
	assert_almost_eq(strong.sheet.bonus(Stat.MELEE_DAMAGE), (0.1 + 2.0 * mgt_per_point) * 1.5, 0.0001, "+50% from the cap")
	var self_fed: Equipment = Equipment.new()
	self_fed.equip(_item("focus_ring"), &"ring", catalog)
	var focus: GearStats = GearStats.compute({}, self_fed, catalog, table)
	assert_almost_eq(focus.sheet.bonus(Stat.JEWELRY_STRENGTH), 0.5, 0.0001, "the ring's bonus is on the sheet")
	# ...but scaled only by strength from elsewhere (none), not by itself.
