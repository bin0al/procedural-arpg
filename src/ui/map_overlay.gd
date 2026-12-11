class_name MapOverlay
extends Control
## The map: B (M on the keyboard) cycles off, minimap and full map. Both draw only
## walkable ground, in flat translucent white so play shows through: the minimap in the
## screen's top-right corner around the local players (no frame), the full map laid over
## the screen with the players' markers on top of the players themselves. Unexplored
## ground (ExploredMap) is simply left off. Players show as dots in their colour with a
## facing tick. On the full map a cursor picks a spot for the dev teleport (CombatArena), and
## `show_all` can lift the fog to aim it at unexplored ground.

enum Mode { OFF, MINI, FULL }

const SHADER: Shader = preload("res://src/ui/map_overlay.gdshader")
## The minimap's side as a fraction of the screen height, and the metres it spans.
const MINI_SIDE: float = 0.3
const MINI_METRES: float = 144.0
const MARGIN: float = 16.0
## The full map fills at most this much of the screen.
const FULL_FILL: Vector2 = Vector2(0.86, 0.8)
const OPACITY: float = 0.3
const CURSOR_COLOR: Color = Color(1.0, 0.95, 0.6)


## A player's dot: where (world x, z), which way it faces (x, z), and its colour.
class Marker:
	var at: Vector2 = Vector2.ZERO
	var facing: Vector2 = Vector2.ZERO
	var color: Color = Color.WHITE


var mode: Mode = Mode.MINI
## The minimap's centre, in world x, z; on the full map, the point drawn at `anchor`.
var focus: Vector2 = Vector2.ZERO
## Where `focus` appears on screen (the players' screen position), so the full map's
## markers sit on the players; null centres the region instead.
var anchor: Variant = null
var markers: Array[Marker] = []
## The full map's teleport cursor, in world x, z, and whether to draw it.
var cursor: Vector2 = Vector2.ZERO
var cursor_visible: bool = false
## Dev: draw the whole map, explored or not.
var show_all: bool = false:
	set(value):
		show_all = value
		_material.set_shader_parameter("show_all", value)

var _map: RegionMap
var _explored: ExploredMap
var _explored_version: int = -1
var _explored_texture: ImageTexture
var _bounds: Rect2i = Rect2i()
var _material: ShaderMaterial = ShaderMaterial.new()
var _frame: Control
var _picture: TextureRect
var _marks: Control
var _hint: Label
## Screen pixels per metre, as last laid out.
var _scale: float = 1.0


func _init() -> void:
	name = "MapOverlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame = Control.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_SCALE
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = SHADER
	_picture.material = _material
	_frame.add_child(_picture)
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	_frame.add_child(_marks)
	_hint = Label.new()
	_hint.text = "A / click: teleport there    Y / 2: show the whole map    B / M: close"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)


func setup(map: RegionMap, explored: ExploredMap) -> void:
	_map = map
	_explored = explored
	_bounds = MapImage.active_bounds(map)
	var codes: ImageTexture = ImageTexture.create_from_image(MapImage.codes(map))
	_picture.texture = codes
	_material.set_shader_parameter("codes", codes)
	_material.set_shader_parameter("walkable", ImageTexture.create_from_image(MapImage.walkable(map)))
	_material.set_shader_parameter("opacity", OPACITY)
	_explored_texture = ImageTexture.create_from_image(explored.image())
	_material.set_shader_parameter("explored", _explored_texture)
	_material.set_shader_parameter("explored_scale", Vector2(map.size) / Vector2(explored.cells * ExploredMap.CELL))
	_layout()


## Off -> minimap -> full map -> off.
func cycle() -> void:
	mode = ((mode + 1) % Mode.size()) as Mode
	cursor_visible = false
	_layout()


## The world point (x, z) under a screen point on the full map, or null off it.
func world_at(screen_point: Vector2) -> Variant:
	if mode != Mode.FULL or _map == null:
		return null
	var local: Vector2 = screen_point - _frame.global_position - _picture.position
	var at: Vector2 = local / _scale
	if not Rect2(Vector2.ZERO, Vector2(_map.size)).has_point(at):
		return null
	return at


## Moves the cursor by `delta` screen pixels, kept inside the full map's frame.
func move_cursor(delta: Vector2) -> void:
	cursor_visible = true
	cursor = (cursor + delta / _scale).clamp(Vector2.ZERO, Vector2(_map.size))


func _process(_delta: float) -> void:
	if _map == null:
		return
	if _explored.version != _explored_version:
		_explored_version = _explored.version
		_explored_texture.update(_explored.image())
	_layout()
	_marks.queue_redraw()


func _layout() -> void:
	visible = mode != Mode.OFF and _map != null
	if not visible or not is_inside_tree():
		return
	var screen: Vector2 = get_viewport_rect().size
	if mode == Mode.MINI:
		var side: float = roundf(screen.y * MINI_SIDE)
		_frame.position = Vector2(screen.x - side - MARGIN, MARGIN)
		_frame.size = Vector2(side, side)
		_frame.clip_contents = true
		_scale = side / MINI_METRES
		_picture.position = _frame.size * 0.5 - focus * _scale
		_hint.visible = false
	else:
		_frame.position = Vector2.ZERO
		_frame.size = screen
		_frame.clip_contents = false
		var bounds: Vector2 = Vector2(_bounds.size)
		_scale = minf(screen.x * FULL_FILL.x / bounds.x, screen.y * FULL_FILL.y / bounds.y)
		if anchor != null:
			_picture.position = (anchor as Vector2) - focus * _scale
		else:
			_picture.position = (screen * 0.5 - (Vector2(_bounds.position) + bounds * 0.5) * _scale).round()
		_hint.visible = true
		_hint.position = Vector2(0.0, screen.y * (1.0 - FULL_FILL.y) * 0.5 - 30.0).max(Vector2(0.0, 36.0))
		_hint.size = Vector2(screen.x, 24.0)
	_picture.size = Vector2(_map.size) * _scale
	_marks.size = _frame.size


func _draw_marks() -> void:
	var radius: float = 4.0 if mode == Mode.MINI else 5.0
	for marker: Marker in markers:
		var at: Vector2 = _picture.position + marker.at * _scale
		_marks.draw_circle(at, radius + 1.5, Color(0.0, 0.0, 0.0, 0.7))
		_marks.draw_circle(at, radius, marker.color)
		if marker.facing != Vector2.ZERO:
			_marks.draw_line(at, at + marker.facing.normalized() * radius * 2.4, marker.color, 2.0)
	if mode == Mode.FULL and cursor_visible:
		var at: Vector2 = _picture.position + cursor * _scale
		for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			_marks.draw_line(at + direction * 4.0, at + direction * 11.0, CURSOR_COLOR, 2.0)
		_marks.draw_arc(at, 7.0, 0.0, TAU, 20, CURSOR_COLOR, 1.5)
