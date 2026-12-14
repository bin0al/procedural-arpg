class_name EnemyFighter
extends Fighter
## An enemy (docs/content/enemies/). Waits where it spawned until a character comes
## within its threat-based detection range, then fights whoever has the most threat
## for it, and goes home once its threat has decayed and nobody is in reach (Q28). Its
## first attack after moving waits a random delay so a group never strikes in lockstep.
## Walks along the region's navmesh, and spreads around its target instead of stacking
## on its allies. All AI runs on the host (Q1).

const RETARGET_INTERVAL: float = 0.25
## Turn rate while winding up an attack, so players can step around it.
const WIND_UP_TURN_RATE: float = 3.0
const TURN_RATE: float = 8.0
const HOME_TOLERANCE: float = 1.0
const HOME_SPEED: float = 0.6
## Seconds between path queries while it keeps walking somewhere.
const PATH_INTERVAL: float = 0.5
## A goal that moves further than this from the path's end gets a new path at once.
const PATH_GOAL_SLACK: float = 1.5
## Closer than this to where it's going, it walks straight there.
const DIRECT_RANGE: float = 2.5
## A waypoint counts as reached within this distance.
const WAYPOINT_REACHED: float = 0.6
## Allies closer than both radii plus this push it aside.
const SPREAD_GAP: float = 0.8
const SPREAD_WEIGHT: float = 1.2
## Being hit makes it aware of its attacker out to this much past where they stand (in
## detection range, so twice this once engaged).
const AWARE_MARGIN: float = 1.0

var def: EnemyDef
## Its region's level (Q40): sets the XP it gives and scales its HP and damage.
var level: int = 1
var spawn_point: Vector3 = Vector3.ZERO
var target: PlayerFighter = null
var stun_left: float = 0.0

var _rng: RandomNumberGenerator
## Threat toward each player character (instance id), and seconds it holds before
## decaying (ThreatRules).
var _threat: Dictionary[int, float] = {}
var _hold: Dictionary[int, float] = {}
var _retarget_left: float = 0.0
## Random wait before the next attack; negative when none is pending.
var _attack_delay: float = -1.0
var _in_attack_stance: bool = false
var _path: PackedVector3Array = PackedVector3Array()
var _path_index: int = 0
var _path_goal: Vector3 = Vector3.ZERO
var _path_left: float = 0.0


func write_state(out: StreamPeerBuffer, for_owner: bool = true) -> void:
	super.write_state(out, for_owner)
	NetCodec.put_half(out, maxf(stun_left, 0.0))


func read_state(data: StreamPeerBuffer) -> void:
	super.read_state(data)
	stun_left = NetCodec.get_half(data)


## `enemy_level` scales its HP and damage by ProgressionTable.enemy_factor (a proposed
## placeholder: +10% of its base per level).
func setup(enemy: EnemyDef, rng: RandomNumberGenerator, enemy_level: int = 1) -> void:
	def = enemy
	_rng = rng
	level = maxi(enemy_level, 1)
	team = Fighter.Team.ENEMIES
	display_name = enemy.display_name
	var growth: float = ProgressionTable.shared().enemy_factor(level)
	max_hp = enemy.max_hp * growth
	hp = max_hp
	stats = StatSheet.new()
	stats.add(Stat.DAMAGE, growth - 1.0)
	armour = [ReductionLayer.new(enemy.resistance, enemy.tag_resistances)]
	move_speed = enemy.move_speed
	turn_rate = TURN_RATE
	setup_body(enemy.body_radius, enemy.body_height, Fighter.LAYER_ENEMIES,
		Fighter.LAYER_WORLD | Fighter.LAYER_BARRIER | Fighter.LAYER_PLAYERS | Fighter.LAYER_ENEMIES)


func action_specs() -> Array[ActionSpec]:
	var specs: Array[ActionSpec] = [def.attack]
	return specs


func guard_specs() -> Array[GuardSpec]:
	var guards: Array[GuardSpec] = []
	if def.guard != null:
		guards.append(def.guard)
	return guards


## This enemy's own threat toward `player`, on top of the player's threat().
func threat_toward(player: PlayerFighter) -> float:
	return _threat.get(player.get_instance_id(), 0.0)


## The threat that sets how far this enemy notices `player`. A downed player's own
## threat (threat()) and this enemy's toward them both drop sharply (Q39), so most
## enemies turn to teammates still standing.
func total_threat(player: PlayerFighter) -> float:
	var own: float = threat_toward(player)
	if player.downed:
		own *= DownRules.shared().downed_threat
	return player.threat() + own


## A revived player's threat starts again from nothing (Q39).
func forget(player: PlayerFighter) -> void:
	var id: int = player.get_instance_id()
	_threat.erase(id)
	_hold.erase(id)
	if target == player:
		target = null
		_retarget_left = 0.0


func add_threat(player: PlayerFighter, amount: float) -> void:
	var id: int = player.get_instance_id()
	_threat[id] = _threat.get(id, 0.0) + amount
	_hold[id] = ThreatRules.THREAT_HOLD


func on_parried(_by: Fighter) -> void:
	if def.stun_when_parried > 0.0:
		cancel_action()
		stun_left = def.stun_when_parried
		guard = null


## Every death it witnesses raises its threat toward the whole party.
func on_ally_died(fallen: Fighter) -> void:
	if replica or world == null or flat_distance_to(fallen) > ThreatRules.WITNESS_RADIUS:
		return
	for player: PlayerFighter in world.players():
		if not player.dead:
			add_threat(player, ThreatRules.DEATH_THREAT)


## A character fighting near it keeps its threat toward them from decaying.
func on_ally_hit(result: HitResult, attacker: Fighter) -> void:
	var player: PlayerFighter = attacker as PlayerFighter
	if replica or player == null or flat_distance_to(result.target) > ThreatRules.WITNESS_RADIUS:
		return
	var id: int = player.get_instance_id()
	if _threat.has(id):
		_hold[id] = ThreatRules.THREAT_HOLD


func _on_hit_taken(hit: Hit, result: HitResult) -> void:
	_hurt_by(hit.attacker as PlayerFighter, result.damage)


func on_periodic_damage(result: HitResult, source: Fighter) -> void:
	_hurt_by(source as PlayerFighter, result.damage)


func _hurt_by(attacker: PlayerFighter, damage: float) -> void:
	if attacker == null or replica:
		return
	add_threat(attacker, damage * ThreatRules.THREAT_PER_DAMAGE)
	# Being hit always makes it aware of its attacker: enough threat that its leash
	# reaches them from here.
	var reach: float = flat_distance_to(attacker) / ThreatRules.LEASH_FACTOR + AWARE_MARGIN
	var needed: float = ThreatRules.threat_to_detect(reach) - attacker.threat()
	var id: int = attacker.get_instance_id()
	_threat[id] = maxf(_threat[id], needed)
	if target == null:
		target = attacker
		_retarget_left = RETARGET_INTERVAL


func _think(dt: float) -> void:
	_decay_threat(dt)
	_path_left -= dt
	if stun_left > 0.0:
		stun_left -= dt
		_desired_move = Vector3.ZERO
		_desired_facing = Vector3.ZERO
		guard = null
		return
	_retarget_left -= dt
	if _retarget_left <= 0.0:
		_retarget_left = RETARGET_INTERVAL
		_pick_target()
	if target != null and target.dead:
		target = null
	if target == null:
		_go_home()
	else:
		_fight(dt)
	if def.guard != null and timeline.is_idle():
		if guard == null:
			guard = def.guard
			guard_started_at = world.time
	else:
		guard = null


func _decay_threat(dt: float) -> void:
	if _threat.is_empty():
		return
	var forgotten: Array[int] = []
	for id: int in _threat:
		var hold: float = _hold.get(id, 0.0)
		if hold > 0.0:
			_hold[id] = hold - dt
			continue
		var value: float = ThreatRules.decay(_threat[id], dt)
		if value < ThreatRules.THREAT_FLOOR:
			forgotten.append(id)
		else:
			_threat[id] = value
	for id: int in forgotten:
		_threat.erase(id)
		_hold.erase(id)


func _pick_target() -> void:
	var best: PlayerFighter = null
	var best_score: float = -INF
	for player: PlayerFighter in world.players():
		if player.dead:
			continue
		var distance: float = flat_distance_to(player)
		var threat: float = total_threat(player)
		var engaged: bool = player == target
		if distance > ThreatRules.awareness_radius(threat, engaged):
			continue
		var score: float = ThreatRules.target_score(threat, distance, engaged)
		if score > best_score:
			best_score = score
			best = player
	target = best


func _go_home() -> void:
	_in_attack_stance = false
	var offset: Vector3 = spawn_point - global_position
	offset.y = 0.0
	if offset.length() > HOME_TOLERANCE:
		var direction: Vector3 = _direction_to(spawn_point)
		_desired_move = direction * HOME_SPEED
		_desired_facing = direction
	else:
		_desired_move = Vector3.ZERO
		_desired_facing = Vector3.ZERO
		_path.clear()


func _fight(dt: float) -> void:
	var offset: Vector3 = target.global_position - global_position
	offset.y = 0.0
	var distance: float = offset.length()
	var toward: Vector3 = offset / distance if distance > 0.001 else facing
	_desired_facing = toward
	turn_rate = WIND_UP_TURN_RATE if timeline.phase == ActionTimeline.Phase.WIND_UP else TURN_RATE
	var spread: Vector3 = _spread() * SPREAD_WEIGHT
	var in_range: bool = false
	if def.behaviour == EnemyDef.Behaviour.KEEP_DISTANCE:
		in_range = distance <= def.attack_range
		if distance > def.preferred_range + 1.0:
			_desired_move = _direction_to(target.global_position) + spread
		elif distance < def.retreat_range:
			_desired_move = -toward * 0.6 + spread
		else:
			_desired_move = _sideways(spread, toward)
	else:
		in_range = distance <= def.attack_range + target.body_radius
		if in_range:
			_desired_move = _sideways(spread, toward)
		else:
			_desired_move = _direction_to(target.global_position) + spread
	_desired_move = _desired_move.limit_length(1.0)
	if not in_range:
		if timeline.is_idle():
			_in_attack_stance = false
		return
	if not timeline.is_idle():
		return
	if not _in_attack_stance:
		_in_attack_stance = true
		_attack_delay = _rng.randf_range(0.0, def.first_attack_delay_max)
	if _attack_delay > 0.0:
		_attack_delay -= dt
		return
	guard = null
	start_action(def.attack)


## The unit direction to walk toward `goal`: along a navmesh path in a region, straight
## on flat ground or once close.
func _direction_to(goal: Vector3) -> Vector3:
	var offset: Vector3 = goal - global_position
	offset.y = 0.0
	var straight: Vector3 = offset.normalized() if offset.length_squared() > 0.000001 else Vector3.ZERO
	if world.navigation == null or offset.length() <= DIRECT_RANGE:
		return straight
	if _path.is_empty() or _path_left <= 0.0 or goal.distance_to(_path_goal) > PATH_GOAL_SLACK:
		_path = world.navigation.path(def.size_class, global_position, goal)
		_path_index = 0
		_path_goal = goal
		_path_left = PATH_INTERVAL
	while _path_index < _path.size():
		var step: Vector3 = _path[_path_index] - global_position
		step.y = 0.0
		if step.length() > WAYPOINT_REACHED:
			return step.normalized()
		_path_index += 1
	return straight


## A push away from allies that are too close, stronger the closer they are.
func _spread() -> Vector3:
	var push: Vector3 = Vector3.ZERO
	for other: Fighter in world.fighters:
		if other == self or other.dead or other.team != team:
			continue
		var offset: Vector3 = global_position - other.global_position
		offset.y = 0.0
		var reach: float = body_radius + other.body_radius + SPREAD_GAP
		var distance: float = offset.length()
		if distance >= reach:
			continue
		var away: Vector3 = offset / distance if distance > 0.001 else facing.cross(Vector3.UP)
		push += away * (1.0 - distance / reach)
	return push


## `push` without the part that would carry it away from its target, so a crowd fans
## out around the target rather than backing off.
func _sideways(push: Vector3, toward: Vector3) -> Vector3:
	var along: float = push.dot(toward)
	return push - toward * along if along < 0.0 else push
