extends Node3D
## Body lab: candidate bodies side by side, playing retargeted clips, seen from the
## game camera (left) and straight on, close up, as on the inventory screen (right).
##
## Every body and clip library is imported with a humanoid bone map
## (assets/characters/bone_map_ue.tres), so any clip plays on any body. Each body is shown
## once per skin tone, as a material over the whole mesh (joint bands included).
##
## Controls: left/right change the clip, up/down change the close-up body, Space pauses,
## Tab toggles the 1.8 m capsule beside each body, F frames the close-up on the face.
## Flags (after `--`): --clip=NAME, --close=N, --face, --tour (step through the clips every
## TOUR_SECONDS, for --write-movie), --speed=F.

const BODIES: Array[String] = [
	"res://assets/characters/bodies/mannequin_m.glb",
	"res://assets/characters/bodies/mannequin_f.glb",
]
## Light, mid and deep placeholder skin tones (sRGB).
const SKIN_TONES: Array[Color] = [Color("e2b9a0"), Color("b0866f"), Color("6b4636")]
const SKIN_ROUGHNESS: float = 0.62
## Clip sets pulled from the asset vault (tools/asset-pull/assets.json), keyed by prefix.
const LIBRARIES: Dictionary[String, String] = {
	"locomotion": "res://assets/characters/animations/locomotion.glb",
	"melee": "res://assets/characters/animations/melee.glb",
	"ranged_magic": "res://assets/characters/animations/ranged_magic.glb",
	"reactions": "res://assets/characters/animations/reactions.glb",
}
## Clips shown first, in this order: the M1 set by weapon type.
const FEATURED: Array[String] = [
	"locomotion/Idle", "locomotion/Walk_Fwd", "locomotion/Jog_Fwd", "locomotion/Jog_Left",
	"locomotion/Sprint", "locomotion/Dodge_Left", "locomotion/Roll",
	"melee/Sword_Regular_A", "melee/Sword_Regular_A_Rec", "melee/Sword_Regular_B",
	"melee/Sword_Regular_C", "melee/Sword_Light_A", "melee/Sword_Light_Combo", "melee/Sword_Block",
	"melee/Idle_Shield", "melee/Shield_OneShot",
	"ranged_magic/Bow_Notch", "ranged_magic/Bow_Shoot", "ranged_magic/Pistol_Aim_Neutral",
	"ranged_magic/Pistol_Shoot", "ranged_magic/Pistol_Reload", "ranged_magic/Spell_Simple_Shoot",
	"ranged_magic/Spell_Double_Shoot",
	"reactions/Hit_Chest", "reactions/Hit_Knockback", "reactions/IdleToLay", "reactions/LayToIdle",
	"reactions/Death01", "reactions/Drink",
]
const SPACING: float = 1.6
const TOUR_SECONDS: float = 2.5
const PITCH_DEGREES: float = 68.0
const GAME_FOV: float = 40.0
const GAME_DISTANCE: float = 24.0

var _bodies: Array[Node3D] = []
var _players: Array[AnimationPlayer] = []
var _capsules: Array[MeshInstance3D] = []
var _clips: PackedStringArray = []
var _clip: int = 0
var _close: int = 0
var _tour: bool = false
var _tour_time: float = 0.0
var _speed: float = 1.0
var _close_camera: Camera3D
var _face: bool = false
var _label: Label


func _ready() -> void:
	var args: Dictionary[String, String] = _args()
	_tour = args.has("tour")
	_speed = float(args.get("speed", "1.0"))
	_close = int(args.get("close", "0"))
	_face = args.has("face")
	var library: AnimationLibrary = _gather_clips()
	_build_stage()
	var count: int = BODIES.size() * SKIN_TONES.size()
	for tone: int in SKIN_TONES.size():
		for b: int in BODIES.size():
			_add_body(BODIES[b], tone * BODIES.size() + b, count, library, SKIN_TONES[tone])
	_build_views()
	var wanted: String = args.get("clip", "")
	if wanted != "" and _clips.has(wanted):
		_clip = _clips.find(wanted)
	_close = clampi(_close, 0, _bodies.size() - 1)
	_play()


func _process(delta: float) -> void:
	if _tour:
		_tour_time += delta
		if _tour_time >= TOUR_SECONDS:
			_tour_time = 0.0
			_step_clip(1)
	var body: Node3D = _bodies[_close]
	if _face:
		var skeleton: Skeleton3D = body.find_child("GeneralSkeleton", true, false) as Skeleton3D
		var head: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"Head"))
		var face: Vector3 = head.origin + Vector3(0.0, 0.1, 0.0)
		_close_camera.fov = 30.0
		_close_camera.global_position = face + Vector3(0.12, 0.03, 0.75)
		_close_camera.look_at(face)
	else:
		var focus: Vector3 = body.global_position + Vector3(0.0, 0.9, 0.0)
		_close_camera.fov = 35.0
		_close_camera.global_position = focus + Vector3(0.0, 0.1, 4.0)
		_close_camera.look_at(focus)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_right"):
		_step_clip(1)
	elif event.is_action_pressed("ui_left"):
		_step_clip(-1)
	elif event.is_action_pressed("ui_down"):
		_close = (_close + 1) % _bodies.size()
		_update_label()
	elif event.is_action_pressed("ui_up"):
		_close = (_close + _bodies.size() - 1) % _bodies.size()
		_update_label()
	elif event.is_action_pressed("ui_accept"):
		for player: AnimationPlayer in _players:
			player.speed_scale = 0.0 if player.speed_scale > 0.0 else _speed
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_TAB:
		for capsule: MeshInstance3D in _capsules:
			capsule.visible = not capsule.visible
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_F:
		_face = not _face


## Copies every clip from the library scenes into one library, named prefix/clip.
func _gather_clips() -> AnimationLibrary:
	var library: AnimationLibrary = AnimationLibrary.new()
	var rest: PackedStringArray = []
	for prefix: String in LIBRARIES:
		var scene: Node = (load(LIBRARIES[prefix]) as PackedScene).instantiate()
		var source: AnimationPlayer = scene.get_node("AnimationPlayer") as AnimationPlayer
		for clip_name: StringName in source.get_animation_list():
			if clip_name == &"A_TPose" or clip_name == &"RESET":
				continue
			var key: String = "%s/%s" % [prefix, clip_name]
			library.add_animation(StringName(key.replace("/", "_")), source.get_animation(clip_name).duplicate() as Animation)
			rest.append(key)
		scene.free()
	for key: String in FEATURED:
		if rest.has(key):
			_clips.append(key)
	rest.sort()
	for key: String in rest:
		if not _clips.has(key):
			_clips.append(key)
	return library


func _build_stage() -> void:
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.16, 0.17, 0.19)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.6, 0.6, 0.62)
	environment.ambient_light_energy = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	key_light.light_energy = 1.6
	key_light.light_color = Color(1.0, 0.97, 0.92)
	key_light.shadow_enabled = true
	add_child(key_light)
	var rim: DirectionalLight3D = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20.0, 200.0, 0.0)
	rim.light_energy = 0.7
	rim.light_color = Color(0.85, 0.9, 1.0)
	add_child(rim)

	var floor_mesh: PlaneMesh = PlaneMesh.new()
	floor_mesh.size = Vector2(30.0, 30.0)
	var floor_material: StandardMaterial3D = StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.32, 0.34, 0.3)
	floor_mesh.material = floor_material
	var floor_node: MeshInstance3D = MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	add_child(floor_node)


func _add_body(path: String, index: int, count: int, library: AnimationLibrary, skin: Color) -> void:
	var body: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	body.name = "%s_%s" % [path.get_file().get_basename(), skin.to_html(false)]
	body.position = Vector3((index - (count - 1) * 0.5) * SPACING, 0.0, 0.0)
	add_child(body)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = skin
	material.roughness = SKIN_ROUGHNESS
	for mesh: Node in body.find_children("*", "MeshInstance3D", true, false):
		var instance: MeshInstance3D = mesh as MeshInstance3D
		for surface: int in instance.mesh.get_surface_count():
			instance.set_surface_override_material(surface, material)
	var own: Node = body.get_node_or_null("AnimationPlayer")
	if own != null:
		body.remove_child(own)
		own.queue_free()
	var player: AnimationPlayer = AnimationPlayer.new()
	body.add_child(player)
	player.root_node = player.get_path_to(body)
	player.add_animation_library(&"", library)
	player.speed_scale = _speed
	player.animation_finished.connect(_on_finished.bind(player))
	_bodies.append(body)
	_players.append(player)

	var capsule_mesh: CapsuleMesh = CapsuleMesh.new()
	capsule_mesh.radius = 0.35
	capsule_mesh.height = 1.8
	var capsule_material: StandardMaterial3D = StandardMaterial3D.new()
	capsule_material.albedo_color = Color(0.9, 0.5, 0.2, 0.35)
	capsule_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	capsule_mesh.material = capsule_material
	var capsule: MeshInstance3D = MeshInstance3D.new()
	capsule.mesh = capsule_mesh
	capsule.position = body.position + Vector3(SPACING * 0.5, 0.9, 0.0)
	capsule.visible = false
	add_child(capsule)
	_capsules.append(capsule)


## Left: the game camera's angle and nearest zoom. Right: straight on, close up.
func _build_views() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 4)
	layer.add_child(row)

	var game_camera: Camera3D = Camera3D.new()
	game_camera.fov = GAME_FOV
	var pitch: float = deg_to_rad(PITCH_DEGREES)
	game_camera.position = Vector3(0.0, sin(pitch), cos(pitch)) * GAME_DISTANCE + Vector3(0.0, 0.9, 0.0)
	_add_view(row, game_camera, 1.0)
	game_camera.look_at(Vector3(0.0, 0.9, 0.0))

	_close_camera = Camera3D.new()
	_close_camera.fov = 35.0
	_add_view(row, _close_camera, 1.0)

	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(panel)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 18)
	panel.add_child(_label)


func _add_view(row: HBoxContainer, camera: Camera3D, stretch: float) -> void:
	var container: SubViewportContainer = SubViewportContainer.new()
	container.stretch = true
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_stretch_ratio = stretch
	row.add_child(container)
	var viewport: SubViewport = SubViewport.new()
	viewport.msaa_3d = Viewport.MSAA_4X
	container.add_child(viewport)
	viewport.add_child(camera)
	camera.current = true


func _step_clip(direction: int) -> void:
	_clip = (_clip + direction + _clips.size()) % _clips.size()
	_play()


func _play() -> void:
	var anim_name: StringName = StringName(_clips[_clip].replace("/", "_"))
	for player: AnimationPlayer in _players:
		player.play(anim_name, 0.15)
		player.speed_scale = _speed
	_update_label()


## Clips that don't loop replay after a short hold, so one-shots can be watched.
func _on_finished(anim_name: StringName, player: AnimationPlayer) -> void:
	get_tree().create_timer(0.4).timeout.connect(func() -> void:
		if player.current_animation == "" and player.assigned_animation == anim_name:
			player.play(anim_name, 0.0))


func _update_label() -> void:
	_label.text = "%s  (%d/%d)   close-up: %s" % [_clips[_clip], _clip + 1, _clips.size(), _bodies[_close].name]


func _args() -> Dictionary[String, String]:
	var result: Dictionary[String, String] = {}
	for arg: String in OS.get_cmdline_user_args():
		var trimmed: String = arg.trim_prefix("--")
		var parts: PackedStringArray = trimmed.split("=", true, 1)
		result[parts[0]] = parts[1] if parts.size() > 1 else ""
	return result
