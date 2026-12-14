class_name CombatWorld
extends Node3D
## One combat space: owns its fighters and projectiles and steps them in a fixed order.
## The arena feeds player input, then calls step() once per physics tick. Action effects
## use the queries here to find and hit targets. Sits at the scene origin, so fighters'
## local and global positions match.

signal hit_landed(result: HitResult)
signal fighter_died(fighter: Fighter)
signal exploded(center: Vector3, radius: float)
## Every fighter and projectile entering or leaving the world, however it got there:
## GameSession replicates them from these.
signal fighter_added(fighter: Fighter)
signal fighter_removed(fighter: Fighter)
signal projectile_added(projectile: Projectile)
signal projectile_removed(projectile: Projectile)

## Seconds of simulation so far.
var time: float = 0.0
## Seeds the AI's random streams (Seeds.derive_named), so a run can be replayed.
var world_seed: int = 0
## The region's floor, or null for flat ground at y = 0 (the E1 arena). Fighters stand
## on it; projectiles fly at aim height above it.
var terrain: RegionMap = null
## Paths per size class over the terrain, or null without one (E7's AI uses it).
var navigation: RegionNavigation = null
var fighters: Array[Fighter] = []
var projectiles: Array[Projectile] = []
## Held hits: [due time, landed time, attacker, target, Hit] (see deliver_hit).
var _held_hits: Array[Array] = []
var _crit_rng: RandomNumberGenerator = null


## The floor's height under (x, z).
func ground_at(x: float, z: float) -> float:
	return terrain.ground_height(x, z) if terrain != null else 0.0


func add_fighter(fighter: Fighter, at: Vector3) -> void:
	fighter.world = self
	fighter.position = at
	fighters.append(fighter)
	add_child(fighter)
	fighter.died.connect(_on_fighter_died)
	fighter_added.emit(fighter)


func remove_fighter(fighter: Fighter) -> void:
	if not fighters.has(fighter):
		return
	fighters.erase(fighter)
	fighter_removed.emit(fighter)
	fighter.queue_free()


## Adds a projectile made elsewhere (a client's replica; spawn_projectile() makes the
## host's own).
func add_projectile(projectile: Projectile, at: Vector3) -> void:
	projectile.world = self
	projectiles.append(projectile)
	add_child(projectile)
	projectile.position = at
	projectile_added.emit(projectile)


func remove_projectile(projectile: Projectile) -> void:
	if not projectiles.has(projectile):
		return
	projectiles.erase(projectile)
	projectile_removed.emit(projectile)
	projectile.queue_free()


func step(dt: float) -> void:
	time += dt
	_resolve_held_hits()
	for fighter: Fighter in fighters.duplicate():
		if is_instance_valid(fighter) and fighters.has(fighter):
			fighter.sim_step(dt)
	for projectile: Projectile in projectiles.duplicate():
		if not projectile.sim_step(dt):
			remove_projectile(projectile)
	# Dead enemies leave; dead players stay until the party brings them back (Q39).
	for fighter: Fighter in fighters.duplicate():
		if fighter.dead and fighter.team == Fighter.Team.ENEMIES:
			remove_fighter(fighter)


## A random stream for one concern, derived from world_seed.
func rng_for(stream_name: String) -> RandomNumberGenerator:
	return Seeds.make_rng(Seeds.derive_named(world_seed, stream_name))


## A uniform roll in 0..1 for a crit. Only the host rolls, in the fixed order fighters
## step, so a run replays.
func crit_roll() -> float:
	if _crit_rng == null:
		_crit_rng = rng_for("combat.crits")
	return _crit_rng.randf()


func players() -> Array[PlayerFighter]:
	var found: Array[PlayerFighter] = []
	for fighter: Fighter in fighters:
		var player: PlayerFighter = fighter as PlayerFighter
		if player != null:
			found.append(player)
	return found


func living(team: Fighter.Team) -> Array[Fighter]:
	var found: Array[Fighter] = []
	for fighter: Fighter in fighters:
		if fighter.team == team and not fighter.dead:
			found.append(fighter)
	return found


static func opposing(team: Fighter.Team) -> Fighter.Team:
	return Fighter.Team.ENEMIES if team == Fighter.Team.PLAYERS else Fighter.Team.PLAYERS


## Opponents within `reach` (plus their radius) inside the arc around the user's facing.
func melee_targets(user: Fighter, reach: float, arc_degrees: float) -> Array[Fighter]:
	var found: Array[Fighter] = []
	for target: Fighter in living(opposing(user.team)):
		var offset: Vector3 = target.global_position - user.global_position
		offset.y = 0.0
		if offset.length() > reach + target.body_radius:
			continue
		if DamageRules.is_in_front(user.facing, offset, arc_degrees):
			found.append(target)
	return found


func closest_opponent(user: Fighter, max_range: float) -> Fighter:
	var best: Fighter = null
	var best_distance: float = max_range
	for target: Fighter in living(opposing(user.team)):
		var distance: float = user.flat_distance_to(target)
		if distance <= best_distance:
			best_distance = distance
			best = target
	return best


func spawn_projectile(user: Fighter, effect: ProjectileEffect, direction: Vector3, homing: Fighter) -> Projectile:
	var projectile: Projectile = Projectile.new()
	var start: Vector3 = user.global_position + direction * (user.body_radius + 0.2)
	start.y = user.position.y + Fighter.AIM_HEIGHT
	projectile.setup(self, user, effect, direction, homing)
	add_projectile(projectile, start)
	return projectile


## Applies a hit and credits the attacker (MP on hit, parries, kills). A target with a
## hit_delay (a remote player) has the hit held for that long, so a block they made
## while seeing it can still arrive; the attacker gets a pending result that counts as
## landed, and everything else happens when it resolves.
func deliver_hit(attacker: Fighter, target: Fighter, hit: Hit) -> HitResult:
	if target.dead or target.invulnerable:
		return null
	if target.hit_delay > 0.0:
		_held_hits.append([time + target.hit_delay, time, attacker, target, hit])
		var pending: HitResult = HitResult.new()
		pending.target = target
		pending.pending = true
		return pending
	return _resolve_hit(attacker, target, hit, -1.0)


func _resolve_held_hits() -> void:
	var i: int = 0
	while i < _held_hits.size():
		var entry: Array = _held_hits[i]
		if float(entry[0]) > time + ActionTimeline.EPSILON:
			i += 1
			continue
		_held_hits.remove_at(i)
		var target: Variant = entry[3]
		if not is_instance_valid(target) or not fighters.has(target):
			continue
		var attacker: Variant = entry[2]
		var hit: Hit = entry[4]
		if not is_instance_valid(attacker):
			attacker = null
			hit.attacker = null
		_resolve_hit(attacker as Fighter, target as Fighter, hit, entry[1])


func _resolve_hit(attacker: Fighter, target: Fighter, hit: Hit, landed_at: float) -> HitResult:
	var result: HitResult = target.receive_hit(hit, landed_at)
	if result == null:
		return null
	hit_landed.emit(result)
	if attacker != null and is_instance_valid(attacker):
		_tell_allies_hit(result, attacker)
		attacker.on_hit_landed(result)
		if result.parried:
			attacker.on_parried(target)
		if result.killed:
			attacker.on_kill(target)
	return result


func deliver_periodic_damage(source: Fighter, target: Fighter, amount: float) -> void:
	var result: HitResult = target.receive_periodic_damage(amount)
	if result == null:
		return
	hit_landed.emit(result)
	if source != null and is_instance_valid(source):
		target.on_periodic_damage(result, source)
		_tell_allies_hit(result, source)
		if result.killed:
			source.on_kill(target)


## Hits every opponent of `team` within `radius` of `center` with a copy of `hit`.
## Returns how many it hit.
func explode(attacker: Fighter, team: Fighter.Team, center: Vector3, radius: float, hit: Hit) -> int:
	exploded.emit(center, radius)
	var landed: int = 0
	for target: Fighter in living(opposing(team)):
		var offset: Vector3 = target.global_position - center
		offset.y = 0.0
		if offset.length() > radius + target.body_radius:
			continue
		var source: Fighter = attacker if is_instance_valid(attacker) else null
		if deliver_hit(source, target, hit.copy_from(center, source)) != null:
			landed += 1
	return landed


## Whether level geometry blocks the segment.
## Flat distance from `user` along `direction` to the first opponent's body or wall,
## up to `max_distance`. For presentation, such as the aim-lock line.
func distance_to_first(user: Fighter, direction: Vector3, max_distance: float) -> float:
	var best: float = max_distance
	for target: Fighter in fighters:
		if target.team == user.team or target.dead:
			continue
		var offset: Vector3 = target.global_position - user.global_position
		offset.y = 0.0
		var along: float = offset.dot(direction)
		var radius_squared: float = target.body_radius * target.body_radius
		var side_squared: float = offset.length_squared() - along * along
		if along <= 0.0 or side_squared > radius_squared:
			continue
		best = minf(best, maxf(along - sqrt(radius_squared - side_squared), 0.0))
	if is_inside_tree():
		var from: Vector3 = user.global_position + Vector3(0.0, Fighter.AIM_HEIGHT, 0.0)
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + direction * best, Fighter.LAYER_WORLD)
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var to_wall: Vector3 = (hit["position"] as Vector3) - from
			to_wall.y = 0.0
			best = to_wall.length()
	return best


func wall_between(from: Vector3, to: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Fighter.LAYER_WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _on_fighter_died(fighter: Fighter) -> void:
	for ally: Fighter in fighters.duplicate():
		if ally != fighter and ally.team == fighter.team and not ally.dead:
			ally.on_ally_died(fighter)
	fighter_died.emit(fighter)


## Lets the target's allies see a hit (enemies keep their threat up while a character
## fights near them, Q28).
func _tell_allies_hit(result: HitResult, attacker: Fighter) -> void:
	for ally: Fighter in fighters:
		if ally != result.target and ally.team == result.target.team and not ally.dead:
			ally.on_ally_hit(result, attacker)
