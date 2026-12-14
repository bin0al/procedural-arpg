extends GutTest
## Going down, reviving and dying (E20, Q39) in a running simulation, and the rules'
## data file (DownRules). Numbers come from data/down.json, so the tests read them there.

const STEP: float = 1.0 / 60.0
const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")
const BARBARIAN: PlayerClassDef = preload("res://data/combat/classes/barbarian.tres")
const SCHOLAR: PlayerClassDef = preload("res://data/combat/classes/scholar.tres")

var furious_def: EnemyDef = EnemyDef.load_id("furious_soul")
var rules: DownRules = DownRules.shared()
var world: CombatWorld


func before_each() -> void:
	world = CombatWorld.new()
	world.world_seed = 7
	add_child_autofree(world)


# --- The rules file ---------------------------------------------------------------------

func test_the_rules_file_loads_with_q39s_numbers() -> void:
	var result: DownRules.Result = DownRules.load_file()
	assert_eq(result.errors, PackedStringArray())
	assert_almost_eq(result.rules.death_seconds, 20.0, 0.001)
	assert_almost_eq(result.rules.revive_seconds, 10.0, 0.001)
	assert_almost_eq(result.rules.revive_hp, 0.2, 0.001)
	assert_almost_eq(result.rules.xp_loss, 0.3, 0.001)
	assert_almost_eq(result.rules.gold_loss, 0.3, 0.001)


func test_broken_rules_are_refused() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DownRules.PATH))
	var cases: Dictionary[String, Callable] = {
		"unknown field": func(d: Dictionary) -> void: d["lives"] = 3,
		"\"revive_hp\" must be": func(d: Dictionary) -> void: d["revive_hp"] = 0,
		"\"xp_loss\" must be": func(d: Dictionary) -> void: d["xp_loss"] = "lots",
		"\"wipe_seconds\" is required": func(d: Dictionary) -> void: d.erase("wipe_seconds"),
		"format_version": func(d: Dictionary) -> void: d["format_version"] = 2,
	}
	for expected: String in cases:
		var data: Dictionary = good.duplicate(true)
		cases[expected].call(data)
		var result: DownRules.Result = DownRules.parse(JSON.stringify(data), "down.json")
		assert_null(result.rules, expected)
		assert_string_contains("; ".join(result.errors), expected)


func test_death_loss_rounds_down_and_never_goes_negative() -> void:
	assert_eq(rules.xp_lost(250), floori(250 * rules.xp_loss))
	assert_eq(rules.gold_lost(0), 0)
	assert_eq(rules.gold_lost(3), floori(3 * rules.gold_loss))


# --- Going down -------------------------------------------------------------------------

func test_at_zero_hp_a_player_goes_down_not_dead() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var fell: Array[PlayerFighter] = []
	knight.went_down.connect(func(fighter: PlayerFighter) -> void: fell.append(fighter))
	var died: Array[Fighter] = []
	world.fighter_died.connect(func(fighter: Fighter) -> void: died.append(fighter))
	var result: HitResult = knight.receive_hit(Hit.new(null, 5000.0, Vector3.ZERO, 0.0))
	assert_true(result.killed, "the hit that downs counts as the last")
	assert_true(knight.downed)
	assert_false(knight.dead)
	assert_eq(knight.hp, 0.0)
	assert_eq(fell, [knight] as Array[PlayerFighter])
	assert_true(died.is_empty(), "not a death")
	assert_true(world.living(Fighter.Team.PLAYERS).has(knight), "enemies can still reach them")


func test_a_downed_player_cant_move_act_or_be_healed() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_down(knight)
	_hold(knight, 0.5, func(input: CombatInput) -> void:
		input.move = Vector2.RIGHT
		input.primary = true
		input.commands.append(CombatInput.AIM_LOCK))
	assert_almost_eq(knight.position.x, 0.0, 0.001, "doesn't move")
	assert_true(knight.timeline.is_idle(), "doesn't attack")
	assert_false(knight.aim_locked)
	knight.restore(100.0, 0.0)
	assert_eq(knight.hp, 0.0, "only a revive gets them up")
	knight.set_progress(5, 0, {})
	assert_eq(knight.hp, 0.0, "nor a level-up")


func test_the_death_bar_runs_out_in_death_seconds() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var died: Array[Fighter] = []
	world.fighter_died.connect(func(fighter: Fighter) -> void: died.append(fighter))
	_down(knight)
	_hold(knight, rules.death_seconds - 0.2, _nothing)
	assert_true(knight.downed)
	assert_almost_eq(knight.death_bar, 0.2 / rules.death_seconds, 0.002)
	_hold(knight, 0.3, _nothing)
	assert_true(knight.dead)
	assert_false(knight.downed)
	assert_eq(died, [knight] as Array[Fighter])
	assert_false(world.living(Fighter.Team.PLAYERS).has(knight))
	_hold(knight, 30.0, _nothing)
	assert_true(knight.dead, "the dead wait for the party, never on a timer")


func test_hits_while_down_drain_the_bar_faster() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_down(knight)
	var hits: int = 0
	while knight.downed and hits < 400:
		var result: HitResult = knight.receive_hit(Hit.new(null, 10.0, Vector3.ZERO, 0.0))
		assert_not_null(result, "a downed player can still be hit")
		hits += 1
		_hold(knight, 0.5, _nothing)
	assert_true(knight.dead)
	assert_almost_eq(hits * 0.5, rules.death_seconds / rules.hit_speedup, 0.6, "twice as fast while hit")
	assert_eq(knight.hp, 0.0, "hits on the down hurt nothing")


# --- Reviving ---------------------------------------------------------------------------

func test_holding_interact_beside_them_revives() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var barbarian: PlayerFighter = _player(BARBARIAN, Vector3(1.0, 0.0, 0.0))
	_down(knight)
	_hold(knight, 2.0, _nothing)
	var bar: float = knight.death_bar
	var up: Array[PlayerFighter] = []
	knight.got_up.connect(func(fighter: PlayerFighter) -> void: up.append(fighter))
	_hold(barbarian, rules.revive_seconds - 0.2, _interact)
	assert_true(knight.downed)
	assert_eq(barbarian.reviving, knight)
	# The tick the revive starts on can still drain it.
	assert_almost_eq(knight.death_bar, bar, STEP / rules.death_seconds + 0.0001, "the death bar stops while someone revives")
	_hold(barbarian, 0.3, _interact)
	assert_false(knight.downed)
	assert_false(knight.dead)
	assert_almost_eq(knight.hp, knight.max_hp * rules.revive_hp, 0.01)
	assert_eq(up, [knight] as Array[PlayerFighter])
	assert_null(barbarian.reviving, "the reviver is free")


func test_revivers_add_up() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var barbarian: PlayerFighter = _player(BARBARIAN, Vector3(1.0, 0.0, 0.0))
	var scholar: PlayerFighter = _player(SCHOLAR, Vector3(-1.0, 0.0, 0.0))
	_down(knight)
	_hold(knight, 0.5, _nothing)
	scholar.apply_input(_interacting())
	_hold(barbarian, rules.revive_seconds * 0.5 + 0.1, _interact)
	assert_false(knight.downed, "two revivers take half as long")


func test_a_reviver_stands_still_and_cant_attack() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var barbarian: PlayerFighter = _player(BARBARIAN, Vector3(1.0, 0.0, 0.0))
	_down(knight)
	_hold(knight, 0.5, _nothing)
	_hold(barbarian, 1.0, func(input: CombatInput) -> void:
		input.interact = true
		input.move = Vector2.RIGHT
		input.primary = true)
	assert_eq(barbarian.reviving, knight)
	assert_almost_eq(barbarian.position.x, 1.0, 0.05, "can't move")
	assert_true(barbarian.timeline.is_idle(), "can't attack")
	_hold(barbarian, 0.5, func(input: CombatInput) -> void: input.move = Vector2.RIGHT)
	assert_null(barbarian.reviving, "letting go frees them")
	assert_gt(barbarian.position.x, 1.5)


func test_out_of_reach_nobody_revives() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var barbarian: PlayerFighter = _player(BARBARIAN, Vector3(rules.revive_reach + 1.0, 0.0, 0.0))
	_down(knight)
	_hold(knight, 0.5, _nothing)
	_hold(barbarian, 0.5, _interact)
	assert_null(barbarian.reviving)


func test_a_revive_cant_start_right_after_a_hit() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var barbarian: PlayerFighter = _player(BARBARIAN, Vector3(1.0, 0.0, 0.0))
	_down(knight)
	knight.receive_hit(Hit.new(null, 10.0, Vector3.ZERO, 0.0))
	_hold(barbarian, rules.recent_hit_seconds - 0.2, _interact)
	assert_null(barbarian.reviving, "not while they were just hit")
	_hold(barbarian, 0.4, _interact)
	assert_eq(barbarian.reviving, knight, "holding on starts it once the second has passed")


func test_a_hit_on_the_reviver_stops_the_revive_until_they_let_go() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var barbarian: PlayerFighter = _player(BARBARIAN, Vector3(1.0, 0.0, 0.0))
	_down(knight)
	_hold(knight, 0.5, _nothing)
	_hold(barbarian, 2.0, _interact)
	var progress: float = knight.revive_bar
	assert_gt(progress, 0.15)
	barbarian.receive_hit(Hit.new(null, 5.0, Vector3(1.0, 0.0, -1.0), 0.0))
	assert_null(barbarian.reviving, "a hit stops it")
	_hold(barbarian, 1.0, _interact)
	assert_null(barbarian.reviving, "holding on doesn't restart it")
	assert_lt(knight.revive_bar, progress, "with nobody reviving, the revive bar drains")
	assert_almost_eq(progress - knight.revive_bar, 1.0 / rules.death_seconds, 0.01, "at the death bar's rate")
	_hold(barbarian, 0.1, _nothing)
	_hold(barbarian, 0.5, _interact)
	assert_eq(barbarian.reviving, knight, "let go and hold again")


func test_poison_on_the_reviver_doesnt_stop_the_revive() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var barbarian: PlayerFighter = _player(BARBARIAN, Vector3(1.0, 0.0, 0.0))
	_down(knight)
	_hold(knight, 0.5, _nothing)
	_hold(barbarian, 0.5, _interact)
	barbarian.apply_poison(1.0, 3.0, null)
	_hold(barbarian, 2.0, _interact)
	assert_eq(barbarian.reviving, knight)


# --- Enemies ----------------------------------------------------------------------------

func test_enemies_turn_from_the_down_and_forget_the_revived() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var barbarian: PlayerFighter = _player(BARBARIAN, Vector3(3.0, 0.0, 0.0))
	var furious: EnemyFighter = _enemy(Vector3(0.0, 0.0, -2.0))
	world.deliver_hit(knight, furious, Hit.new(knight, 30.0, knight.global_position, 0.0))
	_hold(knight, 0.6, _nothing)
	assert_eq(furious.target, knight)
	var standing_threat: float = furious.total_threat(knight)
	_down(knight)
	assert_almost_eq(furious.total_threat(knight), standing_threat * rules.downed_threat, 0.01, "threat drops sharply")
	_hold(knight, 1.0, _nothing)
	assert_eq(furious.target, barbarian, "it turns to the teammate still standing")
	furious.add_threat(knight, 50.0)
	knight._get_up()  # The revive itself is tested above.
	assert_false(knight.downed, "revived")
	assert_almost_eq(furious.threat_toward(knight), 0.0, 0.001, "their threat starts again from nothing")


# --- Leaving and coming back (Q36) ------------------------------------------------------

func test_down_and_dead_are_held_through_leaving() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_down(knight)
	_hold(knight, 5.0, _nothing)
	var held: PlayerFighter.Held = knight.hold()
	var back: PlayerFighter = _player(KNIGHT, Vector3(4.0, 0.0, 0.0))
	assert_true(back.restore_held(held))
	assert_true(back.downed)
	assert_almost_eq(back.death_bar, knight.death_bar, 0.001)
	assert_eq(back.collision_layer, 0)
	knight.death_bar = 0.001
	_hold(knight, 0.1, _nothing)
	assert_true(knight.dead)
	var dead_back: PlayerFighter = _player(KNIGHT, Vector3(-4.0, 0.0, 0.0))
	assert_true(dead_back.restore_held(knight.hold()))
	assert_true(dead_back.dead)
	assert_false(dead_back.downed)


# --- Helpers ----------------------------------------------------------------------------

func _player(def: PlayerClassDef, at: Vector3 = Vector3.ZERO) -> PlayerFighter:
	var fighter: PlayerFighter = PlayerFighter.new()
	fighter.setup(def, 0)
	fighter.spawn_point = at
	world.add_fighter(fighter, at)
	fighter.apply_input(CombatInput.new())
	return fighter


func _enemy(at: Vector3) -> EnemyFighter:
	var enemy: EnemyFighter = EnemyFighter.new()
	enemy.setup(furious_def, Seeds.make_rng(3))
	enemy.spawn_point = at
	world.add_fighter(enemy, at)
	return enemy


func _down(player: PlayerFighter) -> void:
	player.receive_periodic_damage(player.hp + player.max_hp)
	assert_true(player.downed)


## Steps the world for `seconds`, giving `player` a fresh input each tick; everyone else
## keeps their last.
func _hold(player: PlayerFighter, seconds: float, configure: Callable) -> void:
	for i: int in roundi(seconds / STEP):
		var input: CombatInput = CombatInput.new()
		configure.call(input)
		player.apply_input(input)
		world.step(STEP)


func _interact(input: CombatInput) -> void:
	input.interact = true


func _interacting() -> CombatInput:
	var input: CombatInput = CombatInput.new()
	input.interact = true
	return input


func _nothing(_input: CombatInput) -> void:
	pass
