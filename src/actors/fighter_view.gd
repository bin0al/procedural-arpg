class_name FighterView
extends Node3D
## Placeholder look for a Fighter: a capsule with a facing marker. Reads the fighter's
## state each frame and never changes it. Shows the cues the prototype needs to judge
## feel: enemy wind-up glow, melee swing wedges, the guard arc (bright while a parry
## would land), hit flashes and a shake during hit-stop. Until there are animations, a
## bar over each fighter fills through its wind-up and recovery. A player's aim lock
## shows as a line from their ring to the first enemy it meets.

const FLASH_TIME: float = 0.15
const GUARD_RADIUS: float = 1.2
const FLOAT_HEIGHT: float = 0.35
const TELEGRAPH_COLOR: Color = Color(1.0, 0.3, 0.1)
## Enemies are spirits: a faint glow of their own colour sets them apart from players.
const SPIRIT_GLOW: float = 0.25
const RING_WIDTH: float = 0.15
const AIM_LINE_SHADER: Shader = preload("res://src/actors/aim_line.gdshader")
const AIM_LINE_WIDTH: float = 0.08
## The aim-lock line fades out between these distances from the fighter.
const AIM_LINE_FADE_START: float = 5.0
const AIM_LINE_RANGE: float = 10.0
const PHASE_BAR_SIZE: Vector2 = Vector2(1.2, 0.17)
## Shorter phases would only flash the bar.
const PHASE_BAR_MIN_TIME: float = 0.1
const PLAYER_WIND_UP_COLOR: Color = Color(1.0, 0.8, 0.3)
const RECOVERY_COLOR: Color = Color(0.6, 0.7, 0.85)

static var _bar_back_material: StandardMaterial3D
static var _bar_fill_materials: Dictionary[Color, StandardMaterial3D] = {}

var fighter: Fighter

var _floating: bool = false
var _bob_phase: float = 0.0
var _time: float = 0.0
var _facing_root: Node3D
var _bob_root: Node3D
var _material: StandardMaterial3D
var _guard: MeshInstance3D
var _guard_material: StandardMaterial3D
var _swing: MeshInstance3D
var _swing_key: String = ""
var _status: Label3D
var _ring_radius: float = 0.0
var _aim_line: MeshInstance3D
var _aim_line_material: ShaderMaterial
var _phase_bar: Node3D
var _phase_fill: MeshInstance3D
var _flash_left: float = 0.0
var _flash_color: Color = Color.WHITE
var _base_glow: Color = Color.BLACK


func setup(target: Fighter, color: Color, floating: bool) -> void:
	fighter = target
	_floating = floating
	_bob_phase = float(target.get_instance_id() % 628) / 100.0
	_facing_root = Node3D.new()
	add_child(_facing_root)
	_bob_root = Node3D.new()
	_facing_root.add_child(_bob_root)

	var capsule: CapsuleMesh = CapsuleMesh.new()
	capsule.radius = target.body_radius
	capsule.height = maxf(target.body_height, target.body_radius * 2.0)
	_material = StandardMaterial3D.new()
	_material.albedo_color = color
	_material.emission_enabled = true
	_material.emission = Color.BLACK
	capsule.material = _material
	if target.team == Fighter.Team.ENEMIES:
		_base_glow = color * SPIRIT_GLOW
	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = capsule
	body.position.y = target.body_height * 0.5
	_bob_root.add_child(body)

	var nose_mesh: BoxMesh = BoxMesh.new()
	nose_mesh.size = Vector3(0.16, 0.16, 0.4)
	var nose_material: StandardMaterial3D = StandardMaterial3D.new()
	nose_material.albedo_color = color.darkened(0.6)
	nose_mesh.material = nose_material
	var nose: MeshInstance3D = MeshInstance3D.new()
	nose.mesh = nose_mesh
	nose.position = Vector3(0.0, target.body_height * 0.75, -target.body_radius - 0.1)
	_bob_root.add_child(nose)

	if target.team == Fighter.Team.PLAYERS:
		# Players stand on a ring in their class colour, a cue enemies never use.
		_ring_radius = target.body_radius + 0.15 + RING_WIDTH
		var ring_mesh: TorusMesh = TorusMesh.new()
		ring_mesh.inner_radius = target.body_radius + 0.15
		ring_mesh.outer_radius = _ring_radius
		ring_mesh.material = _flat_material(Color(color, 0.8))
		var ring: MeshInstance3D = MeshInstance3D.new()
		ring.mesh = ring_mesh
		ring.scale = Vector3(1.0, 0.15, 1.0)
		ring.position.y = 0.03
		_bob_root.add_child(ring)
		_add_aim_line(color)

	_guard_material = _flat_material(Color(0.3, 0.5, 1.0, 0.3))
	_guard = MeshInstance3D.new()
	_guard.mesh = sector_mesh(GUARD_RADIUS, 180.0)
	_guard.material_override = _guard_material
	_guard.position.y = 0.06
	_guard.visible = false
	_facing_root.add_child(_guard)

	_swing = MeshInstance3D.new()
	_swing.material_override = _flat_material(Color(1.0, 1.0, 1.0, 0.25))
	_swing.position.y = 0.04
	_swing.visible = false
	_facing_root.add_child(_swing)

	_status = Label3D.new()
	_status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status.no_depth_test = true
	_status.font_size = 36
	_status.outline_size = 8
	_status.pixel_size = 0.01
	_status.position.y = target.body_height + 0.85 + (FLOAT_HEIGHT if floating else 0.0)
	add_child(_status)

	_add_phase_bar(target.body_height + 0.45 + (FLOAT_HEIGHT if floating else 0.0))

	target.hit_taken.connect(_on_hit_taken)


func _process(delta: float) -> void:
	if fighter == null:
		return
	_time += delta
	position = fighter.render_offset
	_bob_root.visible = not fighter.dead
	_facing_root.basis = Basis.looking_at(fighter.facing, Vector3.UP)
	var lift: float = FLOAT_HEIGHT + 0.08 * sin(_time * 2.4 + _bob_phase) if _floating else 0.0
	var frozen: bool = fighter.hit_stop_left > 0.0 or fighter.timeline.phase == ActionTimeline.Phase.HIT_STOP
	_bob_root.position = Vector3(0.05 * sin(_time * 95.0) if frozen else 0.0, lift, 0.0)
	_update_glow(delta)
	_update_guard()
	_update_swing()
	_update_status()
	_update_aim_line()
	_update_phase_bar()


func _update_glow(delta: float) -> void:
	var glow: Color = _base_glow
	var timeline: ActionTimeline = fighter.timeline
	if fighter.team == Fighter.Team.ENEMIES and timeline.phase == ActionTimeline.Phase.WIND_UP:
		glow = TELEGRAPH_COLOR * (0.3 + 1.2 * timeline.progress())
	if _flash_left > 0.0:
		glow = _flash_color * (_flash_left / FLASH_TIME) * 1.5
		_flash_left -= delta
	_material.emission = glow
	var translucent: bool = fighter.invulnerable
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if translucent else BaseMaterial3D.TRANSPARENCY_DISABLED
	_material.albedo_color.a = 0.35 if translucent else 1.0


func _update_guard() -> void:
	var guard: GuardSpec = fighter.guard
	_guard.visible = guard != null and not fighter.dead
	if guard == null:
		return
	var parry_ready: bool = DamageRules.is_parry(fighter.guard_age(), guard.parry_window)
	_guard_material.albedo_color = Color(0.4, 1.0, 1.0, 0.6) if parry_ready else Color(0.3, 0.5, 1.0, 0.3)


func _update_swing() -> void:
	var timeline: ActionTimeline = fighter.timeline
	var melee: MeleeEffect = null
	if timeline.phase == ActionTimeline.Phase.ACTIVE or timeline.phase == ActionTimeline.Phase.HIT_STOP:
		melee = timeline.spec.effect as MeleeEffect
	_swing.visible = melee != null
	if melee == null:
		return
	var key: String = "%.2f/%.0f" % [melee.reach + 0.4, melee.arc_degrees]
	if key != _swing_key:
		_swing_key = key
		_swing.mesh = sector_mesh(melee.reach + 0.4, melee.arc_degrees)


func _update_status() -> void:
	var text: String = ""
	var enemy: EnemyFighter = fighter as EnemyFighter
	var player: PlayerFighter = fighter as PlayerFighter
	if fighter.dead and player != null:
		text = "Down %.1f" % maxf(player.respawn_left, 0.0)
	elif enemy != null and enemy.stun_left > 0.0:
		text = "Stunned"
	elif fighter.is_poisoned():
		text = "Poisoned"
	_status.text = text
	_status.visible = text != ""


func _add_aim_line(color: Color) -> void:
	var strip: PlaneMesh = PlaneMesh.new()
	strip.size = Vector2(AIM_LINE_WIDTH, 1.0)
	strip.center_offset = Vector3(0.0, 0.0, -0.5)
	_aim_line_material = ShaderMaterial.new()
	_aim_line_material.shader = AIM_LINE_SHADER
	_aim_line_material.set_shader_parameter("color", Color(color.lightened(0.4), 0.55))
	_aim_line_material.set_shader_parameter("fade_start", AIM_LINE_FADE_START - _ring_radius)
	_aim_line_material.set_shader_parameter("fade_end", AIM_LINE_RANGE - _ring_radius)
	_aim_line = MeshInstance3D.new()
	_aim_line.mesh = strip
	_aim_line.material_override = _aim_line_material
	_aim_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim_line.position = Vector3(0.0, 0.05, -_ring_radius)
	_aim_line.visible = false
	_facing_root.add_child(_aim_line)


func _update_aim_line() -> void:
	var player: PlayerFighter = fighter as PlayerFighter
	if _aim_line == null or player == null:
		return
	var reach: float = 0.0
	if player.aim_locked and not player.dead and player.world != null:
		reach = player.world.distance_to_first(player, player.facing, AIM_LINE_RANGE) - _ring_radius
	_aim_line.visible = reach > 0.05
	if _aim_line.visible:
		_aim_line.scale = Vector3(1.0, 1.0, reach)
		_aim_line_material.set_shader_parameter("length_m", reach)


func _add_phase_bar(height: float) -> void:
	if _bar_back_material == null:
		_bar_back_material = _overlay_material(Color(0.05, 0.05, 0.08, 0.6), 1)
	_phase_bar = Node3D.new()
	_phase_bar.position.y = height
	_phase_bar.visible = false
	add_child(_phase_bar)
	var back_mesh: QuadMesh = QuadMesh.new()
	back_mesh.size = PHASE_BAR_SIZE + Vector2(0.06, 0.06)
	var back: MeshInstance3D = MeshInstance3D.new()
	back.mesh = back_mesh
	back.material_override = _bar_back_material
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_phase_bar.add_child(back)
	var fill_mesh: QuadMesh = QuadMesh.new()
	fill_mesh.size = Vector2.ONE
	fill_mesh.center_offset = Vector3(0.5, 0.0, 0.0)
	_phase_fill = MeshInstance3D.new()
	_phase_fill.mesh = fill_mesh
	_phase_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_phase_fill.position.x = -PHASE_BAR_SIZE.x * 0.5
	_phase_bar.add_child(_phase_fill)


## Fills through wind-up and recovery, and hides once the phase is over.
func _update_phase_bar() -> void:
	var timeline: ActionTimeline = fighter.timeline
	var winding_up: bool = timeline.phase == ActionTimeline.Phase.WIND_UP
	var recovering: bool = timeline.phase == ActionTimeline.Phase.RECOVERY
	_phase_bar.visible = (winding_up or recovering) and not fighter.dead \
			and timeline.phase_length() >= PHASE_BAR_MIN_TIME
	if not _phase_bar.visible:
		return
	# Every pane camera shares one orientation (PartyView); a lone camera works too.
	var camera: Camera3D = get_viewport().get_camera_3d()
	_phase_bar.global_basis = camera.global_basis if camera != null else PartyView.view_basis
	var color: Color = RECOVERY_COLOR
	if winding_up:
		color = TELEGRAPH_COLOR if fighter.team == Fighter.Team.ENEMIES else PLAYER_WIND_UP_COLOR
	_phase_fill.material_override = _bar_fill_material(color)
	var filled: float = maxf(clampf(timeline.progress(), 0.0, 1.0) * PHASE_BAR_SIZE.x, 0.001)
	_phase_fill.scale = Vector3(filled, PHASE_BAR_SIZE.y, 1.0)


static func _bar_fill_material(color: Color) -> StandardMaterial3D:
	if not _bar_fill_materials.has(color):
		_bar_fill_materials[color] = _overlay_material(color, 2)
	return _bar_fill_materials[color]


## Unshaded, drawn over the world, in the given order.
static func _overlay_material(color: Color, priority: int) -> StandardMaterial3D:
	var material: StandardMaterial3D = _flat_material(color)
	material.no_depth_test = true
	material.render_priority = priority
	return material


func _on_hit_taken(result: HitResult) -> void:
	_flash_left = FLASH_TIME
	if result.parried:
		_flash_color = Color(0.4, 1.0, 1.0)
	elif result.blocked:
		_flash_color = Color(0.5, 0.6, 1.0)
	elif result.periodic:
		_flash_color = Color(0.4, 1.0, 0.3)
	else:
		_flash_color = Color.WHITE


## A flat circular sector on the ground, centred on -Z (the facing direction).
static func sector_mesh(radius: float, arc_degrees: float) -> ArrayMesh:
	var segments: int = maxi(8, ceili(arc_degrees / 6.0))
	var half: float = deg_to_rad(arc_degrees) * 0.5
	var vertices: PackedVector3Array = PackedVector3Array()
	for i: int in segments:
		var a0: float = -half + 2.0 * half * float(i) / float(segments)
		var a1: float = -half + 2.0 * half * float(i + 1) / float(segments)
		vertices.append(Vector3.ZERO)
		vertices.append(Vector3(sin(a0), 0.0, -cos(a0)) * radius)
		vertices.append(Vector3(sin(a1), 0.0, -cos(a1)) * radius)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _flat_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material
