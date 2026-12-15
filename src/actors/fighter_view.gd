class_name FighterView
extends Node3D
## How a Fighter looks. Reads the fighter's state each frame and never changes it.
## Players are animated base bodies (BodyView, E9), driven by CharacterAnimator from the
## same state replicas get, so remote players animate too; enemies (spirits) are still
## capsules with a facing marker. Shows the cues the prototype needs to judge feel:
## enemy wind-up glow, melee swing wedges, the guard arc (bright while a parry would
## land), hit flashes and a shake during hit-stop. A timing bar over each fighter fills
## through its wind-up and recovery, alongside the animation, to judge where the windows
## fall in it (`-- --no-timing-bars` hides it). A player's aim lock shows as a line from
## their ring to the first enemy it meets. Ground cues (ring, aim line, guard arc,
## swing) are GroundOverlays, so they lie on slopes. A downed player lies on the ground
## under their death bar (crimson) and revive bar (white, while it fills); a dead one
## lies there greyed out until the party brings them back (Q39).

const FLASH_TIME: float = 0.15
const GUARD_RADIUS: float = 1.2
const FLOAT_HEIGHT: float = 0.35
const TELEGRAPH_COLOR: Color = Color(1.0, 0.3, 0.1)
## Enemies are spirits: a faint glow of their own colour sets them apart from players.
const SPIRIT_GLOW: float = 0.25
const RING_WIDTH: float = 0.15
const AIM_LINE_WIDTH: float = 0.08
## The aim-lock line fades out between these distances from the fighter.
const AIM_LINE_FADE_START: float = 5.0
const AIM_LINE_RANGE: float = 10.0
const PHASE_BAR_SIZE: Vector2 = Vector2(1.2, 0.17)
## Shorter phases would only flash the bar.
const PHASE_BAR_MIN_TIME: float = 0.1
const PLAYER_WIND_UP_COLOR: Color = Color(1.0, 0.8, 0.3)
const RECOVERY_COLOR: Color = Color(0.6, 0.7, 0.85)
const DEATH_BAR_COLOR: Color = Color(0.85, 0.12, 0.15)
const REVIVE_BAR_COLOR: Color = Color(0.95, 0.95, 0.9)
const DEAD_TINT: Color = Color(0.35, 0.35, 0.38)
## A downed player's bars float this high over them, the revive bar just above on screen.
const DOWN_BAR_HEIGHT: float = 1.3
const NO_TIMING_BARS_FLAG: String = "--no-timing-bars"

## Whether wind-up and recovery bars show (on unless `-- --no-timing-bars`).
static var timing_bars: bool = not OS.get_cmdline_user_args().has(NO_TIMING_BARS_FLAG)

static var _bar_back_material: StandardMaterial3D
static var _bar_fill_materials: Dictionary[Color, StandardMaterial3D] = {}

var fighter: Fighter

var _floating: bool = false
var _bob_phase: float = 0.0
var _time: float = 0.0
var _facing_root: Node3D
var _bob_root: Node3D
## The body and its nose: they lie down when a player is down or dead.
var _body_root: Node3D
var _color: Color = Color.WHITE
var _material: StandardMaterial3D
var _guard: GroundOverlay
var _swing: GroundOverlay
var _swing_key: String = ""
var _status: Label3D
var _ring_radius: float = 0.0
var _ring: GroundOverlay
var _aim_line: GroundOverlay
var _phase_bar: Node3D
var _phase_fill: MeshInstance3D
var _death_bar: Node3D
var _revive_bar: Node3D
## A player's animated body and what it shows (null for enemies).
var _body: BodyView
var _animator: CharacterAnimator
var _flash_left: float = 0.0
var _flash_color: Color = Color.WHITE
var _base_glow: Color = Color.BLACK


## `color` is the body's (the class's or the enemy's); a player's ring and aim line take
## `marker`, their player colour (Q31), when it's given.
func setup(target: Fighter, color: Color, floating: bool, marker: Color = Color.TRANSPARENT) -> void:
	if marker.a == 0.0:
		marker = color
	fighter = target
	_floating = floating
	_bob_phase = float(target.get_instance_id() % 628) / 100.0
	_facing_root = Node3D.new()
	add_child(_facing_root)
	_bob_root = Node3D.new()
	_facing_root.add_child(_bob_root)
	_body_root = Node3D.new()
	_bob_root.add_child(_body_root)
	_color = color

	if target is PlayerFighter:
		_add_body(target as PlayerFighter)
	else:
		_add_capsule(target, color)

	if target.team == Fighter.Team.PLAYERS:
		# Players stand on a ring in their player colour, a cue enemies never use.
		_ring_radius = target.body_radius + 0.15 + RING_WIDTH
		_ring = GroundOverlay.new()
		_ring.use(GroundOverlay.ring(target.body_radius + 0.15, _ring_radius))
		_ring.set_color(Color(marker, 0.85))
		_bob_root.add_child(_ring)
		_add_aim_line(marker)

	_guard = GroundOverlay.new()
	_guard.use(GroundOverlay.sector(GUARD_RADIUS, 180.0))
	_guard.material.set_shader_parameter("lift", 0.06)
	_guard.visible = false
	_facing_root.add_child(_guard)

	_swing = GroundOverlay.new()
	_swing.set_color(Color(1.0, 1.0, 1.0, 0.25))
	_swing.material.set_shader_parameter("lift", 0.04)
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
	if target is PlayerFighter:
		_death_bar = _new_bar(DOWN_BAR_HEIGHT, _bar_fill_material(DEATH_BAR_COLOR))
		_revive_bar = _new_bar(DOWN_BAR_HEIGHT, _bar_fill_material(REVIVE_BAR_COLOR))


func _process(delta: float) -> void:
	if fighter == null:
		return
	_time += delta
	position = fighter.render_offset
	var player: PlayerFighter = fighter as PlayerFighter
	_bob_root.visible = not fighter.dead or player != null
	_update_fallen(player)
	_facing_root.basis = Basis.looking_at(fighter.facing, Vector3.UP)
	var lift: float = FLOAT_HEIGHT + 0.08 * sin(_time * 2.4 + _bob_phase) if _floating else 0.0
	var frozen: bool = fighter.hit_stop_left > 0.0 or fighter.timeline.phase == ActionTimeline.Phase.HIT_STOP
	_bob_root.position = Vector3(0.05 * sin(_time * 95.0) if frozen else 0.0, lift, 0.0)
	_update_body(player, delta, frozen)
	_update_glow(delta)
	_update_guard()
	_update_swing()
	_update_status()
	_update_aim_line()
	_update_phase_bar()
	if _ring != null:
		_ring.conform(fighter.world)


func _update_glow(delta: float) -> void:
	var glow: Color = _base_glow
	var timeline: ActionTimeline = fighter.timeline
	if fighter.team == Fighter.Team.ENEMIES and timeline.phase == ActionTimeline.Phase.WIND_UP:
		glow = TELEGRAPH_COLOR * (0.3 + 1.2 * timeline.progress())
	if _flash_left > 0.0:
		glow = _flash_color * (_flash_left / FLASH_TIME) * 1.5
		_flash_left -= delta
	_material.emission = glow
	# The material stays in the transparent queue (WorldStyle.exclude) either way.
	_material.albedo_color.a = 0.35 if fighter.invulnerable else 1.0


func _update_guard() -> void:
	var guard: GuardSpec = fighter.guard
	_guard.visible = guard != null and not fighter.dead
	if guard == null:
		return
	var parry_ready: bool = DamageRules.is_parry(fighter.guard_age(), fighter.parry_window(guard))
	_guard.set_color(Color(0.4, 1.0, 1.0, 0.6) if parry_ready else Color(0.3, 0.5, 1.0, 0.3))
	_guard.conform(fighter.world)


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
		_swing.use(GroundOverlay.sector(melee.reach + 0.4, melee.arc_degrees))
	_swing.conform(fighter.world)


func _update_status() -> void:
	var text: String = ""
	var enemy: EnemyFighter = fighter as EnemyFighter
	var player: PlayerFighter = fighter as PlayerFighter
	if player != null and player.dead:
		text = "Dead"
	elif player != null and player.downed:
		text = "Down"
	elif player != null and player.reviving_id != 0:
		text = "Reviving"
	elif enemy != null and enemy.stun_left > 0.0:
		text = "Stunned"
	elif fighter.is_poisoned():
		text = "Poisoned"
	_status.text = text
	_status.visible = text != ""


func _add_aim_line(color: Color) -> void:
	_aim_line = GroundOverlay.new()
	_aim_line.use(GroundOverlay.strip(AIM_LINE_WIDTH))
	_aim_line.set_color(Color(color.lightened(0.4), 0.55))
	_aim_line.material.set_shader_parameter("lift", 0.05)
	_aim_line.material.set_shader_parameter("fade_start", AIM_LINE_FADE_START - _ring_radius)
	_aim_line.material.set_shader_parameter("fade_end", AIM_LINE_RANGE - _ring_radius)
	_aim_line.position = Vector3(0.0, 0.0, -_ring_radius)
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
		_aim_line.material.set_shader_parameter("length_m", reach)
		_aim_line.conform(player.world)


func _add_phase_bar(height: float) -> void:
	_phase_bar = _new_bar(height, null)
	_phase_fill = _phase_bar.get_child(1) as MeshInstance3D


## A hidden bar at `height`: its back, then its fill (child 1), growing from the left.
func _new_bar(height: float, fill_material: StandardMaterial3D) -> Node3D:
	if _bar_back_material == null:
		_bar_back_material = _overlay_material(Color(0.05, 0.05, 0.08, 0.6), 1)
	var bar: Node3D = Node3D.new()
	bar.position.y = height
	bar.visible = false
	add_child(bar)
	var back_mesh: QuadMesh = QuadMesh.new()
	back_mesh.size = PHASE_BAR_SIZE + Vector2(0.06, 0.06)
	var back: MeshInstance3D = MeshInstance3D.new()
	back.mesh = back_mesh
	back.material_override = _bar_back_material
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.add_child(back)
	var fill_mesh: QuadMesh = QuadMesh.new()
	fill_mesh.size = Vector2.ONE
	fill_mesh.center_offset = Vector3(0.5, 0.0, 0.0)
	var fill: MeshInstance3D = MeshInstance3D.new()
	fill.mesh = fill_mesh
	fill.material_override = fill_material
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill.position.x = -PHASE_BAR_SIZE.x * 0.5
	bar.add_child(fill)
	return bar


## A downed or dead player lies on the ground (falling forward); the dead are greyed
## out. A downed player's bars float over them.
func _update_fallen(player: PlayerFighter) -> void:
	if player == null:
		return
	var lying: bool = (player.downed or player.dead) and _body == null
	_body_root.rotation.x = -PI * 0.5 if lying else 0.0
	_body_root.position.y = fighter.body_radius if lying else 0.0
	_material.albedo_color = _color.lerp(DEAD_TINT, 0.75) if player.dead else _color
	_death_bar.visible = player.downed
	_revive_bar.visible = player.downed and player.revive_bar > 0.0
	if not player.downed:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	var facing: Basis = camera.global_basis if camera != null else PartyView.view_basis
	_fill_bar(_death_bar, facing, player.death_bar)
	_fill_bar(_revive_bar, facing, player.revive_bar)
	# Above on screen, whatever the camera's pitch.
	_revive_bar.position = Vector3(0.0, DOWN_BAR_HEIGHT, 0.0) + facing.y * (PHASE_BAR_SIZE.y + 0.12)


static func _fill_bar(bar: Node3D, facing: Basis, share: float) -> void:
	bar.global_basis = facing
	var fill: MeshInstance3D = bar.get_child(1) as MeshInstance3D
	fill.scale = Vector3(maxf(clampf(share, 0.0, 1.0) * PHASE_BAR_SIZE.x, 0.001), PHASE_BAR_SIZE.y, 1.0)


## Fills through wind-up and recovery, and hides once the phase is over.
func _update_phase_bar() -> void:
	var timeline: ActionTimeline = fighter.timeline
	var winding_up: bool = timeline.phase == ActionTimeline.Phase.WIND_UP
	var recovering: bool = timeline.phase == ActionTimeline.Phase.RECOVERY
	_phase_bar.visible = timing_bars and (winding_up or recovering) and not fighter.dead \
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


## A hit landed on this fighter (host or client: CombatArena forwards the session's
## hit_landed): flash, and a hit react on a body.
func show_hit(result: HitResult) -> void:
	if _animator != null:
		_animator.on_hit(result)
	_flash_left = FLASH_TIME
	if result.parried:
		_flash_color = Color(0.4, 1.0, 1.0)
	elif result.blocked:
		_flash_color = Color(0.5, 0.6, 1.0)
	elif result.periodic:
		_flash_color = Color(0.4, 1.0, 0.3)
	else:
		_flash_color = Color.WHITE


## The animated base body (Q42), in a placeholder look per player colour until
## characters choose theirs.
func _add_body(player: PlayerFighter) -> void:
	var look: Array = BodyView.placeholder_look(player.color_index)
	_body = BodyView.new()
	_body.name = "Body"
	_body_root.add_child(_body)
	_body.setup(look[0] as StringName, look[1] as Color)
	_body.show_gear(player.equipment)
	player.equipment_changed.connect(_on_equipment_changed)
	_material = _body.material
	_color = look[1] as Color
	_animator = CharacterAnimator.new()


## Gear on the body (E10 hook, BodyView.show_gear).
func _on_equipment_changed(player: PlayerFighter) -> void:
	if _body != null:
		_body.show_gear(player.equipment)


## An enemy's placeholder: a capsule with a nose that shows its facing.
func _add_capsule(target: Fighter, color: Color) -> void:
	var capsule: CapsuleMesh = CapsuleMesh.new()
	capsule.radius = target.body_radius
	capsule.height = maxf(target.body_height, target.body_radius * 2.0)
	_material = StandardMaterial3D.new()
	_material.albedo_color = color
	_material.emission_enabled = true
	_material.emission = Color.BLACK
	WorldStyle.exclude(_material)
	capsule.material = _material
	if target.team == Fighter.Team.ENEMIES:
		_base_glow = color * SPIRIT_GLOW
	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = capsule
	body.position.y = target.body_height * 0.5
	_body_root.add_child(body)

	var nose_mesh: BoxMesh = BoxMesh.new()
	nose_mesh.size = Vector3(0.16, 0.16, 0.4)
	var nose_material: StandardMaterial3D = StandardMaterial3D.new()
	nose_material.albedo_color = color.darkened(0.6)
	WorldStyle.exclude(nose_material)
	nose_mesh.material = nose_material
	var nose: MeshInstance3D = MeshInstance3D.new()
	nose.mesh = nose_mesh
	nose.position = Vector3(0.0, target.body_height * 0.75, -target.body_radius - 0.1)
	_body_root.add_child(nose)


func _update_body(player: PlayerFighter, delta: float, frozen: bool) -> void:
	if _body == null or player == null:
		return
	var velocity: Vector3 = player.velocity
	velocity.y = 0.0
	var right: Vector3 = Vector3(-player.facing.z, 0.0, player.facing.x)
	_animator.update(player, delta, velocity.length())
	_body.set_locomotion(Vector2(velocity.dot(right), velocity.dot(player.facing)), frozen or player.downed or player.dead)
	_body.show_pose(_animator.pose, _animator.full_body)


static func _flat_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material
