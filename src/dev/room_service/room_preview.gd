class_name RoomPreview
extends Node3D
## The room editor's 3D preview (E18b, docs/systems/room-editor.md): one room built by
## the game's own realization (RegionMap, RegionView), so heights, ledges, walls and
## markers look as they will in a region. RoomService shows each valid room it checks
## here while the editor's preview is open.
##
## - The room sits in a small region of its own, MARGIN metres wider all round, so its
##   outside fills with walls as in a layout. Its tile set's feature kit (FeatureKit,
##   E8) dresses it as in the game: trees where it's forest. Connectors are outlined in yellow, spawn
##   radii in pink, chests are gold boxes facing their way, and a 1.8 m capsule by the
##   room's centre gives the scale.
## - Camera: drag to orbit, right- or middle-drag to pan, wheel to zoom. F fits the room,
##   G returns to the game's camera angle (looking north at 68°).

const MARGIN: int = 8
const GAME_PITCH: float = 68.0
const MIN_PITCH: float = 15.0
const MAX_PITCH: float = 89.0
const CONNECTOR_COLOR: Color = Color(1.0, 0.9, 0.2)
const SPAWN_COLOR: Color = Color(1.0, 0.3, 0.85)
const CHEST_COLOR: Color = Color(1.0, 0.75, 0.2)
const FIGURE_COLOR: Color = Color(0.75, 0.85, 1.0)
const HINT: String = "Drag: orbit   Right-drag: pan   Wheel: zoom   F: fit   G: game camera"

var map: RegionMap
## The room shown, as "set/name", or "" before the first.
var shown: String = ""

var _content: Node3D
var _pivot: Node3D
var _camera: Camera3D
var _label: Label
var _yaw: float = 0.0
var _pitch: float = GAME_PITCH
var _distance: float = 40.0
var _dragging: int = 0
## True until the camera is moved by hand: the view then refits when the pane resizes.
var _fitted: bool = false
## Feature kits by tile set, loaded once.
var _kits: Dictionary[String, FeatureKit] = {}


func _init() -> void:
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.09, 0.1, 0.12)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.6, 0.65, 0.75)
	environment.environment.ambient_light_energy = 0.55
	add_child(environment)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	_pivot = Node3D.new()
	add_child(_pivot)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_camera.far = 1000.0
	_pivot.add_child(_camera)
	_camera.current = true
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(8.0, 6.0)
	_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.75))
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_label.text = "Waiting for a room…"
	layer.add_child(_label)
	_place_camera()


func _ready() -> void:
	get_viewport().size_changed.connect(func() -> void:
		if _fitted:
			fit())


## A one-room layout: the room unturned, MARGIN metres in from the region's edges.
static func layout_for(room: RoomDef) -> Layout:
	var layout: Layout = Layout.new()
	layout.region = RegionDef.new()
	layout.region.size = room.size + Vector2i.ONE * MARGIN * 2
	var placed: Layout.Placement = Layout.Placement.new()
	placed.oriented = OrientedRoom.make(room, 0, false)
	placed.offset = Vector2i.ONE * MARGIN
	placed.role = "exit"
	layout.placements.append(placed)
	layout.ok = true
	return layout


## Shows `room`, replacing the last one. The camera stays put for a new version of the
## same room and fits a different one.
func show_room(room: RoomDef, tiles: TileRegistry) -> void:
	var layout: Layout = layout_for(room)
	map = RegionMap.build(layout, tiles)
	if _content != null:
		_content.free()
	_content = Node3D.new()
	_content.name = "Room"
	add_child(_content)
	if not _kits.has(room.set_name):
		_kits[room.set_name] = FeatureKit.load_set(room.set_name, tiles).kit
	_content.add_child(RegionView.build(map, tiles, null, _kits[room.set_name]))
	_add_connectors(layout.placements[0])
	_add_markers()
	_add_figure(layout.placements[0])
	var id: String = "%s/%s" % [room.set_name, room.name]
	if id != shown:
		shown = id
		fit()
	set_status("")


## A line under the hints: why the preview isn't up to date, or "" if it is.
func set_status(problem: String) -> void:
	if _label == null:
		return
	var title: String = shown if not shown.is_empty() else "No room yet"
	_label.text = "%s\n%s%s" % [title, HINT, "" if problem.is_empty() else "\n" + problem]


## Frames the whole room from the current angle.
func fit() -> void:
	if map == null:
		return
	var size: Vector2 = Vector2(map.size)
	_pivot.position = Vector3(size.x * 0.5, _floor_level(), size.y * 0.5)
	var view: Vector2 = Vector2(get_viewport().get_visible_rect().size) if is_inside_tree() else Vector2(16.0, 9.0)
	var aspect: float = view.x / maxf(view.y, 1.0)
	# The narrower of the two fields of view decides.
	var half: float = tan(deg_to_rad(_camera.fov) * 0.5) * minf(1.0, aspect)
	_distance = clampf(maxf(size.x, size.y) * 0.6 / half, 10.0, 800.0)
	_place_camera()
	_fitted = true


## The game's camera angle, keeping the focus and distance.
func game_view() -> void:
	_yaw = 0.0
	_pitch = GAME_PITCH
	_place_camera()


func _unhandled_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			_distance = maxf(3.0, _distance * 0.9)
			_fitted = false
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			_distance = minf(800.0, _distance / 0.9)
			_fitted = false
		elif button.pressed:
			_dragging = button.button_index
			_fitted = false
		elif button.button_index == _dragging:
			_dragging = 0
		_place_camera()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _dragging != 0:
		if _dragging == MOUSE_BUTTON_LEFT:
			_yaw -= motion.relative.x * 0.3
			_pitch = clampf(_pitch + motion.relative.y * 0.3, MIN_PITCH, MAX_PITCH)
		else:
			# Pan along the ground, dragging it with the cursor.
			var scale: float = _distance * 0.0016
			var right: Vector3 = _pivot.basis.x
			var forward: Vector3 = -_pivot.basis.z
			_pivot.position += (-right * motion.relative.x + forward * motion.relative.y) * scale
		_place_camera()
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_F:
			fit()
		elif key.keycode == KEY_G:
			game_view()
			_fitted = false


func _place_camera() -> void:
	if _pivot == null:
		return
	_pivot.rotation_degrees = Vector3(0.0, _yaw, 0.0)
	var pitch: float = deg_to_rad(_pitch)
	var offset: Vector3 = Vector3(0.0, sin(pitch), cos(pitch)) * _distance
	_camera.transform = Transform3D(Basis.looking_at(-offset, Vector3.UP), offset)


## The middle of the room's floor heights, in metres.
func _floor_level() -> float:
	var low: int = 1 << 30
	var high: int = -(1 << 30)
	for i: int in map.codes.size():
		if map.codes[i] != 0 and map.walkable_codes[map.codes[i]] == 1:
			low = mini(low, map.heights[i])
			high = maxi(high, map.heights[i])
	return 0.0 if high < low else (low + high) * 0.5 * RoomDef.HEIGHT_STEP


func _add_connectors(placed: Layout.Placement) -> void:
	var lines: PackedVector3Array = PackedVector3Array()
	for connector: OrientedRoom.Connector in placed.oriented.connectors:
		var pixels: Dictionary[Vector2i, bool] = {}
		for p: Vector2i in connector.pixels:
			pixels[p + placed.offset] = true
		for p: Vector2i in pixels:
			var lift: float = map.height_at(p) * RoomDef.HEIGHT_STEP + 0.08
			# Outline only the blob's outer edges.
			for side: Array in [[Vector2i.UP, Vector2(0, 0), Vector2(1, 0)], [Vector2i.DOWN, Vector2(0, 1), Vector2(1, 1)], [Vector2i.LEFT, Vector2(0, 0), Vector2(0, 1)], [Vector2i.RIGHT, Vector2(1, 0), Vector2(1, 1)]]:
				if pixels.has(p + side[0]):
					continue
				var a: Vector2 = Vector2(p) + side[1]
				var b: Vector2 = Vector2(p) + side[2]
				lines.append(Vector3(a.x, lift, a.y))
				lines.append(Vector3(b.x, lift, b.y))
	_content.add_child(_lines(lines, CONNECTOR_COLOR, "Connectors"))


func _add_markers() -> void:
	var rings: PackedVector3Array = PackedVector3Array()
	for spawn: RegionMap.Spawn in map.spawns:
		var centre: Vector3 = spawn.position + Vector3(0.0, 0.1, 0.0)
		var radius: float = maxf(0.5, spawn.radius)
		var steps: int = clampi(ceili(radius * 6.0), 16, 96)
		for i: int in steps:
			var a: float = TAU * i / steps
			var b: float = TAU * (i + 1) / steps
			var from: Vector3 = centre + Vector3(cos(a), 0.0, sin(a)) * radius
			var to: Vector3 = centre + Vector3(cos(b), 0.0, sin(b)) * radius
			from.y = map.ground_height(from.x, from.z) + 0.1
			to.y = map.ground_height(to.x, to.z) + 0.1
			rings.append(from)
			rings.append(to)
		_content.add_child(_mesh(_solid(SPAWN_COLOR), _cylinder(0.25, 1.0), spawn.position + Vector3(0.0, 0.5, 0.0)))
	if not rings.is_empty():
		_content.add_child(_lines(rings, SPAWN_COLOR, "SpawnRadii"))
	for chest: RegionMap.Chest in map.chests:
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(1.0, 0.7, 0.6)
		var node: MeshInstance3D = _mesh(_solid(CHEST_COLOR), box, chest.position + Vector3(0.0, 0.35, 0.0))
		# The long side faces the chest's way.
		node.rotation_degrees.y = {"n": 0.0, "s": 180.0, "e": -90.0, "w": 90.0}.get(chest.facing, 0.0)
		_content.add_child(node)


## A player-sized capsule on the walkable pixel nearest the room's middle.
func _add_figure(placed: Layout.Placement) -> void:
	var middle: Vector2i = placed.offset + placed.oriented.size / 2
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: int = 1 << 30
	for y: int in map.size.y:
		for x: int in map.size.x:
			var at: Vector2i = Vector2i(x, y)
			if map.is_walkable(at) and (at - middle).length_squared() < best_distance:
				best_distance = (at - middle).length_squared()
				best = at
	if best.x < 0:
		return
	var capsule: CapsuleMesh = CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	var foot: Vector3 = map.world_point(best)
	_content.add_child(_mesh(_solid(FIGURE_COLOR), capsule, foot + Vector3(0.0, 0.9, 0.0)))


static func _solid(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	return material


static func _cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	return mesh


static func _mesh(material: Material, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	return node


static func _lines(points: PackedVector3Array, color: Color, node_name: String) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = node_name
	if points.is_empty():
		return node
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	node.mesh = mesh
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.no_depth_test = true
	node.material_override = material
	return node
