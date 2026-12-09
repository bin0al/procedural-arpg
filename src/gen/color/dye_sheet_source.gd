extends ContactSheetSource
## Contact sheet for the dye rule. One cell per hue step: the CPU reference (OkLab) on
## top, the shader version (oklab.gdshaderinc) below. They should look identical.
## Lightness runs left to right, chroma from max_chroma (top) to 0 (bottom). Gamut
## clipping shows where high chroma can't be reached at a given lightness.

const PREVIEW_SHADER: Shader = preload("res://src/gen/color/dye_preview.gdshader")

@export var hue_step_degrees: float = 30.0
@export var max_chroma: float = 0.32
@export var resolution: Vector2i = Vector2i(96, 32)


func build_cell(seed_value: int) -> Node:
	var hue: float = _hue(seed_value)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)

	var cpu: TextureRect = TextureRect.new()
	cpu.texture = ImageTexture.create_from_image(render_cpu(hue))
	cpu.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cpu.stretch_mode = TextureRect.STRETCH_SCALE
	cpu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(cpu)

	var gpu: ColorRect = ColorRect.new()
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = PREVIEW_SHADER
	material.set_shader_parameter("hue", hue)
	material.set_shader_parameter("max_chroma", max_chroma)
	gpu.material = material
	gpu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gpu)
	return column


func cell_title(seed_value: int) -> String:
	return "hue %d°  (CPU / GPU)" % roundi(rad_to_deg(_hue(seed_value)))


## CPU reference image: same axes as dye_preview.gdshader, sampled at pixel centres.
func render_cpu(hue: float) -> Image:
	var image: Image = Image.create_empty(resolution.x, resolution.y, false, Image.FORMAT_RGB8)
	for y: int in resolution.y:
		var chroma: float = max_chroma * (1.0 - (y + 0.5) / resolution.y)
		for x: int in resolution.x:
			image.set_pixel(x, y, OkLab.dye((x + 0.5) / resolution.x, chroma, hue))
	return image


func _hue(seed_value: int) -> float:
	return deg_to_rad(fposmod(seed_value * hue_step_degrees, 360.0))
