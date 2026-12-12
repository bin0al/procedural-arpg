class_name WorldMaterials
extends RefCounted
## The materials a realized region shares (E6, E8). On world_surface.gdshader: floors
## don't fade and draw ground details; walls, the canopy roof and features (trees, rocks)
## fade where they hide a player. Plants (plants.gdshader) sway and part around players;
## water (water.gdshader) ripples. WallFade feeds the players' positions to the fading
## materials and the plants.
##
## Each dither palette a region uses (RegionPalettes) gets its own group of materials,
## whose shaders write the palette's number to the stencil buffer so WorldStyle dithers
## those pixels to that palette (Q5). Every group writes, palette 0 included, so a pixel
## always carries the number of whatever is drawn there, whatever order things draw in.

const SHADER: Shader = preload("res://src/world/world_surface.gdshader")
const PLANTS_SHADER: Shader = preload("res://src/world/plants.gdshader")
const WATER_SHADER: Shader = preload("res://src/world/water.gdshader")


## One palette's materials.
class Group:
	var floor: ShaderMaterial
	var walls: ShaderMaterial
	var features: ShaderMaterial
	var plants: ShaderMaterial
	var water: ShaderMaterial


## The direction from the ground toward the camera, for the fading materials (the
## shader's default until WallFade sets the camera's).
var camera_direction: Vector3 = Vector3(0.0, 0.927, 0.375):
	set(value):
		camera_direction = value
		for material: ShaderMaterial in fading():
			material.set_shader_parameter("camera_direction", value)

## Palette 0's materials.
var floor: ShaderMaterial:
	get:
		return group(0).floor
var walls: ShaderMaterial:
	get:
		return group(0).walls
var features: ShaderMaterial:
	get:
		return group(0).features
var plants: ShaderMaterial:
	get:
		return group(0).plants
var water: ShaderMaterial:
	get:
		return group(0).water

var _groups: Dictionary[int, Group] = {}

## Stencil-writing copies of the shaders, by "<path>#<palette>", shared by every region.
static var _shaders: Dictionary[String, Shader] = {}


## The materials for palette number `palette`, made the first time they're asked for.
func group(palette: int) -> Group:
	if not _groups.has(palette):
		var made: Group = Group.new()
		made.floor = _make(SHADER, palette, false, true)
		made.walls = _make(SHADER, palette, true)
		made.features = _make(SHADER, palette, true)
		made.plants = _make(PLANTS_SHADER, palette)
		made.water = _make(WATER_SHADER, palette)
		made.walls.set_shader_parameter("camera_direction", camera_direction)
		made.features.set_shader_parameter("camera_direction", camera_direction)
		_groups[palette] = made
	return _groups[palette]


## The materials that fade.
func fading() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for made: Group in _groups.values():
		out.append_array([made.walls, made.features])
	return out


## The materials that need the players' positions.
func following_players() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for made: Group in _groups.values():
		out.append_array([made.walls, made.features, made.plants])
	return out


## A copy of `shader` that writes `palette` to the stencil buffer.
static func stencil_shader(shader: Shader, palette: int) -> Shader:
	var key: String = "%s#%d" % [shader.resource_path, palette]
	if not _shaders.has(key):
		var copy: Shader = Shader.new()
		copy.code = shader.code.replace("shader_type spatial;", "shader_type spatial;\nstencil_mode write, compare_always, %d;" % palette)
		_shaders[key] = copy
	return _shaders[key]


static func _make(shader: Shader, palette: int, fades: bool = false, details: bool = false) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = stencil_shader(shader, palette)
	if shader == SHADER:
		material.set_shader_parameter("fade", fades)
		material.set_shader_parameter("details", details)
	return material
