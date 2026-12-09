class_name ContactSheet
extends Control
## Renders one generator across a run of seeds in a grid, for visual review.
## Every generator gets a contact-sheet scene: a ContactSheet node with a ContactSheetSource.
##
## Interactive: ui_left / ui_right page through seeds.
## Capture to PNG, then quit:
##   godot_console --path . <sheet.tscn> -- --out=<file.png> [--first-seed=N] [--count=N]
##       [--columns=N] [--cell-size=WxH]
## The PNG is the sheet's own viewport, so its size doesn't depend on the window.

const HEADER_HEIGHT: int = 28
const LABEL_HEIGHT: int = 20
const GAP: int = 8
const CAPTURE_SETTLE_FRAMES: int = 4

@export var source: ContactSheetSource
@export var first_seed: int = 0
@export_range(1, 256) var count: int = 16
@export_range(1, 32) var columns: int = 4
@export var cell_size: Vector2i = Vector2i(192, 192)
@export var background: Color = Color(0.09, 0.1, 0.12)

## Cell frames from the last rebuild, in seed order.
var cells: Array[Control] = []

var _sheet: SubViewport
var _display: TextureRect


func _ready() -> void:
	_apply_user_args()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet = SubViewport.new()
	_sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_sheet)
	_display = TextureRect.new()
	_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_display.texture = _sheet.get_texture()
	add_child(_display)
	rebuild()

	var out_path: String = _user_arg("--out=")
	if not out_path.is_empty():
		var error: Error = await capture(out_path)
		get_tree().quit(0 if error == OK else 1)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_right"):
		first_seed += count
		rebuild()
	elif event.is_action_pressed("ui_left"):
		first_seed -= count
		rebuild()


func rebuild() -> void:
	for child: Node in _sheet.get_children():
		_sheet.remove_child(child)
		child.free()
	cells.clear()

	var rows: int = ceili(float(count) / float(columns))
	var pitch: Vector2i = Vector2i(cell_size.x + GAP, cell_size.y + LABEL_HEIGHT + GAP)
	var sheet_size: Vector2i = Vector2i(GAP + columns * pitch.x, HEADER_HEIGHT + GAP + rows * pitch.y)
	_sheet.size = sheet_size

	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = background
	backdrop.size = Vector2(sheet_size)
	_sheet.add_child(backdrop)

	var header: Label = Label.new()
	header.text = "%s   seeds %d..%d" % [_title(), first_seed, first_seed + count - 1]
	header.position = Vector2(GAP, 4)
	_sheet.add_child(header)

	for i: int in count:
		var column: int = i % columns
		var row: int = floori(float(i) / float(columns))
		var origin: Vector2 = Vector2(GAP + column * pitch.x, HEADER_HEIGHT + GAP + row * pitch.y)
		cells.append(_add_cell(first_seed + i, origin))


## Saves the sheet to a PNG once the cells have rendered. Needs a real renderer
## (not --headless).
func capture(path: String) -> Error:
	for i: int in CAPTURE_SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var image: Image = _sheet.get_texture().get_image()
	if image == null:
		push_error("Contact sheet capture needs a renderer; run without --headless.")
		return ERR_UNAVAILABLE
	var error: Error = image.save_png(path)
	if error != OK:
		push_error("Could not write contact sheet to %s: %s" % [path, error_string(error)])
	else:
		print("Contact sheet written: %s" % path)
	return error


func _add_cell(seed_value: int, origin: Vector2) -> Control:
	var frame: Control = Control.new()
	frame.name = "Cell_%d" % seed_value
	frame.position = origin
	frame.size = Vector2(cell_size.x, cell_size.y + LABEL_HEIGHT)
	_sheet.add_child(frame)

	var content: Node = source.build_cell(seed_value) if source != null else null
	if content is Control:
		var control: Control = content
		frame.add_child(control)
		control.position = Vector2.ZERO
		control.size = Vector2(cell_size)
	elif content is Node2D or content is Node3D:
		var container: SubViewportContainer = SubViewportContainer.new()
		container.stretch = true
		container.size = Vector2(cell_size)
		var viewport: SubViewport = SubViewport.new()
		viewport.own_world_3d = content is Node3D
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		container.add_child(viewport)
		frame.add_child(container)
		viewport.add_child(content)
		if content is Node3D:
			_stage_3d(viewport, content as Node3D)
	else:
		if content != null:
			content.free()
		var missing: ColorRect = ColorRect.new()
		missing.color = Color(0.5, 0.1, 0.1)
		missing.size = Vector2(cell_size)
		frame.add_child(missing)

	var label: Label = Label.new()
	label.text = source.cell_title(seed_value) if source != null else "no source"
	label.position = Vector2(0, cell_size.y)
	label.size = Vector2(cell_size.x, LABEL_HEIGHT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	frame.add_child(label)
	return frame


## Adds a camera framing the visible bounds, a light and an environment, unless the
## cell already has its own.
func _stage_3d(viewport: SubViewport, root: Node3D) -> void:
	if root.find_children("*", "Camera3D", true, false).is_empty():
		var bounds: AABB = _visual_bounds(root)
		var center: Vector3 = bounds.get_center()
		var radius: float = maxf(bounds.size.length() * 0.5, 0.25)
		var camera: Camera3D = Camera3D.new()
		camera.fov = 35.0
		var distance: float = radius / sin(deg_to_rad(camera.fov * 0.5)) * 1.05
		viewport.add_child(camera)
		camera.look_at_from_position(center + Vector3(0.0, 1.0, 1.15).normalized() * distance, center, Vector3.UP)
	if root.find_children("*", "Light3D", true, false).is_empty():
		var sun: DirectionalLight3D = DirectionalLight3D.new()
		viewport.add_child(sun)
		sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
		sun.shadow_enabled = true
	if root.find_children("*", "WorldEnvironment", true, false).is_empty():
		var environment: Environment = Environment.new()
		environment.background_mode = Environment.BG_COLOR
		environment.background_color = background.lightened(0.06)
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color(0.6, 0.65, 0.75)
		environment.ambient_light_energy = 0.5
		var world_environment: WorldEnvironment = WorldEnvironment.new()
		world_environment.environment = environment
		viewport.add_child(world_environment)


static func _visual_bounds(root: Node3D) -> AABB:
	var nodes: Array[Node] = root.find_children("*", "VisualInstance3D", true, false)
	nodes.append(root)
	var bounds: AABB = AABB()
	var found: bool = false
	for node: Node in nodes:
		var visual: VisualInstance3D = node as VisualInstance3D
		if visual == null:
			continue
		var box: AABB = visual.global_transform * visual.get_aabb()
		bounds = bounds.merge(box) if found else box
		found = true
	return bounds if found else AABB(Vector3(-1.0, -1.0, -1.0), Vector3(2.0, 2.0, 2.0))


func _title() -> String:
	return source.sheet_title() if source != null else "no source"


func _apply_user_args() -> void:
	var value: String = _user_arg("--first-seed=")
	if value.is_valid_int():
		first_seed = value.to_int()
	value = _user_arg("--count=")
	if value.is_valid_int():
		count = maxi(1, value.to_int())
	value = _user_arg("--columns=")
	if value.is_valid_int():
		columns = maxi(1, value.to_int())
	var dimensions: PackedStringArray = _user_arg("--cell-size=").split("x")
	if dimensions.size() == 2 and dimensions[0].is_valid_int() and dimensions[1].is_valid_int():
		cell_size = Vector2i(maxi(16, dimensions[0].to_int()), maxi(16, dimensions[1].to_int()))


static func _user_arg(prefix: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return ""
