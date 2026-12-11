class_name WorldStyle
extends Node
## The style test's candidate looks (E8, Q5): the same generated scene in three
## treatments, switchable while playing (F7) so they can be compared in motion.
## Presentation only. Each look sets the environment, the sun, a pool of light around
## each player, and the full-screen pass (style_pass.gdshader) on every camera:
##
## - lit: flat-shaded facets, a dark limited palette, hard light, fog and light pools.
## - dither: the same scene quantized to the biome's palette with ordered dithering.
## - engraved: ink hatching on washed paper, with outlines.
##
## Once Q5 picks a look, its settings move into the biome's data and this test goes.

enum Look { LIT, DITHER, ENGRAVED }

const NAMES: PackedStringArray = ["lit", "dither", "engraved"]
const PASS_SHADER: Shader = preload("res://src/world/style/style_pass.gdshader")
## The forest's palette for the dither look (sRGB).
const FOREST_PALETTE: PackedStringArray = ["#0a0d0c", "#17221a", "#263a25", "#43602f", "#5b7a37", "#7d8f48", "#33281f", "#5f4d37", "#9c8560", "#d3c59f", "#3c4b5a", "#e0b070"]
const LIGHT_HEIGHT: float = 3.0
const CYCLE_KEY: Key = KEY_F7

var look: Look = Look.LIT
var environment: Environment
var sun: DirectionalLight3D
## Players get a light each, if set.
var world: CombatWorld
## The material on every camera's pass quad.
var pass_material: ShaderMaterial = ShaderMaterial.new()

var _quads: Array[MeshInstance3D] = []
var _lights: Dictionary[Node3D, OmniLight3D] = {}
var _label: Label
var _label_time: float = 0.0


func _init() -> void:
	name = "WorldStyle"
	pass_material.shader = PASS_SHADER
	pass_material.render_priority = Material.RENDER_PRIORITY_MAX
	var colors: PackedVector3Array = PackedVector3Array()
	var labs: PackedVector3Array = PackedVector3Array()
	for hex: String in FOREST_PALETTE:
		var linear: Color = Color.html(hex).srgb_to_linear()
		colors.append(Vector3(linear.r, linear.g, linear.b))
		labs.append(OkLab.from_color(Color.html(hex)))
	pass_material.set_shader_parameter("palette", colors)
	pass_material.set_shader_parameter("palette_lab", labs)
	pass_material.set_shader_parameter("palette_size", colors.size())


func _ready() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16.0, 40.0)
	_label.add_theme_font_size_override("font_size", 22)
	_label.visible = false
	layer.add_child(_label)


## The look named by `--style=<name>` on the command line, else `fallback`.
static func look_from_args(fallback: Look = Look.LIT) -> Look:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--style=") and NAMES.has(arg.trim_prefix("--style=")):
			return NAMES.find(arg.trim_prefix("--style=")) as Look
	return fallback


## Gives `camera` the full-screen pass.
func attach(camera: Camera3D) -> void:
	var quad: MeshInstance3D = MeshInstance3D.new()
	quad.name = "StylePass"
	var mesh: QuadMesh = QuadMesh.new()
	mesh.material = pass_material
	quad.mesh = mesh
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(quad)
	_quads.append(quad)


func apply(new_look: Look) -> void:
	look = new_look
	if environment != null and sun != null:
		configure(environment, sun, look)
	pass_material.set_shader_parameter("mode", int(look))
	for target: Node3D in _lights:
		_tune_light(_lights[target])


## Sets an environment and sun for a look.
static func configure(env: Environment, light: DirectionalLight3D, which: Look) -> void:
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	light.shadow_enabled = true
	if which == Look.ENGRAVED:
		env.background_color = Color(0.86, 0.82, 0.72)
		env.ambient_light_color = Color(0.72, 0.7, 0.66)
		env.ambient_light_energy = 0.8
		env.tonemap_exposure = 1.0
		env.fog_enabled = false
		light.light_color = Color(1.0, 0.97, 0.9)
		light.light_energy = 1.4
	else:
		env.background_color = Color(0.02, 0.025, 0.03)
		env.ambient_light_color = Color(0.32, 0.4, 0.55)
		env.ambient_light_energy = 0.45
		env.tonemap_exposure = 1.5
		env.fog_enabled = true
		env.fog_light_color = Color(0.05, 0.07, 0.09)
		env.fog_density = 0.006
		env.fog_sky_affect = 0.0
		light.light_color = Color(1.0, 0.86, 0.68)
		light.light_energy = 1.3


## Keeps a light over `target` (a player) until it leaves the tree.
func add_light(target: Node3D) -> void:
	if _lights.has(target):
		return
	var light: OmniLight3D = OmniLight3D.new()
	light.name = "PlayerLight"
	light.light_color = Color(1.0, 0.76, 0.48)
	light.omni_attenuation = 1.4
	_tune_light(light)
	add_child(light)
	_lights[target] = light


func _tune_light(light: OmniLight3D) -> void:
	light.light_energy = 0.8 if look == Look.ENGRAVED else 3.5
	light.omni_range = 14.0


func _process(delta: float) -> void:
	if world != null:
		for fighter: Fighter in world.fighters:
			if fighter is PlayerFighter:
				add_light(fighter)
	for target: Node3D in _lights.keys():
		var light: OmniLight3D = _lights[target]
		if not is_instance_valid(target) or not target.is_inside_tree() or (target is Fighter and (target as Fighter).dead):
			if not is_instance_valid(target) or not target.is_inside_tree():
				light.queue_free()
				_lights.erase(target)
			else:
				light.visible = false
			continue
		light.visible = true
		light.global_position = target.global_position + Vector3(0.0, LIGHT_HEIGHT, 0.0)
	if _label != null and _label.visible:
		_label_time -= delta
		_label.visible = _label_time > 0.0


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == CYCLE_KEY:
		apply(((int(look) + 1) % NAMES.size()) as Look)
		_label.text = "Style: %s  (F7 cycles)" % NAMES[look]
		_label.visible = true
		_label_time = 2.5
		get_viewport().set_input_as_handled()
