class_name WorldStyle
extends Node
## The game's look (Q5: dither, art-direction.md). Presentation only. Sets the dark, lit
## scene (environment, sun, a pool of light over each player) and puts full-screen passes
## (style_pass.gdshader) on every camera that dither the frame to the region's palettes
## (Palette, RegionPalettes): one pass per palette, each drawing only where the stencil
## buffer holds that palette's number, which the world's materials write (WorldMaterials).
## Until palettes are set, or with `-- --no-dither`, the frame shows as rendered.
##
## While dithering, the engine's tonemapper is linear at exposure 1 and the passes apply
## the scene's exposure and filmic curve themselves, so palette colours reach the screen
## exactly as authored.
##
## Characters stay out of the passes so their colours (and later dyes) show true: their
## materials draw after them (`exclude`).

const PASS_SHADER: Shader = preload("res://src/world/style/style_pass.gdshader")
const LIGHT_HEIGHT: float = 3.0
const NO_DITHER_FLAG: String = "--no-dither"
## The passes draw first among transparent objects. Anything excluded draws after them.
const PASS_PRIORITY: int = Material.RENDER_PRIORITY_MIN
const EXCLUDED_PRIORITY: int = 0
## Screen rows per dither cell row: 1-pixel cells at 1080p, 2 at 1440p, 3 at 4K. One
## grid for every palette, so their dither patterns line up.
const CELL_ROWS: float = 700.0
## The scene's tonemapping: filmic at this exposure and white point.
const EXPOSURE: float = 1.5
const WHITE: float = 1.0

var environment: Environment
var sun: DirectionalLight3D
## Players get a light each, if set.
var world: CombatWorld
## One pass material per palette in use, by palette number.
var pass_materials: Array[ShaderMaterial] = []

var _cameras: Array[Camera3D] = []
var _quads: Array[MeshInstance3D] = []
var _lights: Dictionary[Node3D, OmniLight3D] = {}

## Stencil-testing copies of the pass shader, by palette number.
static var _pass_shaders: Dictionary[int, Shader] = {}


func _init() -> void:
	name = "WorldStyle"


func _ready() -> void:
	if environment != null and sun != null:
		configure(environment, sun)
		_tonemap(environment, is_dithering())


## True when the command line turns dithering off (`-- --no-dither`), to see the frame as
## rendered.
static func dither_off_by_args() -> bool:
	return OS.get_cmdline_user_args().has(NO_DITHER_FLAG)


## Draws `material` after the passes, so it keeps its own colours: for characters and
## their gear. It joins the transparent queue at full opacity and still writes depth.
static func exclude(material: BaseMaterial3D) -> void:
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	material.render_priority = EXCLUDED_PRIORITY


## Gives `camera` the passes, now and whenever the palettes change.
func attach(camera: Camera3D) -> void:
	_cameras.append(camera)
	_add_quads(camera)


## Dithers each palette number to its palette (`names[n]`, from data/palettes/); empty,
## or `--no-dither`, shows the frame as rendered.
func use_palettes(names: PackedStringArray) -> void:
	for quad: MeshInstance3D in _quads:
		quad.queue_free()
	_quads.clear()
	pass_materials.clear()
	if not dither_off_by_args():
		var loaded: Palette.Set = Palette.load_dir()
		for number: int in names.size():
			var palette: Palette = loaded.get_palette(names[number])
			if palette == null:
				push_error("WorldStyle: no palette \"%s\" in %s" % [names[number], Palette.DIR])
				pass_materials.clear()
				break
			pass_materials.append(pass_material(palette, number))
	if environment != null:
		_tonemap(environment, is_dithering())
	for camera: Camera3D in _cameras:
		_add_quads(camera)


## True while the passes are dithering.
func is_dithering() -> bool:
	return not pass_materials.is_empty()


## A pass material that dithers stencil value `number` to `palette`.
static func pass_material(palette: Palette, number: int) -> ShaderMaterial:
	if not _pass_shaders.has(number):
		var shader: Shader = Shader.new()
		shader.code = PASS_SHADER.code.replace("shader_type spatial;", "shader_type spatial;\nstencil_mode read, compare_equal, %d;" % number)
		_pass_shaders[number] = shader
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _pass_shaders[number]
	# First among transparent objects: the screen they read holds only the opaque scene,
	# and anything drawn before would be painted over. Combat markers (bars, swing arcs,
	# rings, aim lines, damage numbers) and characters draw after, unstyled.
	material.render_priority = PASS_PRIORITY
	var colors: PackedVector3Array = PackedVector3Array()
	var labs: PackedVector3Array = PackedVector3Array()
	for color: Color in palette.colors:
		colors.append(Vector3(color.r, color.g, color.b))
		labs.append(OkLab.from_color(color))
	material.set_shader_parameter("palette", colors)
	material.set_shader_parameter("palette_lab", labs)
	material.set_shader_parameter("palette_size", colors.size())
	material.set_shader_parameter("hue_weight", palette.hue_weight)
	material.set_shader_parameter("rows_per_cell", CELL_ROWS)
	material.set_shader_parameter("exposure", EXPOSURE)
	material.set_shader_parameter("white", WHITE)
	return material


## Sets the dark, lit scene the passes work on.
static func configure(env: Environment, light: DirectionalLight3D) -> void:
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_tonemap(env, false)
	light.shadow_enabled = true
	env.background_color = Color(0.02, 0.025, 0.03)
	env.ambient_light_color = Color(0.32, 0.4, 0.55)
	env.ambient_light_energy = 0.45
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.07, 0.09)
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	light.light_color = Color(1.0, 0.86, 0.68)
	light.light_energy = 1.3


## Filmic at EXPOSURE, or linear at 1 while the passes apply it themselves.
static func _tonemap(env: Environment, in_pass: bool) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR if in_pass else Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0 if in_pass else EXPOSURE
	env.tonemap_white = WHITE


func _add_quads(camera: Camera3D) -> void:
	for material: ShaderMaterial in pass_materials:
		var quad: MeshInstance3D = MeshInstance3D.new()
		quad.name = "StylePass"
		var mesh: QuadMesh = QuadMesh.new()
		mesh.material = material
		quad.mesh = mesh
		quad.extra_cull_margin = 16384.0
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		camera.add_child(quad)
		_quads.append(quad)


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
