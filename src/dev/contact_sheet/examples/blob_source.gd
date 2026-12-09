extends ContactSheetSource
## Example 2D source: random-walk blob bitmaps. Shows the image-cell path; real
## generators replace it.

@export var size: int = 32
@export var steps: int = 500

const _STEPS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


func build_cell(seed_value: int) -> Node:
	return image_cell(generate(seed_value))


## Pure: same seed, same image.
func generate(seed_value: int) -> Image:
	var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive_named(seed_value, "example.blob"))
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var limit: Vector2i = Vector2i(size - 1, size - 1)
	var position: Vector2i = Vector2i(size >> 1, size >> 1)
	for i: int in steps:
		image.set_pixelv(position, Color(0.86, 0.74, 0.52))
		position = (position + _STEPS[rng.randi_range(0, 3)]).clamp(Vector2i.ZERO, limit)
	return image
