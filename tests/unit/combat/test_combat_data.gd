extends GutTest
## Pins the numbers the D1 brief set (docs/content/classes/, docs/content/enemies/).
## Values the brief left open are placeholders and aren't pinned here.

const CLASSES: String = "res://data/combat/classes/"


func test_knight_is_the_average_character() -> void:
	var knight: PlayerClassDef = _class("knight")
	_assert_stats(knight, 1000.0, 100.0, 0.30, 0.0)
	var sword: ActionSpec = knight.weapon_sets[0].primary
	assert_almost_eq(sword.total_time(true), 0.95, 0.0001, "first swing from idle")
	assert_almost_eq(sword.total_time(true, true), 0.65, 0.0001, "held follow-up")
	assert_almost_eq(sword.move_factor, 0.7, 0.0001, "30% slower while attacking")
	var shield: GuardSpec = knight.weapon_sets[0].guard
	assert_almost_eq(shield.block_reduction, 0.8, 0.0001)
	assert_almost_eq(shield.parry_reduction, 1.0, 0.0001)
	assert_almost_eq(shield.move_factor, 0.7, 0.0001, "blocking moves like attacking")
	assert_almost_eq(shield.arc_degrees, 180.0, 0.0001)
	var crossbow: WeaponSet = knight.weapon_sets[1]
	assert_true((crossbow.primary.effect as ProjectileEffect).uses_load)
	assert_true(crossbow.secondary.effect is ReloadEffect)
	var oath: BuffEffect = knight.skills[0].effect as BuffEffect
	assert_almost_eq(oath.attack_bonus, 0.2, 0.0001)
	assert_almost_eq(oath.damage_reduction, 0.1, 0.0001)
	assert_almost_eq(oath.duration, 20.0, 0.0001)


func test_barbarian() -> void:
	var barbarian: PlayerClassDef = _class("barbarian")
	_assert_stats(barbarian, 1200.0, 100.0, 0.15, 0.10)
	assert_eq(barbarian.weapon_sets.size(), 1)
	var axe: WeaponSet = barbarian.weapon_sets[0]
	var sword: ActionSpec = _class("knight").weapon_sets[0].primary
	assert_gt(axe.primary.wind_up, sword.wind_up)
	assert_gt(axe.primary.recovery, sword.recovery)
	assert_gt(axe.primary.active, sword.active)
	assert_gt((axe.primary.effect as MeleeEffect).arc_degrees, (sword.effect as MeleeEffect).arc_degrees)
	assert_lt(axe.secondary.total_time(true, true), axe.primary.total_time(true, true), "the chop is faster")
	assert_lt(axe.secondary.defense_change, 0.0, "the chop lowers defense")
	var cry: BuffEffect = barbarian.skills[0].effect as BuffEffect
	assert_almost_eq(cry.attack_bonus, 0.3, 0.0001)
	assert_almost_eq(cry.duration, 10.0, 0.0001)
	assert_almost_eq(cry.threat_duration, 20.0, 0.0001)
	assert_gt(barbarian.mp_per_kill, 0.0)


func test_scholar() -> void:
	var scholar: PlayerClassDef = _class("scholar")
	_assert_stats(scholar, 800.0, 200.0, 0.0, -0.10)
	var meditate: ActionSpec = scholar.weapon_sets[0].primary
	assert_almost_eq(meditate.wind_up, 5.0, 0.0001)
	assert_almost_eq((meditate.effect as RestoreEffect).mp_fraction, 0.2, 0.0001)
	assert_eq(meditate.move_factor, 0.0, "rooted")
	assert_true(meditate.interrupted_by_damage)
	var well: ActionSpec = scholar.weapon_sets[0].secondary
	assert_almost_eq(well.mp_cost, 50.0, 0.0001)
	var regen: BuffEffect = well.effect as BuffEffect
	assert_almost_eq(regen.mp_per_second * regen.duration, 200.0, 0.001)
	assert_almost_eq(regen.duration, 30.0, 0.0001)
	assert_gt((scholar.skills[0].effect as ProjectileEffect).homing_range, 0.0, "Magic Missile locks on")
	var fireball: ActionSpec = scholar.skills[1]
	assert_gt((fireball.effect as ProjectileEffect).explode_radius, 0.0)
	assert_true(fireball.interrupted_by_damage)
	assert_gt(scholar.mp_regen_below_half, 0.0)


func test_ranger() -> void:
	var ranger: PlayerClassDef = _class("ranger")
	_assert_stats(ranger, 800.0, 150.0, 0.15, 0.20)
	var blades: WeaponSet = ranger.weapon_sets[0]
	assert_almost_eq(blades.guard.block_reduction, 0.3, 0.0001)
	assert_almost_eq(blades.guard.parry_reduction, 1.0, 0.0001)
	var bow: WeaponSet = ranger.weapon_sets[1]
	assert_almost_eq(bow.primary.total_time(false, true), 0.7, 0.0001, "a held shot every 0.7 s")
	assert_almost_eq(bow.secondary.total_time(false, true), 0.55, 0.0001, "planted shots every 0.55 s")
	assert_eq(bow.secondary.move_factor, 0.0, "planted shots root the Ranger")
	var poison: BuffEffect = ranger.skills[0].effect as BuffEffect
	assert_eq(poison.poison_charges, 10)
	assert_true(poison.exclusive, "no stacking")
	assert_true((ranger.skills[1].effect as LeapEffect).invulnerable)


func test_every_class_has_a_default_health_and_magic_potion() -> void:
	for name: String in ["knight", "barbarian", "scholar", "ranger"]:
		var items: Array[ConsumableDef] = _class(name).items
		assert_eq(items.size(), 4, name)
		assert_gt((items[0].effect as RestoreEffect).hp, 0.0, "%s: up is a health potion" % name)
		assert_gt((items[1].effect as RestoreEffect).mp, 0.0, "%s: left is a magic potion" % name)


func test_prototype_enemies() -> void:
	var thoughtful: EnemyDef = _enemy("thoughtful_soul")
	var furious: EnemyDef = _enemy("furious_soul")
	var stoic: EnemyDef = _enemy("stoic_soul")
	assert_eq(thoughtful.behaviour, EnemyDef.Behaviour.KEEP_DISTANCE)
	assert_true(thoughtful.attack.effect is ProjectileEffect)
	assert_true(furious.attack.effect is MeleeEffect)
	assert_lt(furious.attack.total_time(true), stoic.attack.total_time(true), "Furious attacks faster")
	assert_not_null(stoic.guard, "the Stoic Soul always blocks")
	assert_gt(stoic.stun_when_parried, 0.0, "parries stun it")
	assert_gt(stoic.max_hp, furious.max_hp)
	assert_gt(furious.max_hp, 0.0)


func test_the_shipped_enemies_load() -> void:
	var ids: PackedStringArray = EnemyDef.all_ids()
	assert_eq(ids, PackedStringArray(["furious_soul", "stoic_soul", "thoughtful_soul"]))
	for enemy_id: String in ids:
		var loaded: EnemyDef.Result = EnemyDef.load_file("%s/%s.json" % [EnemyDef.ROOT, enemy_id])
		assert_eq(loaded.errors, PackedStringArray(), enemy_id)
	assert_same(EnemyDef.load_id("furious_soul"), EnemyDef.load_id("furious_soul"), "one shared definition")


func test_enemy_json_errors() -> void:
	var valid: Dictionary = {
		"format_version": 1, "name": "Test", "color": "#ff0000", "hp": 10, "speed": 3,
		"radius": 0.4, "height": 1.6, "behaviour": "chase", "attack_range": 1.0,
		"attack": {"name": "Hit", "wind_up": 0.3, "melee": {"damage": 5}},
	}
	var parsed: EnemyDef = EnemyDef.parse("test_enemy", JSON.stringify(valid)).enemy
	assert_not_null(parsed)
	assert_eq(parsed.id, "test_enemy")
	assert_true(parsed.attack.effect is MeleeEffect)
	var resistant: Dictionary = valid.duplicate(true)
	resistant.merge({"resistance": 0.2, "tag_resistances": {"magic": -0.1}})
	var tagged: EnemyDef = EnemyDef.parse("test_enemy", JSON.stringify(resistant)).enemy
	assert_almost_eq(tagged.resistance, 0.2, 0.0001)
	assert_almost_eq(tagged.tag_resistances.get(&"magic", 0.0), -0.1, 0.0001)
	assert_almost_eq(parsed.xp_multiplier, 1.0, 0.0001, "XP at its level unless it says otherwise")
	var boss: Dictionary = valid.duplicate(true)
	boss.merge({"xp_multiplier": 8})
	assert_almost_eq(EnemyDef.parse("test_enemy", JSON.stringify(boss)).enemy.xp_multiplier, 8.0, 0.0001)
	for case: Array in [
		[{"extra": 1}, "unknown field \"extra\""],
		[{"color": "#FF0000"}, "color"],
		[{"behaviour": "flee"}, "behaviour"],
		[{"hp": 0}, "\"hp\""],
		[{"size_class": 9}, "size_class"],
		[{"attack": {"name": "Hit"}}, "exactly one of"],
		[{"attack": {"name": "Hit", "melee": {"damage": 5}, "projectile": {"damage": 5}}}, "exactly one of"],
		[{"attack": {"name": "Hit", "melee": {"dmg": 5}}}, "attack.melee: unknown field"],
		[{"guard": {"block": 2}}, "guard: \"block\""],
		[{"defense": 0.1}, "unknown field \"defense\""],
		[{"tag_resistances": {"magic": 2}}, "tag_resistances.magic"],
		[{"xp_multiplier": -1}, "xp_multiplier"],
	]:
		var data: Dictionary = valid.duplicate(true)
		data.merge(case[0], true)
		var result: EnemyDef.Result = EnemyDef.parse("test_enemy", JSON.stringify(data))
		assert_null(result.enemy, str(case[0]))
		assert_true(" ".join(result.errors).contains(case[1]), "%s mentions %s: %s" % [case[0], case[1], result.errors])
	var missing: Dictionary = valid.duplicate(true)
	missing.erase("attack")
	assert_true(" ".join(EnemyDef.parse("test_enemy", JSON.stringify(missing)).errors).contains("\"attack\" is required"))


func _assert_stats(def: PlayerClassDef, hp: float, mp: float, defense: float, speed: float) -> void:
	assert_almost_eq(def.max_hp, hp, 0.0001, "%s HP" % def.display_name)
	assert_almost_eq(def.max_mp, mp, 0.0001, "%s MP" % def.display_name)
	assert_almost_eq(def.defense, defense, 0.0001, "%s defense" % def.display_name)
	assert_almost_eq(def.move_speed_bonus, speed, 0.0001, "%s speed" % def.display_name)


func _class(name: String) -> PlayerClassDef:
	return load(CLASSES + name + ".tres") as PlayerClassDef


func _enemy(name: String) -> EnemyDef:
	return EnemyDef.load_id(name)
