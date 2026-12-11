class_name WorldMaterials
extends RefCounted
## The materials a realized region shares (E6, E8), all on world_surface.gdshader: floors
## don't fade; walls, the canopy roof and features (trees, rocks) fade where they hide a
## player (WallFade feeds them).

const SHADER: Shader = preload("res://src/world/world_surface.gdshader")

var floor: ShaderMaterial = _make(false)
var walls: ShaderMaterial = _make(true)
var features: ShaderMaterial = _make(true)


## The materials that fade.
func fading() -> Array[ShaderMaterial]:
	return [walls, features]


static func _make(fades: bool) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("fade", fades)
	return material
