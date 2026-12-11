class_name EnemyFighter
extends Fighter
## A prototype spirit (docs/content/enemies/). Waits where it spawned until a character
## comes within its threat-based detection range, then picks the character with the most
## threat for it and fights. Its first attack after moving waits a random delay so a
## group never strikes in lockstep. All AI runs on the host (Q1).

const RETARGET_INTERVAL: float = 0.25
## Turn rate while winding up an attack, so players can step around it.
const WIND_UP_TURN_RATE: float = 3.0
const TURN_RATE: float = 8.0
const HOME_TOLERANCE: float = 1.0

var def: EnemyDef
var spawn_point: Vector3 = Vector3.ZERO
var target: PlayerFighter = null
var stun_left: float = 0.0

var _rng: RandomNumberGenerator
## Personal threat per player character (instance id), from damage they dealt it.
var _personal_threat: Dictionary[int, float] = {}
var _retarget_left: float = 0.0
## Random wait before the next attack; negative when none is pending.
var _attack_delay: float = -1.0
var _in_attack_stance: bool = false


func write_state(out: StreamPeerBuffer, for_owner: bool = true) -> void:
	super.write_state(out, for_owner)
	NetCodec.put_half(out, maxf(stun_left, 0.0))


func read_state(data: StreamPeerBuffer) -> void:
	super.read_state(data)
	stun_left = NetCodec.get_half(data)


func setup(enemy: EnemyDef, rng: RandomNumberGenerator) -> void:
	def = enemy
	_rng = rng
	team = Fighter.Team.ENEMIES
	display_name = enemy.display_name
	max_hp = enemy.max_hp
	hp = enemy.max_hp
	base_defense = enemy.defense
	move_speed = enemy.move_speed
	turn_rate = TURN_RATE
	setup_body(enemy.body_radius, enemy.body_height, Fighter.LAYER_ENEMIES,
		Fighter.LAYER_WORLD | Fighter.LAYER_PLAYERS | Fighter.LAYER_ENEMIES)


func action_specs() -> Array[ActionSpec]:
	var specs: Array[ActionSpec] = [def.attack]
	return specs


func guard_specs() -> Array[GuardSpec]:
	var guards: Array[GuardSpec] = []
	if def.guard != null:
		guards.append(def.guard)
	return guards


func personal_threat(player: PlayerFighter) -> float:
	return _personal_threat.get(player.get_instance_id(), 0.0)


func on_parried(_by: Fighter) -> void:
	if def.stun_when_parried > 0.0:
		cancel_action()
		stun_left = def.stun_when_parried
		guard = null


func _on_hit_taken(hit: Hit, result: HitResult) -> void:
	var attacker: PlayerFighter = hit.attacker as PlayerFighter
	if attacker != null:
		var id: int = attacker.get_instance_id()
		_personal_threat[id] = _personal_threat.get(id, 0.0) + result.damage * ThreatRules.THREAT_PER_DAMAGE
		if target == null:
			_retarget_left = 0.0


func _think(dt: float) -> void:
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


func _pick_target() -> void:
	var best: PlayerFighter = null
	var best_score: float = -INF
	for player: PlayerFighter in world.players():
		if player.dead:
			continue
		var distance: float = flat_distance_to(player)
		var personal: float = personal_threat(player)
		var engaged: bool = player == target
		if distance > ThreatRules.awareness_radius(player.threat(), engaged, personal):
			continue
		var score: float = ThreatRules.target_score(player.threat(), personal, distance, engaged)
		if score > best_score:
			best_score = score
			best = player
	if best == null:
		_personal_threat.clear()
	target = best


func _go_home() -> void:
	_in_attack_stance = false
	var offset: Vector3 = spawn_point - global_position
	offset.y = 0.0
	if offset.length() > HOME_TOLERANCE:
		_desired_move = offset.normalized() * 0.6
		_desired_facing = offset.normalized()
	else:
		_desired_move = Vector3.ZERO
		_desired_facing = Vector3.ZERO


func _fight(dt: float) -> void:
	var offset: Vector3 = target.global_position - global_position
	offset.y = 0.0
	var distance: float = offset.length()
	var toward: Vector3 = offset / distance if distance > 0.001 else facing
	_desired_facing = toward
	turn_rate = WIND_UP_TURN_RATE if timeline.phase == ActionTimeline.Phase.WIND_UP else TURN_RATE
	var in_range: bool = false
	if def.behaviour == EnemyDef.Behaviour.KEEP_DISTANCE:
		in_range = distance <= def.attack_range
		if distance > def.preferred_range + 1.0:
			_desired_move = toward
		elif distance < def.retreat_range:
			_desired_move = -toward * 0.6
		else:
			_desired_move = Vector3.ZERO
	else:
		in_range = distance <= def.attack_range + target.body_radius
		_desired_move = Vector3.ZERO if in_range else toward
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
