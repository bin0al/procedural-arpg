extends GutTest
## Enemy AI (E7, Q28): noticing by threat, witnessed deaths alerting the party, losing
## interest as threat decays, spreading around a target and walking the navmesh.

const STEP: float = 1.0 / 60.0
const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")
const RANGER: PlayerClassDef = preload("res://data/combat/classes/ranger.tres")

var furious_def: EnemyDef = EnemyDef.load_id("furious_soul")
var world: CombatWorld


func before_each() -> void:
	world = CombatWorld.new()
	world.world_seed = 11
	add_child_autofree(world)


# --- Noticing --------------------------------------------------------------------------

func test_a_witnessed_death_alerts_the_whole_party() -> void:
	var knight: PlayerFighter = _player(KNIGHT, Vector3.ZERO)
	var ranger: PlayerFighter = _player(RANGER, Vector3(3.0, 0.0, 0.0))
	var witness: EnemyFighter = _enemy(_rooted(), Vector3(0.0, 0.0, -14.0))
	var victim: EnemyFighter = _enemy(_rooted(), Vector3(2.0, 0.0, -14.0))
	var far: EnemyFighter = _enemy(_rooted(), Vector3(0.0, 0.0, -40.0))
	_wait(0.5)
	assert_null(witness.target, "14 m is past base detection")
	world.deliver_hit(knight, victim, Hit.new(knight, 5000.0, knight.global_position, 0.0))
	_wait(0.5)
	assert_almost_eq(witness.threat_toward(knight), ThreatRules.DEATH_THREAT, 0.001)
	assert_almost_eq(witness.threat_toward(ranger), ThreatRules.DEATH_THREAT, 0.001, "the whole party")
	assert_not_null(witness.target, "the death widened its detection")
	assert_eq(far.threat_toward(knight), 0.0, "too far to see it")
	assert_null(far.target)


func test_a_death_out_of_sight_alerts_nobody() -> void:
	var knight: PlayerFighter = _player(KNIGHT, Vector3.ZERO)
	var bystander: EnemyFighter = _enemy(_rooted(), Vector3(0.0, 0.0, -14.0))
	var victim: EnemyFighter = _enemy(_rooted(), Vector3(0.0, 0.0, -14.0 - ThreatRules.WITNESS_RADIUS - 1.0))
	world.deliver_hit(knight, victim, Hit.new(knight, 5000.0, knight.global_position, 0.0))
	_wait(0.5)
	assert_eq(bystander.threat_toward(knight), 0.0)
	assert_null(bystander.target)


func test_a_hit_from_afar_makes_it_aware_of_the_attacker() -> void:
	var knight: PlayerFighter = _player(KNIGHT, Vector3.ZERO)
	var enemy: EnemyFighter = _enemy(_rooted(), Vector3(0.0, 0.0, -30.0))
	world.deliver_hit(knight, enemy, Hit.new(knight, 10.0, knight.global_position, 0.0))
	_wait(1.0)
	assert_eq(enemy.target, knight)


# --- Losing interest -------------------------------------------------------------------

func test_threat_decays_until_it_loses_interest() -> void:
	var knight: PlayerFighter = _player(KNIGHT, Vector3.ZERO)
	var enemy: EnemyFighter = _enemy(_rooted(), Vector3(0.0, 0.0, -24.0))
	world.deliver_hit(knight, enemy, Hit.new(knight, 10.0, knight.global_position, 0.0))
	_wait(ThreatRules.THREAT_HOLD - 0.5)
	assert_eq(enemy.target, knight, "threat holds at first")
	_wait(ThreatRules.THREAT_HALF_LIFE * 4.0)
	assert_null(enemy.target, "lost interest once its leash no longer reached")
	assert_lt(enemy.hp, enemy.max_hp, "it keeps its damage")


func test_fighting_nearby_keeps_its_threat_up() -> void:
	var knight: PlayerFighter = _player(KNIGHT, Vector3.ZERO)
	var enemy: EnemyFighter = _enemy(_rooted(), Vector3(0.0, 0.0, -24.0))
	var neighbour: EnemyFighter = _enemy(_rooted(), Vector3(3.0, 0.0, -24.0))
	world.deliver_hit(knight, enemy, Hit.new(knight, 10.0, knight.global_position, 0.0))
	var held: float = enemy.threat_toward(knight)
	for second: int in roundi(ThreatRules.THREAT_HOLD + ThreatRules.THREAT_HALF_LIFE * 4.0):
		world.deliver_hit(knight, neighbour, Hit.new(knight, 1.0, knight.global_position, 0.0))
		_wait(1.0)
	assert_almost_eq(enemy.threat_toward(knight), held, 0.001, "no decay while the knight fights beside it")
	assert_eq(enemy.target, knight)


func test_it_goes_home_when_its_target_escapes() -> void:
	var knight: PlayerFighter = _player(KNIGHT, Vector3(0.0, 0.0, -6.0))
	var home: Vector3 = Vector3(0.0, 0.0, -14.0)
	var enemy: EnemyFighter = _enemy(furious_def, home)
	world.deliver_hit(knight, enemy, Hit.new(knight, 10.0, knight.global_position, 0.0))
	_wait(1.0)
	assert_eq(enemy.target, knight)
	assert_gt(enemy.flat_distance_to(_marker(home)), 3.0, "it gave chase")
	knight.position = Vector3(0.0, 0.0, 120.0)
	_wait(10.0)
	assert_null(enemy.target)
	assert_lt(enemy.flat_distance_to(_marker(home)), EnemyFighter.HOME_TOLERANCE + 0.2, "back home")
	assert_lt(enemy.hp, enemy.max_hp, "still hurt")


# --- Moving ----------------------------------------------------------------------------

func test_a_crowd_spreads_around_its_target() -> void:
	var knight: PlayerFighter = _player(KNIGHT, Vector3.ZERO)
	knight.invulnerable = true
	var crowd: Array[EnemyFighter] = []
	for i: int in 5:
		crowd.append(_enemy(furious_def, Vector3(0.05 * i, 0.0, -6.0 - 0.05 * i)))
	_wait(3.0)
	var spread: float = 0.0
	for a: EnemyFighter in crowd:
		assert_lt(a.flat_distance_to(knight), furious_def.attack_range + knight.body_radius + 0.6, "in reach")
		for b: EnemyFighter in crowd:
			spread = maxf(spread, a.flat_distance_to(b))
	assert_gt(spread, 1.5, "fanned out around the knight rather than queued behind each other")


func test_it_walks_around_a_wall_through_a_gap() -> void:
	# A wall at x = 10 across the room, open only at y = 6..7.
	var map: RegionMap = RegionMap.new()
	map.size = Vector2i(24, 14)
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	map.tile_ids = PackedStringArray(["floor", "wall"])
	map.walkable_codes = PackedByteArray([0, 1, 0])
	for y: int in map.size.y:
		for x: int in map.size.x:
			var edge: bool = x == 0 or y == 0 or x == map.size.x - 1 or y == map.size.y - 1
			map.codes.append(2 if edge or (x == 10 and y != 6 and y != 7) else 1)
			map.heights.append(0)
	var view: RegionView = RegionView.build(map, TileRegistry.new())
	add_child_autofree(view)
	var navigation: RegionNavigation = RegionNavigation.create(view)
	add_child_autofree(navigation)
	world.terrain = map
	world.navigation = navigation
	var knight: PlayerFighter = _player(KNIGHT, Vector3(15.5, 0.0, 2.5))
	knight.invulnerable = true
	var enemy: EnemyFighter = _enemy(furious_def, Vector3(5.5, 0.0, 2.5))
	world.deliver_hit(knight, enemy, Hit.new(knight, 1.0, knight.global_position, 0.0))
	_wait(5.0)
	assert_gt(enemy.position.x, 10.5, "through the gap, not stuck against the wall")
	assert_lt(enemy.flat_distance_to(knight), 2.5)


# --- Helpers ---------------------------------------------------------------------------

## The Furious Soul, rooted: it can still turn and notice, but never closes in.
func _rooted() -> EnemyDef:
	var def: EnemyDef = furious_def.duplicate() as EnemyDef
	def.move_speed = 0.0
	return def


func _player(def: PlayerClassDef, at: Vector3) -> PlayerFighter:
	var fighter: PlayerFighter = PlayerFighter.new()
	fighter.setup(def, 0)
	fighter.spawn_point = at
	world.add_fighter(fighter, at)
	return fighter


func _enemy(def: EnemyDef, at: Vector3) -> EnemyFighter:
	var enemy: EnemyFighter = EnemyFighter.new()
	enemy.setup(def, Seeds.make_rng(world.fighters.size()))
	enemy.spawn_point = at
	world.add_fighter(enemy, at)
	return enemy


func _marker(at: Vector3) -> Node3D:
	var node: Node3D = Node3D.new()
	add_child_autofree(node)
	node.position = at
	return node


## Steps the world with every player standing still.
func _wait(seconds: float) -> void:
	for i: int in roundi(seconds / STEP):
		for player: PlayerFighter in world.players():
			player.apply_input(CombatInput.new())
		world.step(STEP)
