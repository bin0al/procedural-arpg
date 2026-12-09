class_name ContactSheetSource
extends Resource
## Supplies one cell per seed to a ContactSheet. Subclass this once per generator.
##
## Keep the generator call pure: generate the data for the seed, then build a visual
## from it here. The sheet owns the returned node.


## Returns the cell for one seed:
## - a Control, drawn as-is and sized to the cell;
## - a Node2D, rendered in its own viewport;
## - a Node3D, rendered in its own world. A camera framing the visible bounds, a light
##   and an environment are added unless the cell brings its own.
func build_cell(_seed_value: int) -> Node:
	push_error("%s does not implement build_cell()" % resource_path)
	return null


func cell_title(seed_value: int) -> String:
	return "seed %d" % seed_value


func sheet_title() -> String:
	var script: Script = get_script()
	return script.resource_path.get_file().get_basename() if script != null else "contact sheet"


## Cell showing an image at integer-friendly scale with nearest filtering (pixel data).
static func image_cell(image: Image) -> Control:
	var rect: TextureRect = TextureRect.new()
	rect.texture = ImageTexture.create_from_image(image)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return rect
