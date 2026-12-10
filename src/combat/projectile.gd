class_name Projectile
extends Node3D
## A projectile in flight, stepped by CombatWorld. Flies level at aim height, checks
## opponents along each step's segment, and stops at walls or at its range. Homing
## projectiles turn toward their target.

const HOMING_TURN_RATE: float = 7.0

var world: CombatWorld
var attacker: Fighter
var team: Fighter.Team
var effect: ProjectileEffect
## Damage with the attacker's attack bonus at the moment of firing.
var damage: float = 0.0
var velocity: Vector3 = Vector3.ZERO
var homing: Fighter = null
var travelled: float = 0.0


func setup(combat_world: CombatWorld, user: Fighter, spec: ProjectileEffect, direction: Vector3, homing_target: Fighter) -> void:
	world = combat_world
	attacker = user
	team = user.team
	effect = spec
	damage = spec.damage * user.attack_multiplier()
	var flat: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
	velocity = flat * spec.speed
	homing = homing_target
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = maxf(spec.radius, 0.1)
	mesh.height = mesh.radius * 2.0
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = spec.color
	material.emission_enabled = true
	material.emission = spec.color
	material.emission_energy_multiplier = 1.5
	mesh.material = material
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.mesh = mesh
	add_child(visual)


## Returns false once the projectile is spent.
func sim_step(dt: float) -> bool:
	if homing != null and (not is_instance_valid(homing) or homing.dead):
		homing = null
	if homing != null:
		var wanted: Vector3 = homing.global_position - position
		wanted.y = 0.0
		if wanted.length() > 0.01:
			var turn: float = clampf(HOMING_TURN_RATE * dt, 0.0, 1.0)
			velocity = velocity.normalized().slerp(wanted.normalized(), turn) * effect.speed
	var from: Vector3 = position
	var to: Vector3 = from + velocity * dt
	position = to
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
	var hit: Hit = Hit.new(source, damage, position - velocity.normalized(), effect.target_hit_stop)
	if source != null:
		hit.add_poison(source.consume_poison_charge())
	world.deliver_hit(source, target, hit)


func _explode() -> void:
	var source: Fighter = attacker if is_instance_valid(attacker) else null
	world.explode(source, team, position, effect.explode_radius, damage, effect.target_hit_stop)


static func _flat_distance_to_segment(point: Vector3, from: Vector3, to: Vector3) -> float:
	var p: Vector2 = Vector2(point.x, point.z)
	var a: Vector2 = Vector2(from.x, from.z)
	var b: Vector2 = Vector2(to.x, to.z)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
