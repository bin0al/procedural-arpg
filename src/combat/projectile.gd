class_name Projectile
extends Node3D
## A projectile in flight, stepped by CombatWorld. Flies at aim height above the floor, checks
## opponents along each step's segment, and stops at walls or at its range. Homing
## projectiles turn toward their target.

const HOMING_TURN_RATE: float = 7.0

var world: CombatWorld
## The session's id for this projectile on every peer (0 until the host assigns one).
var net_id: int = 0
var attacker: Fighter
var team: Fighter.Team
var effect: ProjectileEffect
## The hit it carries: damage with the attacker's bonuses and crit at the moment of firing.
var hit: Hit = null
var velocity: Vector3 = Vector3.ZERO
var homing: Fighter = null
var travelled: float = 0.0
## Metres per second, after the attacker's projectile speed.
var speed: float = 0.0


func setup(combat_world: CombatWorld, user: Fighter, spec: ProjectileEffect, direction: Vector3, homing_target: Fighter) -> void:
	world = combat_world
	attacker = user
	team = user.team
	effect = spec
	hit = user.make_hit(spec.damage, spec.tags, spec.base_crit_rate, Vector3.ZERO, spec.target_hit_stop)
	var flat: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
	speed = spec.speed * user.stats.multiplier(Stat.PROJECTILE_SPEED)
	velocity = flat * speed
	homing = homing_target
	setup_visual(spec.color, spec.radius)


## The look alone: all a client's replica of the projectile needs.
func setup_visual(color: Color, radius: float) -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = maxf(radius, 0.1)
	mesh.height = mesh.radius * 2.0
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 1.5
	mesh.material = material
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.mesh = mesh
	add_child(visual)


## Position only: a replica just flies where the host's projectile is.
func write_state(out: StreamPeerBuffer) -> void:
	NetCodec.put_coord(out, position.x)
	NetCodec.put_coord(out, position.y)
	NetCodec.put_coord(out, position.z)


## Returns the replicated position (GameSession interpolates it).
static func read_position(data: StreamPeerBuffer) -> Vector3:
	return Vector3(NetCodec.get_coord(data), NetCodec.get_coord(data), NetCodec.get_coord(data))


## Returns false once the projectile is spent.
func sim_step(dt: float) -> bool:
	if homing != null and (not is_instance_valid(homing) or homing.dead):
		homing = null
	if homing != null:
		var wanted: Vector3 = homing.global_position - position
		wanted.y = 0.0
		if wanted.length() > 0.01:
			var turn: float = clampf(HOMING_TURN_RATE * dt, 0.0, 1.0)
			velocity = velocity.normalized().slerp(wanted.normalized(), turn) * speed
	var from: Vector3 = position
	var to: Vector3 = from + velocity * dt
	# Walls are checked at the old height, so a ledge taller than aim height stops it;
	# then it rises or falls with the floor.
	position = Vector3(to.x, world.ground_at(to.x, to.z) + Fighter.AIM_HEIGHT, to.z) if world.terrain != null else to
	travelled += velocity.length() * dt
	for target: Fighter in world.living(CombatWorld.opposing(team)):
		if _flat_distance_to_segment(target.global_position, from, to) <= target.body_radius + effect.radius:
			_impact(target)
			return false
	if world.wall_between(from, to) or travelled >= effect.max_range:
		if effect.explode_radius > 0.0:
			_explode()
		return false
	return true


func _impact(target: Fighter) -> void:
	if effect.explode_radius > 0.0:
		_explode()
		return
	var source: Fighter = attacker if is_instance_valid(attacker) else null
	var landing: Hit = hit.copy_from(position - velocity.normalized(), source)
	if source != null:
		landing.add_poison(source.consume_poison_charge())
	world.deliver_hit(source, target, landing)


func _explode() -> void:
	var source: Fighter = attacker if is_instance_valid(attacker) else null
	world.explode(source, team, position, effect.explode_radius, hit)


static func _flat_distance_to_segment(point: Vector3, from: Vector3, to: Vector3) -> float:
	var p: Vector2 = Vector2(point.x, point.z)
	var a: Vector2 = Vector2(from.x, from.z)
	var b: Vector2 = Vector2(to.x, to.z)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
