extends ContactSheetSource
## Contact sheet for PixelSdf. Each cell: a random mirrored pixel motif (stand-in for
## authored art), its distance field, and the field rendered magnified with an outline.

const PREVIEW_SHADER: Shader = preload("res://src/gen/sdf/sdf_preview.gdshader")

@export var motif_size: Vector2i = Vector2i(11, 11)
@export var scale: int = 8
@export var spread: float = 2.0
@export var padding: int = 2


func build_cell(seed_value: int) -> Node:
	var mask: PackedByteArray = example_motif(seed_value)
	var field: Image = PixelSdf.generate(mask, motif_size.x, motif_size.y, scale, spread, padding)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(_panel(ImageTexture.create_from_image(_mask_image(mask)), CanvasItem.TEXTURE_FILTER_NEAREST))
	var field_texture: ImageTexture = ImageTexture.create_from_image(field)
	row.add_child(_panel(field_texture, CanvasItem.TEXTURE_FILTER_LINEAR))

	var rendered: ColorRect = ColorRect.new()
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = PREVIEW_SHADER
	material.set_shader_parameter("field", field_texture)
	material.set_shader_parameter("spread", spread)
	rendered.material = material
	rendered.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rendered)
	return row


func cell_title(seed_value: int) -> String:
	return "seed %d: art / field / rendered" % seed_value


## Left-right mirrored random motif with a padding of empty art pixels at the edges.
func example_motif(seed_value: int) -> PackedByteArray:
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(seed_value, "example.motif"))
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(motif_size.x * motif_size.y)
	var half: int = (motif_size.x + 1) >> 1
	for y: int in range(1, motif_size.y - 1):
		for x: int in range(1, half):
			if rng.randf() < 0.5:
				mask[y * motif_size.x + x] = 1
				mask[y * motif_size.x + (motif_size.x - 1 - x)] = 1
	return mask


func _mask_image(mask: PackedByteArray) -> Image:
	var image: Image = Image.create_empty(motif_size.x, motif_size.y, false, Image.FORMAT_L8)
	for y: int in motif_size.y:
		for x: int in motif_size.x:
			image.set_pixel(x, y, Color.WHITE if mask[y * motif_size.x + x] != 0 else Color(0.2, 0.2, 0.2))
	return image


func _panel(texture: Texture2D, filter: CanvasItem.TextureFilter) -> TextureRect:
	var rect: TextureRect = TextureRect.new()
	rect.texture = texture
	rect.texture_filter = filter
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return rect
