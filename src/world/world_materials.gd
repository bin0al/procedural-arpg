class_name WorldMaterials
extends RefCounted
## The materials a realized region shares (E6, E8). On world_surface.gdshader: floors
## don't fade and draw ground details; walls, the canopy roof and features (trees, rocks)
## fade where they hide a player. Plants (plants.gdshader) sway and part around players;
## water (water.gdshader) ripples. WallFade feeds the players' positions to the fading
## materials and the plants.

const SHADER: Shader = preload("res://src/world/world_surface.gdshader")
const PLANTS_SHADER: Shader = preload("res://src/world/plants.gdshader")
const WATER_SHADER: Shader = preload("res://src/world/water.gdshader")

var floor: ShaderMaterial = _make(false, true)
var walls: ShaderMaterial = _make(true)
var features: ShaderMaterial = _make(true)
var plants: ShaderMaterial = _shader(PLANTS_SHADER)
var water: ShaderMaterial = _shader(WATER_SHADER)


## The materials that fade.
func fading() -> Array[ShaderMaterial]:
	return [walls, features]


## The materials that need the players' positions.
func following_players() -> Array[ShaderMaterial]:
	return [walls, features, plants]


static func _make(fades: bool, details: bool = false) -> ShaderMaterial:
	var material: ShaderMaterial = _shader(SHADER)
	material.set_shader_parameter("fade", fades)
	material.set_shader_parameter("details", details)
	return material


static func _shader(shader: Shader) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader
	return material
