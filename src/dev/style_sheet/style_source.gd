extends ContactSheetSource
## The style test (E8, Q5): each forest room, dressed by its feature kit, in each
## candidate look (WorldStyle) from the game's camera angle and distance, with a figure
## in its light pool by the forest's edge. Cell n shows look n % 3 of room n / 3 (rooms in name order). Room n / 3 is also
## the dressing's seed, so each row is one scene three ways.

const ROOM_SET: String = "forest"
const PITCH: float = 68.0
## About the game camera's distance with one player.
const DISTANCE: float = 32.0
## The figure stands about this far from the forest's edge.
const EDGE_GAP: int = 4

var _tiles: TileRegistry
var _rooms: Array[RoomDef] = []
var _kit: FeatureKit


func build_cell(seed_value: int) -> Node:
	_load()
	var root: Node3D = Node3D.new()
	if _rooms.is_empty() or _kit == null:
		return root
	var room: RoomDef = _rooms[(seed_value / WorldStyle.NAMES.size()) % _rooms.size()]
	var look: WorldStyle.Look = (seed_value % WorldStyle.NAMES.size()) as WorldStyle.Look
	var map: RegionMap = RegionMap.build(RoomPreview.layout_for(room), _tiles)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	root.add_child(environment)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.transform = Transform3D(Basis(Vector3(0.866, 0, -0.5), Vector3(-0.4096, 0.5736, -0.7094), Vector3(0.2868, 0.8192, 0.4967)), Vector3.ZERO)
	root.add_child(sun)
	var materials: WorldMaterials = WorldMaterials.new()
	root.add_child(RegionView.build(map, _tiles, materials, _kit, seed_value / WorldStyle.NAMES.size()))
	var centre: Vector3 = _figure_spot(map)
	var figure: MeshInstance3D = MeshInstance3D.new()
	figure.mesh = CapsuleMesh.new()
	figure.position = centre + Vector3(0.0, 0.9, 0.0)
	root.add_child(figure)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 40.0
	camera.far = 1000.0
	var direction: Vector3 = Vector3(0.0, sin(deg_to_rad(PITCH)), cos(deg_to_rad(PITCH)))
	camera.transform = Transform3D(Basis.looking_at(-direction, Vector3.UP), centre + direction * DISTANCE)
	root.add_child(camera)
	var style: WorldStyle = WorldStyle.new()
	style.environment = environment.environment
	style.sun = sun
	root.add_child(style)
	style.attach(camera)
	style.add_light(figure)
	style.apply(look)
	return root


func cell_title(seed_value: int) -> String:
	_load()
	if _rooms.is_empty():
		return "no rooms"
	return "%s: %s" % [WorldStyle.NAMES[seed_value % WorldStyle.NAMES.size()], _rooms[(seed_value / WorldStyle.NAMES.size()) % _rooms.size()].name]


func sheet_title() -> String:
	return "Style test (E8): lit, dither, engraved"


## The walkable spot nearest the room's middle that has a wall EDGE_GAP pixels west
## of it, on its floor.
static func _figure_spot(map: RegionMap) -> Vector3:
	var middle: Vector2i = map.size / 2
	for radius: int in maxi(map.size.x, map.size.y) / 2:
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var at: Vector2i = middle + Vector2i(dx, dy)
				if map.is_walkable(at) and map.is_walkable(at + Vector2i(-EDGE_GAP + 1, 0)) and not map.is_walkable(at + Vector2i(-EDGE_GAP, 0)):
					return map.world_point(at)
	return map.world_point(middle)


func _load() -> void:
	if _tiles != null:
		return
	_tiles = TileRegistry.load_dir()
	for result: RoomLoader.Result in RoomLoader.load_all(_tiles):
		if result.room != null and result.room.set_name == ROOM_SET:
			_rooms.append(result.room)
	_rooms.sort_custom(func(a: RoomDef, b: RoomDef) -> bool: return a.name < b.name)
	_kit = FeatureKit.load_set(ROOM_SET, _tiles).kit
