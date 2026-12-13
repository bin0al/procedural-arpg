extends GutTest
## The D1 rules in a running simulation: a CombatWorld with fighters, stepped at 60 Hz
## with scripted input (docs/systems/combat.md).

const STEP: float = 1.0 / 60.0
const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")
const BARBARIAN: PlayerClassDef = preload("res://data/combat/classes/barbarian.tres")
const SCHOLAR: PlayerClassDef = preload("res://data/combat/classes/scholar.tres")
const RANGER: PlayerClassDef = preload("res://data/combat/classes/ranger.tres")

var furious_def: EnemyDef = EnemyDef.load_id("furious_soul")
var stoic_def: EnemyDef = EnemyDef.load_id("stoic_soul")
var world: CombatWorld
var hit_times: Array[float] = []
var results: Array[HitResult] = []


func before_each() -> void:
	world = CombatWorld.new()
	world.world_seed = 7
	add_child_autofree(world)
	hit_times.clear()
	results.clear()
	world.hit_landed.connect(_on_hit_landed)


# --- Attack timing ---------------------------------------------------------------------

func test_held_attack_hits_at_045_then_every_065() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_dummy(Vector3(0.0, 0.0, -1.5))
	_hold(knight, 2.5, _primary)
	assert_eq(hit_times.size(), 4, "hits in 2.5 s")
	var expected: Array[float] = [0.45, 1.1, 1.75, 2.4]
	for i: int in mini(hit_times.size(), expected.size()):
		assert_almost_eq(hit_times[i], expected[i], STEP * 0.5, "hit %d" % i)


func test_tapping_pays_the_wind_up_again() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_dummy(Vector3(0.0, 0.0, -1.5))
	_hold(knight, 0.5, _primary)
	_hold(knight, 0.2, _nothing)
	_hold(knight, 1.0, _primary)
	assert_eq(hit_times.size(), 2)
	assert_almost_eq(hit_times[1], 0.95 + 0.45, STEP * 0.5, "pressed again during recovery: full wind-up")


func test_moving_while_attacking_is_30_percent_slower() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_hold(knight, 0.25, func(input: CombatInput) -> void:
		input.primary = true
		input.move = Vector2.RIGHT)
	assert_almost_eq(knight.velocity.length(), PlayerFighter.BASE_MOVE_SPEED * 0.7, 0.05)
	_hold(knight, 1.5, func(input: CombatInput) -> void: input.move = Vector2.RIGHT)
	assert_almost_eq(knight.velocity.length(), PlayerFighter.BASE_MOVE_SPEED, 0.05, "full speed when free")


func test_speed_bonus_is_movement_only() -> void:
	var barbarian: PlayerFighter = _player(BARBARIAN)
	_hold(barbarian, 0.5, func(input: CombatInput) -> void: input.move = Vector2.DOWN)
	assert_almost_eq(barbarian.velocity.length(), PlayerFighter.BASE_MOVE_SPEED * 1.1, 0.05)


func test_attributes_add_to_the_class_speed_bonus() -> void:
	var barbarian: PlayerFighter = _player_with_spread(BARBARIAN)
	# The class's +10% plus Alacrity 3 and Cunning 1 as minors (+4%).
	assert_almost_eq(barbarian.move_speed, PlayerFighter.BASE_MOVE_SPEED * 1.14, 0.0001)


func test_facing_follows_movement_unless_aiming() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_hold(knight, 0.5, func(input: CombatInput) -> void: input.move = Vector2.RIGHT)
	assert_almost_eq(knight.facing.x, 1.0, 0.01, "faces where it moves")
	_hold(knight, 0.5, func(input: CombatInput) -> void:
		input.move = Vector2.RIGHT
		input.aim = Vector2.DOWN)
	assert_almost_eq(knight.facing.z, 1.0, 0.01, "the right stick overrides")


# --- Aim lock and aim assist -----------------------------------------------------------

func test_aim_lock_keeps_the_aim_while_moving() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_hold(knight, 0.3, func(input: CombatInput) -> void: input.aim = Vector2.RIGHT)
	_command(knight, CombatInput.AIM_LOCK)
	assert_true(knight.aim_locked)
	_hold(knight, 0.5, func(input: CombatInput) -> void: input.move = Vector2.DOWN)
	assert_almost_eq(knight.facing.x, 1.0, 0.001, "still aiming right while walking down")
	assert_gt(knight.position.z, 1.0, "and it did walk")


func test_the_stick_re_aims_a_locked_aim() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_command(knight, CombatInput.AIM_LOCK)
	_hold(knight, 0.3, func(input: CombatInput) -> void: input.aim = Vector2.LEFT)
	_hold(knight, 0.5, func(input: CombatInput) -> void: input.move = Vector2.RIGHT)
	assert_almost_eq(knight.facing.x, -1.0, 0.001, "keeps the stick's last aim")


func test_r3_toggles_and_l3_ends_aim_lock() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_command(knight, CombatInput.AIM_LOCK)
	_command(knight, CombatInput.AIM_LOCK)
	assert_false(knight.aim_locked, "R3 again")
	_command(knight, CombatInput.AIM_LOCK)
	_command(knight, CombatInput.AIM_UNLOCK)
	assert_false(knight.aim_locked, "L3")
	_command(knight, CombatInput.AIM_UNLOCK)
	assert_false(knight.aim_locked, "L3 never locks")
	_hold(knight, 0.5, func(input: CombatInput) -> void: input.move = Vector2.DOWN)
	assert_almost_eq(knight.facing.z, 1.0, 0.001, "facing follows movement again")


func test_aim_assist_bends_a_locked_aim_towards_an_enemy() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var dummy: EnemyFighter = _dummy(Vector3(1.5, 0.0, -8.0))
	_hold(knight, 0.3, func(input: CombatInput) -> void: input.aim = Vector2.UP)
	var raw: float = atan2(0.0, -1.0)
	var target: float = atan2(1.5, -8.0)
	var aimed: float = atan2(knight.facing.x, knight.facing.z)
	assert_lt(absf(angle_difference(target, aimed)), absf(angle_difference(target, raw)), "bent towards the enemy")
	assert_gt(absf(angle_difference(target, aimed)), 0.05, "but not snapped onto it")
	_command(knight, CombatInput.AIM_LOCK)
	dummy.position = Vector3(-1.5, 0.0, -8.0)
	_hold(knight, 0.5, func(input: CombatInput) -> void: input.move = Vector2.DOWN)
	assert_gt(knight.position.z, 1.0, "kited backwards")
	assert_lt(knight.facing.x, -0.01, "the locked aim leans towards the enemy's new side (-x)")
	assert_almost_eq(knight.locked_aim.z, -1.0, 0.001, "the lock itself is the unbent stick aim")


func test_movement_facing_gets_no_assist() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_dummy(Vector3(1.0, 0.0, -6.0))
	_hold(knight, 0.3, func(input: CombatInput) -> void: input.move = Vector2.UP)
	assert_almost_eq(knight.facing.x, 0.0, 0.0001)


func test_aim_line_length_stops_at_the_first_enemy() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var dummy: EnemyFighter = _dummy(Vector3(0.0, 0.0, -5.0))
	_dummy(Vector3(0.0, 0.0, -3.0)).position.x = 2.0
	var reach: float = world.distance_to_first(knight, Vector3.FORWARD, 10.0)
	assert_almost_eq(reach, 5.0 - dummy.body_radius, 0.001)
	assert_almost_eq(world.distance_to_first(knight, Vector3.BACK, 10.0), 10.0, 0.001, "nothing behind")


# --- Block and parry -------------------------------------------------------------------

func test_a_block_is_a_layer_on_armour_and_covers_the_front_only() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	knight.mp = 0.0
	_hold(knight, 0.5, _secondary)
	var front: HitResult = knight.receive_hit(Hit.new(null, 100.0, Vector3(0.0, 0.0, -2.0), 0.0))
	assert_true(front.blocked)
	assert_false(front.parried, "guard held longer than the parry window")
	assert_almost_eq(front.damage, 14.0, 0.001, "an 80% block on 30% armour (Q37)")
	assert_almost_eq(knight.mp, 3.0, 0.001, "blocking restores the Knight's MP")
	var back: HitResult = knight.receive_hit(Hit.new(null, 100.0, Vector3(0.0, 0.0, 2.0), 0.0))
	assert_false(back.blocked)
	assert_almost_eq(back.damage, 70.0, 0.001, "armour only from behind")


func test_a_fresh_guard_parries() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	knight.mp = 0.0
	_hold(knight, 0.1, _secondary)
	var parry: HitResult = knight.receive_hit(Hit.new(null, 100.0, Vector3(0.0, 0.0, -2.0), 0.0))
	assert_true(parry.parried)
	assert_almost_eq(parry.damage, 0.0, 0.001)
	assert_almost_eq(knight.mp, 8.0, 0.001)


func test_blocking_prevents_attacks_and_skills() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_dummy(Vector3(0.0, 0.0, -1.5))
	_hold(knight, 1.0, func(input: CombatInput) -> void:
		input.secondary = true
		input.primary = true)
	assert_eq(hit_times.size(), 0)
	assert_true(knight.timeline.is_idle())


func test_parrying_the_stoic_soul_stuns_it() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var stoic: EnemyFighter = _enemy(stoic_def, Vector3(0.0, 0.0, -2.0))
	for i: int in 600:
		var input: CombatInput = CombatInput.new()
		input.aim = Vector2.UP
		var attack: ActionTimeline = stoic.timeline
		input.secondary = attack.phase == ActionTimeline.Phase.ACTIVE \
				or (attack.phase == ActionTimeline.Phase.WIND_UP and attack.elapsed >= 0.88)
		knight.apply_input(input)
		world.step(STEP)
		if stoic.stun_left > 0.0:
			break
	assert_gt(stoic.stun_left, 0.0, "stunned")
	var parried: Array[HitResult] = results.filter(func(result: HitResult) -> bool: return result.parried)
	assert_eq(parried.size(), 1)
	assert_almost_eq(knight.hp, knight.max_hp, 0.001, "the parry took no damage")
	world.step(STEP)
	assert_null(stoic.guard, "guard down while stunned")


func test_the_stoic_soul_guards_its_front() -> void:
	var stoic: EnemyFighter = _enemy(stoic_def, Vector3.ZERO)
	world.step(STEP)
	assert_not_null(stoic.guard)
	var front: HitResult = stoic.receive_hit(Hit.new(null, 100.0, Vector3(0.0, 0.0, -2.0), 0.0))
	var back: HitResult = stoic.receive_hit(Hit.new(null, 100.0, Vector3(0.0, 0.0, 2.0), 0.0))
	assert_almost_eq(front.damage, 9.0, 0.001, "a 90% block on 10% resistance")
	assert_almost_eq(back.damage, 90.0, 0.001, "flanking works")


# --- Guards judged on the defender's screen (E3) ------------------------------------------

## A remote player's knight: hits on it are held 0.1 s for their block to arrive.
func _remote_knight() -> PlayerFighter:
	var knight: PlayerFighter = _player(KNIGHT)
	knight.mp = 0.0
	knight.hit_delay = 0.1
	_hold(knight, 0.5, _nothing)
	return knight


func _hit_from_front(knight: PlayerFighter) -> HitResult:
	return world.deliver_hit(null, knight, Hit.new(null, 100.0, Vector3(0.0, 0.0, -2.0), 0.0))


## Input from a player whose screen showed host time `seen`.
func _seen(seen: float, guarding: bool) -> Callable:
	return func(input: CombatInput) -> void:
		input.secondary = guarding
		input.view_time = seen


func test_a_held_hit_waits_for_the_defender() -> void:
	var knight: PlayerFighter = _remote_knight()
	var pending: HitResult = _hit_from_front(knight)
	assert_true(pending.pending, "counts as landed for the attacker")
	assert_eq(knight.hp, knight.max_hp, "not resolved yet")
	assert_eq(results.size(), 0)
	_hold(knight, 0.2, _nothing)
	assert_eq(results.size(), 1, "resolved once the delay passed")
	assert_almost_eq(knight.hp, knight.max_hp - 70.0, 0.001, "no guard: defense only")


func test_a_guard_raised_on_screen_in_time_parries_a_held_hit() -> void:
	var knight: PlayerFighter = _remote_knight()
	var landed: float = world.time
	_hit_from_front(knight)
	# The host hears of the guard after the hit landed, but the defender's screen
	# showed it going up 50 ms before the hit.
	_hold(knight, 0.2, _seen(landed - 0.05, true))
	assert_eq(results.size(), 1)
	assert_true(results[0].parried)
	assert_almost_eq(results[0].damage, 0.0, 0.001)
	assert_almost_eq(knight.mp, 8.0, 0.001, "the parry's MP")


func test_a_guard_raised_on_screen_too_late_does_not_count() -> void:
	var knight: PlayerFighter = _remote_knight()
	var landed: float = world.time
	_hit_from_front(knight)
	_hold(knight, 0.2, _seen(landed + 0.05, true))
	assert_false(results[0].blocked)
	assert_almost_eq(results[0].damage, 70.0, 0.001)


func test_a_guard_dropped_after_the_hit_still_blocks_it() -> void:
	var knight: PlayerFighter = _remote_knight()
	_hold(knight, 0.5, func(input: CombatInput) -> void:
		input.secondary = true
		input.view_time = world.time)
	var landed: float = world.time
	_hit_from_front(knight)
	_hold(knight, 0.2, _seen(landed + 0.02, false))
	assert_null(knight.guard, "dropped before the hit resolved")
	assert_true(results[0].blocked, "but it was up when the hit landed")
	assert_false(results[0].parried)
	assert_almost_eq(results[0].damage, 14.0, 0.001)


# --- Class kits ------------------------------------------------------------------------

func test_meditation_restores_20_percent_mp() -> void:
	var scholar: PlayerFighter = _player(SCHOLAR)
	scholar.mp = 100.0  # At half, so the passive regeneration stays off.
	_hold(scholar, 5.25, _primary)
	assert_almost_eq(scholar.mp, 140.0, 0.01)


func test_damage_interrupts_meditation() -> void:
	var scholar: PlayerFighter = _player(SCHOLAR)
	scholar.mp = 100.0
	_hold(scholar, 2.0, _primary)
	scholar.receive_hit(Hit.new(null, 10.0, Vector3(0.0, 0.0, -2.0), 0.0))
	assert_true(scholar.timeline.is_idle(), "cast failed")
	_hold(scholar, 3.5, _nothing)
	assert_almost_eq(scholar.mp, 100.0, 0.01)


func test_righteous_oath_raises_defense_and_attack() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_command(knight, CombatInput.skill_command(1))
	_hold(knight, 1.0, _nothing)
	# Its 10% is a layer of its own: 30% armour, then 10% of the rest.
	assert_almost_eq(DamageRules.reduce(100.0, knight.reduction_layers(), [DamageTag.MELEE]), 63.0, 0.0001)
	assert_almost_eq(knight.current_stats().damage_multiplier([DamageTag.MELEE]), 1.2, 0.0001)
	assert_almost_eq(knight.mp, 60.0, 0.0001)


# --- Stats (Q37) ------------------------------------------------------------------------

func test_attributes_raise_damage_with_the_hits_tags() -> void:
	var knight: PlayerFighter = _player_with_spread(KNIGHT)
	# The Knight starts with Might 3 and Finesse 2: +9% melee, +6% ranged.
	var sword: Hit = knight.make_hit(100.0, [DamageTag.MELEE], 0.0, Vector3.ZERO, 0.0)
	var bolt: Hit = knight.make_hit(100.0, [DamageTag.RANGED], 0.0, Vector3.ZERO, 0.0)
	var spell: Hit = knight.make_hit(100.0, [DamageTag.MAGIC], 0.0, Vector3.ZERO, 0.0)
	assert_almost_eq(sword.damage, 109.0, 0.001)
	assert_almost_eq(bolt.damage, 106.0, 0.001)
	assert_almost_eq(spell.damage, 100.0, 0.001)


func test_a_crit_adds_half_the_hit() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	knight.stats = StatSheet.new()
	knight.stats.add(Stat.CRIT_RATE, 19.0)  # 5% base x 20 = 100%
	var dummy: EnemyFighter = _dummy(Vector3(0.0, 0.0, -1.5))
	_hold(knight, 0.5, _primary)
	assert_eq(results.size(), 1)
	assert_eq(results[0].crit_tier, 1)
	assert_almost_eq(results[0].damage, 150.0, 0.001)
	assert_almost_eq(dummy.hp, dummy.max_hp - 150.0, 0.001)


func test_crit_rate_past_100_percent_supercrits() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	knight.stats = StatSheet.new()
	knight.stats.add(Stat.CRIT_RATE, 29.0)  # 150%: always a crit, half the time a supercrit
	var tiers: Dictionary[int, int] = {}
	for i: int in 200:
		var hit: Hit = knight.make_hit(100.0, [DamageTag.MELEE], 0.05, Vector3.ZERO, 0.0)
		tiers[hit.crit_tier] = tiers.get(hit.crit_tier, 0) + 1
		assert_almost_eq(hit.damage, 100.0 * pow(1.5, hit.crit_tier), 0.001)
	assert_eq(tiers.keys().size(), 2, "only crits and supercrits")
	assert_between(tiers.get(2, 0), 70, 130, "about half supercrit")


func test_crits_replay_from_the_world_seed() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	knight.stats.add(Stat.CRIT_RATE, 9.0)  # 50%
	var first: Array[int] = []
	for i: int in 20:
		first.append(knight.make_hit(100.0, [DamageTag.MELEE], 0.05, Vector3.ZERO, 0.0).crit_tier)
	var again: CombatWorld = CombatWorld.new()
	again.world_seed = world.world_seed
	add_child_autofree(again)
	var copy: PlayerFighter = PlayerFighter.new()
	copy.setup(KNIGHT, 0)
	again.add_fighter(copy, Vector3.ZERO)
	copy.stats.add(Stat.CRIT_RATE, 9.0)
	var second: Array[int] = []
	for i: int in 20:
		second.append(copy.make_hit(100.0, [DamageTag.MELEE], 0.05, Vector3.ZERO, 0.0).crit_tier)
	assert_eq(second, first)
	assert_true(first.has(0) and first.has(1))


func test_spells_are_magic_and_never_crit() -> void:
	# Magic Missile and Fireball are skills without a weapon: no base crit rate (Q37).
	for skill: ActionSpec in SCHOLAR.skills:
		var spell: ProjectileEffect = skill.effect as ProjectileEffect
		assert_eq(spell.tags, [DamageTag.MAGIC] as Array[StringName], skill.display_name)
		assert_eq(spell.base_crit_rate, 0.0, skill.display_name)


func test_attributes_raise_max_hp_and_mp() -> void:
	var knight: PlayerFighter = _player_with_spread(KNIGHT)
	assert_almost_eq(knight.max_hp, 1030.0, 0.001, "Might 3 as a minor")
	assert_almost_eq(knight.hp, knight.max_hp, 0.001, "starts full")
	var scholar: PlayerFighter = _player_with_spread(SCHOLAR)
	# Spirit 3, Wit 2 and Arcana 4 all raise max MP as minors.
	assert_almost_eq(scholar.max_mp, SCHOLAR.max_mp * 1.09, 0.001)


func test_attack_speed_shortens_everything_but_hit_stop() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	knight.stats = StatSheet.new()
	knight.stats.add(Stat.ATTACK_SPEED, 0.25)
	_dummy(Vector3(0.0, 0.0, -1.5))
	_hold(knight, 1.5, _primary)
	# Wind-up and active 0.45 s become 0.36; each held swing 0.55 + 0.1 hit-stop -> 0.54.
	var expected: Array[float] = [0.36, 0.90, 1.44]
	assert_eq(hit_times.size(), expected.size())
	for i: int in mini(hit_times.size(), expected.size()):
		assert_almost_eq(hit_times[i], expected[i], STEP * 1.01, "hit %d" % i)


func test_shorter_skill_wind_up() -> void:
	var scholar: PlayerFighter = _player(SCHOLAR)
	scholar.stats.add(Stat.SKILL_WIND_UP, 0.5)
	scholar.mp = scholar.max_mp
	_command(scholar, CombatInput.skill_command(2))
	assert_eq(scholar.timeline.spec.display_name, "Fireball")
	_hold(scholar, 0.45, _nothing)
	assert_eq(scholar.timeline.phase, ActionTimeline.Phase.WIND_UP)
	_hold(scholar, 0.1, _nothing)
	assert_ne(scholar.timeline.phase, ActionTimeline.Phase.WIND_UP, "a 1 s wind-up took 0.5 s")


func test_buff_strength_scales_cast_buffs() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	knight.stats.add(Stat.BUFF_STRENGTH, 0.5)
	_command(knight, CombatInput.skill_command(1))
	_hold(knight, 1.0, _nothing)
	assert_almost_eq(knight.current_stats().damage_multiplier([DamageTag.MELEE]), 1.3, 0.0001, "+20% x 1.5")


func test_mp_regen_scales_the_class_way_of_regaining_mp() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	knight.stats.add(Stat.MP_REGEN, 0.5)
	knight.mp = 0.0
	_hold(knight, 0.5, _secondary)
	knight.receive_hit(Hit.new(null, 100.0, Vector3(0.0, 0.0, -2.0), 0.0))
	assert_almost_eq(knight.mp, 4.5, 0.001, "3 MP per block x 1.5")


func test_tag_resistance_on_an_enemy() -> void:
	var def: EnemyDef = EnemyDef.new()
	def.max_hp = 1000.0
	def.resistance = 0.2
	def.tag_resistances = {DamageTag.MAGIC: -0.3}
	var enemy: EnemyFighter = _enemy(def, Vector3(0.0, 0.0, -3.0))
	var sword: Hit = Hit.new(null, 100.0, Vector3.ZERO, 0.0)
	sword.tags = [DamageTag.MELEE]
	assert_almost_eq(enemy.receive_hit(sword).damage, 80.0, 0.001)
	var spell: Hit = Hit.new(null, 100.0, Vector3.ZERO, 0.0)
	spell.tags = [DamageTag.MAGIC]
	assert_almost_eq(enemy.receive_hit(spell).damage, 110.0, 0.001, "weak to magic")


func test_escape_plan_leaps_back_untouchable() -> void:
	var ranger: PlayerFighter = _player(RANGER)
	_command(ranger, CombatInput.skill_command(2))
	_hold(ranger, 0.1, _nothing)
	assert_true(ranger.invulnerable)
	assert_null(ranger.receive_hit(Hit.new(null, 100.0, Vector3(0.0, 0.0, -2.0), 0.0)))
	_hold(ranger, 0.6, _nothing)
	assert_false(ranger.invulnerable)
	assert_almost_eq(ranger.position.z, 6.0, 0.3, "about 6 m backwards")


func test_crossbow_needs_a_reload_after_each_shot() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	_command(knight, CombatInput.SWAP_WEAPON)
	assert_eq(knight.weapon_set_index, 1)
	_hold(knight, 0.2, _primary)
	assert_false(knight.is_loaded(), "fired")
	assert_eq(world.projectiles.size(), 1)
	_hold(knight, 0.5, _primary)
	assert_true(knight.timeline.is_idle(), "can't fire again while empty")
	_hold(knight, 1.1, _secondary)
	assert_true(knight.is_loaded())


func test_apply_poison_charges_attacks() -> void:
	var ranger: PlayerFighter = _player(RANGER)
	var dummy: EnemyFighter = _dummy(Vector3(0.0, 0.0, -1.5))
	_command(ranger, CombatInput.skill_command(1))
	_hold(ranger, 0.8, _nothing)
	_hold(ranger, 0.5, _primary)
	assert_true(dummy.is_poisoned())
	assert_eq(ranger.buffs[0].poison_charges, 9)
	_hold(ranger, 0.5, _nothing)
	var mp: float = ranger.mp
	_command(ranger, CombatInput.skill_command(1))
	_hold(ranger, 0.8, _nothing)
	assert_almost_eq(ranger.mp, mp, 0.5, "no stacking while poisoned: not cast, no MP spent")
	assert_eq(ranger.buffs.size(), 1)


# --- Enemies ---------------------------------------------------------------------------

func test_war_cry_threat_widens_detection() -> void:
	var barbarian: PlayerFighter = _player(BARBARIAN)
	var furious: EnemyFighter = _enemy(furious_def, Vector3(0.0, 0.0, -13.0))
	_hold(barbarian, 0.5, _nothing)
	assert_null(furious.target, "10 m detection at base threat")
	_command(barbarian, CombatInput.skill_command(1))
	_hold(barbarian, 1.0, _nothing)
	assert_eq(furious.target, barbarian, "doubled threat reaches 16 m")


func test_enemies_chase_whoever_hurt_them() -> void:
	var knight: PlayerFighter = _player(KNIGHT)
	var furious: EnemyFighter = _enemy(furious_def, Vector3(0.0, 0.0, -22.0))
	_hold(knight, 0.5, _nothing)
	assert_null(furious.target)
	world.deliver_hit(knight, furious, Hit.new(knight, 10.0, knight.global_position, 0.0))
	_hold(knight, 0.5, _nothing)
	assert_eq(furious.target, knight)


func test_dead_player_respawns() -> void:
	var knight: PlayerFighter = _player(KNIGHT, Vector3(3.0, 0.0, 0.0))
	knight.receive_hit(Hit.new(null, 5000.0, Vector3.ZERO, 0.0))
	assert_true(knight.dead)
	_hold(knight, PlayerFighter.RESPAWN_TIME + 0.1, _nothing)
	assert_false(knight.dead)
	assert_false(knight.aim_locked)
	assert_almost_eq(knight.hp, knight.max_hp, 0.001)
	assert_almost_eq(knight.position.x, 3.0, 0.01)


# --- Helpers ---------------------------------------------------------------------------

## A player with no attribute bonuses, so the D1 rules show their own numbers.
func _player(def: PlayerClassDef, at: Vector3 = Vector3.ZERO) -> PlayerFighter:
	var fighter: PlayerFighter = _player_with_spread(def, at)
	fighter.apply_stats(StatSheet.new())
	fighter.revive(at)
	return fighter


## A player with the class's starting attribute spread, as the game makes them.
func _player_with_spread(def: PlayerClassDef, at: Vector3 = Vector3.ZERO) -> PlayerFighter:
	var fighter: PlayerFighter = PlayerFighter.new()
	fighter.setup(def, 0)
	fighter.spawn_point = at
	world.add_fighter(fighter, at)
	return fighter


func _enemy(def: EnemyDef, at: Vector3) -> EnemyFighter:
	var enemy: EnemyFighter = EnemyFighter.new()
	enemy.setup(def, Seeds.make_rng(3))
	enemy.spawn_point = at
	world.add_fighter(enemy, at)
	return enemy


## A stationary enemy that never attacks.
func _dummy(at: Vector3) -> EnemyFighter:
	var def: EnemyDef = EnemyDef.new()
	def.display_name = "Dummy"
	def.max_hp = 100000.0
	def.move_speed = 0.0
	return _enemy(def, at)


## Steps the world for `seconds`, giving the player a fresh input each tick.
func _hold(player: PlayerFighter, seconds: float, configure: Callable) -> void:
	for i: int in roundi(seconds / STEP):
		var input: CombatInput = CombatInput.new()
		configure.call(input)
		player.apply_input(input)
		world.step(STEP)


## One tick with a single command.
func _command(player: PlayerFighter, command: StringName) -> void:
	var input: CombatInput = CombatInput.new()
	input.commands.append(command)
	player.apply_input(input)
	world.step(STEP)


func _primary(input: CombatInput) -> void:
	input.primary = true


func _secondary(input: CombatInput) -> void:
	input.secondary = true


func _nothing(_input: CombatInput) -> void:
	pass


func _on_hit_landed(result: HitResult) -> void:
	if not result.periodic:
		hit_times.append(world.time)
	results.append(result)
