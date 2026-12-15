class_name Fighter
extends CharacterBody3D
## Shared simulation for anything that fights: health and MP, facing, one timed action
## at a time, guarding, buffs, poison and hit-stop. CombatWorld steps every fighter in a
## fixed order; subclasses decide what to do in _think(). Presentation (FighterView)
## only reads this state.

signal hit_taken(result: HitResult)
signal died(fighter: Fighter)

enum Team { PLAYERS, ENEMIES }

const LAYER_WORLD: int = 1
const LAYER_PLAYERS: int = 2
const LAYER_ENEMIES: int = 4
## Keeps fighters out of low tiles (water) without blocking sight, aim or projectiles,
## which only test LAYER_WORLD.
const LAYER_BARRIER: int = 8
## Metres per second per second toward the wanted velocity.
const ACCELERATION: float = 45.0
const POISON_TICK: float = 0.5
## Projectiles fly at about chest height.
const AIM_HEIGHT: float = 1.0
## Collisions resolved per step when sliding along walls and bodies.
const MAX_SLIDES: int = 4

var world: CombatWorld
## The session's id for this fighter on every peer (0 until the host assigns one).
var net_id: int = 0
## A client-side copy of a fighter the host simulates: never stepped by the world, and
## takes its state from snapshots (GameSession). It keeps its collision layer, so a
## client's predicted character bumps into it, but collides with nothing itself.
var replica: bool = false
## Latest replicated position, facing and velocity. GameSession interpolates replicas
## between them, and rewinds a predicted character to them.
var net_position: Vector3 = Vector3.ZERO
var net_facing: Vector3 = Vector3.FORWARD
var net_velocity: Vector3 = Vector3.ZERO
## Where to draw the fighter relative to its position: presentation only. GameSession
## sets it when a snapshot corrects a predicted character, then eases it to zero, so the
## correction glides instead of snapping.
var render_offset: Vector3 = Vector3.ZERO
var team: Team = Team.PLAYERS
var display_name: String = ""
var body_radius: float = 0.4
var body_height: float = 1.8
var max_hp: float = 100.0
var hp: float = 100.0
var max_mp: float = 0.0
var mp: float = 0.0
## Standing damage reduction (Q37): a player's armour, an enemy's inherent resistance.
## Buffs, the current action and a guard add their own layers per hit.
var armour: Array[ReductionLayer] = []
var move_speed: float = 6.0
## Radians per second.
var turn_rate: float = 14.0
## Unit vector on the ground plane.
var facing: Vector3 = Vector3.FORWARD
var dead: bool = false
var timeline: ActionTimeline = ActionTimeline.new()
## The guard in use while guarding, otherwise null.
var guard: GuardSpec = null:
	set(value):
		if value == guard:
			return
		if guard != null:
			_previous_guard = guard
			_previous_guard_from = guard_seen_at
			_previous_guard_until = view_time()
		guard = value
		if value != null:
			guard_seen_at = view_time()
## The host time the defender saw when the current guard went up (view_time()). For
## the host's own fighters that is when it went up; for a remote player, what their
## screen showed. Blocks and parries are judged against it.
var guard_seen_at: float = 0.0
## Seconds the host holds hits on this fighter before resolving them, so a remote
## player's block can arrive first (GameSession sets it from their lag; 0 = at once).
var hit_delay: float = 0.0
## World time the current guard went up, for parry timing.
var guard_started_at: float = 0.0
var hit_stop_left: float = 0.0
var invulnerable: bool = false
var buffs: Array[Buff] = []
## Stat bonuses from attributes and the class (Q37), without buffs: current_stats()
## adds those. Enemies have none.
var stats: StatSheet = StatSheet.new()

## Wanted movement, length 0..1, and wanted facing (zero keeps the current one).
var _desired_move: Vector3 = Vector3.ZERO
var _desired_facing: Vector3 = Vector3.ZERO
var _leap_velocity: Vector3 = Vector3.ZERO
var _leaping: bool = false
var _poison_dps: float = 0.0
var _poison_left: float = 0.0
var _poison_tick: float = 0.0
var _poisoner: Fighter = null
var _cooldowns: Dictionary[ActionSpec, float] = {}
## The guard before the current one, and when the defender saw it go up and down: a
## held hit may have landed while it was up.
var _previous_guard: GuardSpec = null
var _previous_guard_from: float = 0.0
var _previous_guard_until: float = 0.0
var _alive_layer: int = 0
var _alive_mask: int = 0


func setup_body(radius: float, height: float, layer: int, mask: int) -> void:
	body_radius = radius
	body_height = height
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_alive_layer = layer
	_alive_mask = mask
	collision_layer = layer
	collision_mask = mask
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = radius
	shape.height = maxf(height, radius * 2.0)
	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.shape = shape
	collider.position = Vector3(0.0, height * 0.5, 0.0)
	add_child(collider)


## Turns this fighter into a replica (see `replica`). Call after setup.
func make_replica() -> void:
	replica = true
	_alive_mask = 0
	collision_mask = 0


## The actions and guards this fighter can use, in a fixed order: replication names
## them by index into these lists.
func action_specs() -> Array[ActionSpec]:
	return []


func guard_specs() -> Array[GuardSpec]:
	return []


## Writes the state presentation reads (GameSession snapshots). read_state() must read
## exactly what this writes; subclasses append their own fields after calling super.
func write_state(out: StreamPeerBuffer, _for_owner: bool = true) -> void:
	NetCodec.put_coord(out, position.x)
	NetCodec.put_coord(out, position.z)
	NetCodec.put_direction(out, facing)
	NetCodec.put_half(out, velocity.x)
	NetCodec.put_half(out, velocity.z)
	NetCodec.put_half(out, hp)
	NetCodec.put_half(out, mp)
	var flags: int = 0
	if dead:
		flags |= 1
	if invulnerable:
		flags |= 2
	if is_poisoned():
		flags |= 4
	if _leaping:
		flags |= 8
	if hit_stop_left > 0.0:
		flags |= 16
	out.put_u8(flags)
	# Fields that don't apply (no action, no guard, no hit-stop) are left out.
	out.put_u8(timeline.phase)
	if timeline.phase != ActionTimeline.Phase.IDLE:
		out.put_u8(action_specs().find(timeline.spec) + 1)
		NetCodec.put_half(out, timeline.elapsed)
	out.put_u8(guard_specs().find(guard) + 1 if guard != null else 0)
	if guard != null:
		NetCodec.put_half(out, guard_age())
	if hit_stop_left > 0.0:
		NetCodec.put_half(out, hit_stop_left)


func read_state(data: StreamPeerBuffer) -> void:
	net_position = Vector3(NetCodec.get_coord(data), 0.0, NetCodec.get_coord(data))
	if world != null:
		net_position.y = world.ground_at(net_position.x, net_position.z)
	net_facing = NetCodec.get_direction(data)
	net_velocity = Vector3(NetCodec.get_half(data), 0.0, NetCodec.get_half(data))
	hp = NetCodec.get_half(data)
	mp = NetCodec.get_half(data)
	var flags: int = data.get_u8()
	dead = (flags & 1) != 0
	invulnerable = (flags & 2) != 0
	_poison_left = 1.0 if (flags & 4) != 0 else 0.0
	_leaping = (flags & 8) != 0
	var phase: int = data.get_u8()
	var spec: ActionSpec = null
	var elapsed: float = 0.0
	if phase != ActionTimeline.Phase.IDLE:
		spec = _from_table(action_specs(), data.get_u8())
		elapsed = NetCodec.get_half(data)
	if spec == null:
		timeline.cancel()
	else:
		timeline.spec = spec
		timeline.phase = phase as ActionTimeline.Phase
		timeline.elapsed = elapsed
	guard = _from_table(guard_specs(), data.get_u8())
	var age: float = NetCodec.get_half(data) if guard != null else 0.0
	guard_started_at = (world.time if world != null else 0.0) - age
	hit_stop_left = NetCodec.get_half(data) if (flags & 16) != 0 else 0.0


static func _from_table(table: Array, index: int) -> Variant:
	return table[index - 1] if index >= 1 and index <= table.size() else null


## One fixed simulation step. Called by CombatWorld.
func sim_step(dt: float) -> void:
	if dead:
		_dead_step(dt)
		return
	_tick_effects(dt)
	if dead:
		return
	if hit_stop_left > 0.0:
		hit_stop_left = maxf(hit_stop_left - dt, 0.0)
		velocity = Vector3.ZERO
		return
	_think(dt)
	var leftover: float = timeline.advance(dt, _on_active_begin, _on_active_release)
	if leftover >= 0.0:
		_on_action_finished()
		if not timeline.is_idle() and timeline.advance(leftover, _on_active_begin, _on_active_release) >= 0.0:
			_on_action_finished()
	_turn(dt)
	_move(dt)


## Starts an action if the fighter is free and can pay for it.
func start_action(spec: ActionSpec, skip_wind_up: bool = false) -> bool:
	if spec == null or dead or not timeline.is_idle() or guard != null:
		return false
	if mp < spec.mp_cost or cooldown_left(spec) > 0.0:
		return false
	if spec.effect != null and not spec.effect.can_start(self):
		return false
	if spec.cooldown > 0.0:
		_cooldowns[spec] = spec.cooldown
	timeline.start(spec, skip_wind_up and spec.held_repeat_skips_wind_up)
	timeline.rate = _attack_rate(spec)
	timeline.wind_up_rate = _wind_up_rate(spec)
	return true


func cancel_action() -> void:
	timeline.cancel()
	end_leap()


func cooldown_left(spec: ActionSpec) -> float:
	return _cooldowns.get(spec, 0.0)


## Every layer a hit passes through now (Q37), with `guard_layer` (a block or parry)
## last if there is one. Layers multiply, so their order doesn't matter.
func reduction_layers(guard_layer: ReductionLayer = null) -> Array[ReductionLayer]:
	var layers: Array[ReductionLayer] = armour.duplicate()
	for buff: Buff in buffs:
		if buff.damage_reduction != 0.0:
			layers.append(ReductionLayer.new(buff.damage_reduction))
	if not timeline.is_idle() and timeline.spec.defense_change != 0.0:
		layers.append(ReductionLayer.new(timeline.spec.defense_change))
	if guard_layer != null:
		layers.append(guard_layer)
	return layers


## Seconds after raising `guard` in which a block is a parry, after PARRY_WINDOW.
func parry_window(guard_spec: GuardSpec) -> float:
	return guard_spec.parry_window * stats.multiplier(Stat.PARRY_WINDOW)


## The stat sheet with active buffs added.
func current_stats() -> StatSheet:
	var sheet: StatSheet = stats.copy()
	for buff: Buff in buffs:
		sheet.add(Stat.DAMAGE, buff.attack_bonus)
	return sheet


## A hit this fighter deals: `base_damage` scaled by its bonuses for `tags`, and a crit
## rolled from `base_crit_rate` (Q37). Each crit tier applies the crit damage again.
func make_hit(base_damage: float, tags: Array[StringName], base_crit_rate: float, source: Vector3, stop: float) -> Hit:
	return _make_hit(base_damage, tags, base_crit_rate, source, stop, 0.0)


## make_hit() with `crit_damage_bonus` (a weapon's) added to the crit damage.
func _make_hit(base_damage: float, tags: Array[StringName], base_crit_rate: float, source: Vector3, stop: float, crit_damage_bonus: float) -> Hit:
	var sheet: StatSheet = current_stats()
	var hit: Hit = Hit.new(self, base_damage * sheet.damage_multiplier(tags), source, stop)
	hit.tags = tags
	var chance: float = sheet.crit_chance(base_crit_rate)
	if chance > 0.0 and world != null:
		hit.crit_tier = DamageRules.crit_tier(chance, world.crit_roll())
		hit.damage *= DamageRules.crit_multiplier(hit.crit_tier, sheet.crit_damage(crit_damage_bonus))
	return hit


## Enemies target by threat; only player characters have any.
func threat() -> float:
	return 0.0


func is_loaded() -> bool:
	return true


func set_loaded(_loaded: bool) -> void:
	pass


## Seconds the current guard has been up.
func guard_age() -> float:
	return world.time - guard_started_at if guard != null else INF


## The host time this fighter is reacting to: now, for the host's own fighters.
## PlayerFighter overrides it with what a remote player's screen showed.
func view_time() -> float:
	return world.time if world != null else 0.0


## Applies a hit from CombatWorld. Returns null if it couldn't land. `landed_at` is the
## host time the hit landed, when it was held (see hit_delay); the guard counts if the
## defender saw it go up by then, even if the host learned of it later.
func receive_hit(hit: Hit, landed_at: float = -1.0) -> HitResult:
	if dead or invulnerable:
		return null
	var result: HitResult = HitResult.new()
	result.target = self
	result.crit_tier = hit.crit_tier
	var at: float = landed_at if landed_at >= 0.0 else world.time
	var candidate: GuardSpec = null
	var since: float = 0.0
	if guard != null and guard_seen_at <= at + ActionTimeline.EPSILON:
		candidate = guard
		since = at - guard_seen_at
	elif landed_at >= 0.0 and _previous_guard != null and _previous_guard_from <= at + ActionTimeline.EPSILON \
			and at <= _previous_guard_until + ActionTimeline.EPSILON:
		candidate = _previous_guard
		since = at - _previous_guard_from
	if candidate != null and DamageRules.is_in_front(facing, hit.source - global_position, candidate.arc_degrees):
		result.blocked = true
		result.parried = DamageRules.is_parry(since, parry_window(candidate))
		result.guard = candidate
	var guard_layer: ReductionLayer = null
	if result.guard != null:
		guard_layer = ReductionLayer.new(result.guard.parry_reduction if result.parried else result.guard.block_reduction)
	result.damage = DamageRules.reduce(hit.damage, reduction_layers(guard_layer), hit.tags)
	hp -= result.damage
	hit_stop_left = maxf(hit_stop_left, hit.hit_stop)
	if result.damage > 0.0:
		if hit.poison_dps > 0.0:
			apply_poison(hit.poison_dps, hit.poison_duration, hit.attacker)
		if timeline.phase == ActionTimeline.Phase.WIND_UP and timeline.spec.interrupted_by_damage:
			cancel_action()
	_on_hit_taken(hit, result)
	hit_taken.emit(result)
	if hp <= 0.0:
		result.killed = true
		_die()
	return result


## Damage that ignores guard and defense (poison ticks).
func receive_periodic_damage(amount: float) -> HitResult:
	if dead:
		return null
	var result: HitResult = HitResult.new()
	result.target = self
	result.periodic = true
	result.damage = amount
	hp -= amount
	hit_taken.emit(result)
	if hp <= 0.0:
		result.killed = true
		_die()
	return result


## No stacking: a new poison refreshes the old one.
func apply_poison(dps: float, duration: float, source: Fighter) -> void:
	_poison_dps = maxf(_poison_dps if _poison_left > 0.0 else 0.0, dps)
	if _poison_left <= 0.0:
		_poison_tick = POISON_TICK
	_poison_left = maxf(_poison_left, duration)
	_poisoner = source


func is_poisoned() -> bool:
	return _poison_left > 0.0


func restore(hp_amount: float, mp_amount: float) -> void:
	hp = minf(hp + hp_amount, max_hp)
	mp = minf(mp + mp_amount, max_mp)


func add_buff(buff: Buff) -> void:
	buffs.append(buff)


func has_buff_from(effect: ActionEffect) -> bool:
	for buff: Buff in buffs:
		if buff.source == effect:
			return true
	return false


## Spends one Apply Poison charge, returning the buff it came from (or null).
func consume_poison_charge() -> Buff:
	for buff: Buff in buffs:
		if buff.poison_charges > 0:
			buff.poison_charges -= 1
			return buff
	return null


func begin_leap(leap_velocity: Vector3, untouchable: bool) -> void:
	_leaping = true
	_leap_velocity = leap_velocity
	invulnerable = untouchable


func end_leap() -> void:
	if _leaping:
		_leaping = false
		invulnerable = false
		velocity = Vector3.ZERO


func is_leaping() -> bool:
	return _leaping


func flat_distance_to(other: Node3D) -> float:
	var offset: Vector3 = other.global_position - global_position
	offset.y = 0.0
	return offset.length()


## How fast `spec` runs outside its wind-up and hit-stop (attack speed); 1 by default.
func _attack_rate(_spec: ActionSpec) -> float:
	return 1.0


## How fast its wind-up runs on top of that (shorter skill wind-up); 1 by default.
func _wind_up_rate(_spec: ActionSpec) -> float:
	return 1.0


## Hooks for subclasses.
func _think(_dt: float) -> void:
	pass


func _dead_step(_dt: float) -> void:
	pass


func _on_action_finished() -> void:
	pass


func _on_hit_taken(_hit: Hit, _result: HitResult) -> void:
	pass


## A hit this fighter dealt landed.
func on_hit_landed(_result: HitResult) -> void:
	pass


func on_kill(_victim: Fighter) -> void:
	pass


## A defender parried this fighter's attack.
func on_parried(_by: Fighter) -> void:
	pass


## Another fighter on this fighter's team died (CombatWorld tells every living ally).
func on_ally_died(_fallen: Fighter) -> void:
	pass


## Periodic damage (poison) from `source` hurt this fighter.
func on_periodic_damage(_result: HitResult, _source: Fighter) -> void:
	pass


## A hit by `attacker` landed on another fighter of this fighter's team.
func on_ally_hit(_result: HitResult, _attacker: Fighter) -> void:
	pass


func revive(at: Vector3) -> void:
	dead = false
	hp = max_hp
	mp = max_mp
	buffs.clear()
	_cooldowns.clear()
	_poison_left = 0.0
	hit_stop_left = 0.0
	collision_layer = _alive_layer
	collision_mask = _alive_mask
	position = at
	velocity = Vector3.ZERO


## At 0 HP. An enemy dies; a player goes down first (PlayerFighter).
func _die() -> void:
	_fall()
	dead = true
	died.emit(self)


## Stops everything a fighter at 0 HP was doing, and takes it out of collisions.
func _fall() -> void:
	hp = 0.0
	cancel_action()
	guard = null
	velocity = Vector3.ZERO
	buffs.clear()
	_poison_left = 0.0
	hit_stop_left = 0.0
	collision_layer = 0
	collision_mask = 0


func _move_factor() -> float:
	if not timeline.is_idle():
		return 0.0 if timeline.phase == ActionTimeline.Phase.HIT_STOP else timeline.spec.move_factor
	if guard != null:
		return guard.move_factor
	return 1.0


func _tick_effects(dt: float) -> void:
	for i: int in range(buffs.size() - 1, -1, -1):
		var buff: Buff = buffs[i]
		if buff.remaining != Buff.UNTIL_SPENT:
			buff.remaining -= dt
		if buff.expired():
			buffs.remove_at(i)
	var cooldown_step: float = dt * stats.multiplier(Stat.COOLDOWN_RATE)
	for spec: ActionSpec in _cooldowns.keys():
		var left: float = _cooldowns[spec] - cooldown_step
		if left <= 0.0:
			_cooldowns.erase(spec)
		else:
			_cooldowns[spec] = left
	if _poison_left > 0.0:
		_poison_left -= dt
		_poison_tick -= dt
		if _poison_tick <= 0.0:
			_poison_tick += POISON_TICK
			var source: Fighter = _poisoner if is_instance_valid(_poisoner) else null
			world.deliver_periodic_damage(source, self, _poison_dps * POISON_TICK)


func _turn(dt: float) -> void:
	if _desired_facing.length_squared() < 0.0001:
		return
	var current: float = atan2(facing.x, facing.z)
	var wanted: float = atan2(_desired_facing.x, _desired_facing.z)
	var step: float = turn_rate * dt
	current += clampf(wrapf(wanted - current, -PI, PI), -step, step)
	facing = Vector3(sin(current), 0.0, cos(current))


func _move(dt: float) -> void:
	if _leaping:
		velocity = _leap_velocity
	else:
		var wanted: Vector3 = _desired_move * move_speed * _move_factor()
		velocity = velocity.move_toward(wanted, ACCELERATION * dt)
	velocity.y = 0.0
	_slide(velocity * dt)


## Moves by `motion`, sliding along whatever it hits. Uses the explicit step rather than
## move_and_slide(), which reads the frame's delta and so drifts when the simulation is
## stepped outside a physics frame (tests, replays, catch-up).
func _slide(motion: Vector3) -> void:
	var remaining: Vector3 = motion
	for i: int in MAX_SLIDES:
		var collision: KinematicCollision3D = move_and_collide(remaining)
		if collision == null:
			break
		var normal: Vector3 = collision.get_normal()
		normal.y = 0.0
		if normal.length_squared() < 0.0001:
			break
		normal = normal.normalized()
		remaining = collision.get_remainder().slide(normal)
		velocity = velocity.slide(normal)
		if remaining.length_squared() < 0.000001:
			break
	var ground: float = world.ground_at(position.x, position.z) if world != null else 0.0
	if position.y != ground:
		position.y = ground


func _on_active_begin() -> void:
	var spec: ActionSpec = timeline.spec
	if spec.effect != null:
		spec.effect.begin(self, spec)


func _on_active_release() -> int:
	var spec: ActionSpec = timeline.spec
	mp = maxf(mp - spec.mp_cost, 0.0)
	if spec.effect == null:
		return 0
	return spec.effect.release(self, spec)
