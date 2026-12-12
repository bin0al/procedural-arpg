class_name WorldStyle
extends Node
## The game's look (Q5: dither, art-direction.md). Presentation only. Sets the dark, lit
## scene (environment, sun, a pool of light over each player) and puts a full-screen pass
## (style_pass.gdshader) on every camera that dithers the frame to the biome's palette,
## from its feature kit's `dither` block (FeatureKit.Dither). Until a palette is set, or
## with `-- --no-dither`, the frame shows as rendered.
##
## Characters stay out of the pass so their colours (and later dyes) show true: their
## materials draw after it (`exclude`).

const PASS_SHADER: Shader = preload("res://src/world/style/style_pass.gdshader")
const LIGHT_HEIGHT: float = 3.0
const NO_DITHER_FLAG: String = "--no-dither"
## The pass draws first among transparent objects. Anything excluded draws after it.
const PASS_PRIORITY: int = Material.RENDER_PRIORITY_MIN
const EXCLUDED_PRIORITY: int = 0

var environment: Environment
var sun: DirectionalLight3D
## Players get a light each, if set.
var world: CombatWorld
## The material on every camera's pass quad.
var pass_material: ShaderMaterial = ShaderMaterial.new()

var _quads: Array[MeshInstance3D] = []
var _lights: Dictionary[Node3D, OmniLight3D] = {}
var _dithering: bool = false


func _init() -> void:
	name = "WorldStyle"
	pass_material.shader = PASS_SHADER
	# First among transparent objects: the screen it reads holds only the opaque scene,
	# and anything drawn before it would be painted over. Combat markers (bars, swing
	# arcs, rings, aim lines, damage numbers) and characters draw after it, unstyled.
	pass_material.render_priority = PASS_PRIORITY


func _ready() -> void:
	if environment != null and sun != null:
		configure(environment, sun)


## True when the command line turns dithering off (`-- --no-dither`), to see the frame as
## rendered.
static func dither_off_by_args() -> bool:
	return OS.get_cmdline_user_args().has(NO_DITHER_FLAG)


## Draws `material` after the pass, so it keeps its own colours: for characters and
## their gear. It joins the transparent queue at full opacity and still writes depth.
static func exclude(material: BaseMaterial3D) -> void:
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	material.render_priority = EXCLUDED_PRIORITY


## Gives `camera` the full-screen pass.
func attach(camera: Camera3D) -> void:
	var quad: MeshInstance3D = MeshInstance3D.new()
	quad.name = "StylePass"
	var mesh: QuadMesh = QuadMesh.new()
	mesh.material = pass_material
	quad.mesh = mesh
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.visible = _dithering
	camera.add_child(quad)
	_quads.append(quad)


## Dithers to a biome's palette; null (or `--no-dither`) shows the frame as rendered.
func use_dither(dither: FeatureKit.Dither) -> void:
	_dithering = dither != null and not dither_off_by_args()
	for quad: MeshInstance3D in _quads:
		quad.visible = _dithering
	if not _dithering:
		return
	var colors: PackedVector3Array = PackedVector3Array()
	var labs: PackedVector3Array = PackedVector3Array()
	for color: Color in dither.palette:
		var linear: Color = color.srgb_to_linear()
		colors.append(Vector3(linear.r, linear.g, linear.b))
		labs.append(OkLab.from_color(color))
	pass_material.set_shader_parameter("palette", colors)
	pass_material.set_shader_parameter("palette_lab", labs)
	pass_material.set_shader_parameter("palette_size", colors.size())
	pass_material.set_shader_parameter("rows_per_cell", dither.cell_rows)
	pass_material.set_shader_parameter("hue_weight", dither.hue_weight)


## True while the pass is dithering.
func is_dithering() -> bool:
	return _dithering


## Sets the dark, lit scene the pass works on.
static func configure(env: Environment, light: DirectionalLight3D) -> void:
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	light.shadow_enabled = true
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
	light.light_energy = 3.5
	light.omni_range = 14.0
	add_child(light)
	_lights[target] = light


func _process(_delta: float) -> void:
	if world != null:
		for fighter: Fighter in world.fighters:
			if fighter is PlayerFighter:
				add_light(fighter)
	for target: Node3D in _lights.keys():
		var light: OmniLight3D = _lights[target]
		if not is_instance_valid(target) or not target.is_inside_tree():
			light.queue_free()
			_lights.erase(target)
			continue
		if target is Fighter and (target as Fighter).dead:
			light.visible = false
			continue
		light.visible = true
		light.global_position = target.global_position + Vector3(0.0, LIGHT_HEIGHT, 0.0)
