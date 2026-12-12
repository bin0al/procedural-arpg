extends ContactSheetSource
## Every walkable and low tile of the forest set on one made-up patch, dressed by its
## kit and lit like the game, for reviewing tile looks (ground details, scatter, water)
## and the ground cues on slopes. The patch: grass inside a forest border, a dirt path
## across it, long grass, a pond on the flat and one against the forest on a raised
## plateau, and a slope up to that plateau. One player stands on the slope with aim
## lock on, aiming uphill; another stands in the long grass. Each seed gets four cells
## from the game's angle: the whole patch, then close-ups of the player on the slope,
## the long grass and the pond. Cell n / 4 is the dressing's seed. Lit and dithered by WorldStyle,
## with the forest kit's palettes; `-- --no-dither` shows the frame as rendered.

const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")
const SIZE: Vector2i = Vector2i(56, 40)
const BORDER: int = 4
const BASE_HEIGHT: int = 40
## The slope rises a step a pixel from SLOPE_X to the plateau, PLATEAU steps up.
const SLOPE_X: int = 30
const PLATEAU: int = 8
const PITCH: float = 68.0
const FAR: float = 62.0
const NEAR: float = 13.0
const SLOPE_PLAYER: Vector2 = Vector2(33.5, 25.5)
const GRASS_PLAYER: Vector2 = Vector2(14.5, 10.5)
const POND: Vector2 = Vector2(16, 29)
const VIEWS: PackedStringArray = ["patch", "slope", "long grass", "pond"]

var _tiles: TileRegistry
var _kit: FeatureKit


func build_cell(seed_value: int) -> Node:
	_load()
	var root: Node3D = Node3D.new()
	var map: RegionMap = patch(_tiles)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	root.add_child(environment)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.transform = Transform3D(Basis(Vector3(0.866, 0, -0.5), Vector3(-0.4096, 0.5736, -0.7094), Vector3(0.2868, 0.8192, 0.4967)), Vector3.ZERO)
	root.add_child(sun)
	var world: CombatWorld = CombatWorld.new()
	world.terrain = map
	root.add_child(world)
	var fade: WallFade = WallFade.new()
	fade.world = world
	root.add_child(fade)
	var region: RegionView = RegionView.build(map, _tiles, fade.materials, _kit, seed_value / VIEWS.size())
	world.add_child(region)
	var aiming: PlayerFighter = _player(world, map, SLOPE_PLAYER, Vector3.RIGHT, Color(0.95, 0.75, 0.3))
	aiming.aim_locked = true
	_player(world, map, GRASS_PLAYER, Vector3.BACK, Color(0.4, 0.7, 1.0))
	var view: int = seed_value % VIEWS.size()
	var ground: float = BASE_HEIGHT * RoomDef.HEIGHT_STEP
	var focus: Vector3 = [Vector3(SIZE.x * 0.5, ground, SIZE.y * 0.5), aiming.position + Vector3(1.5, 0.0, 0.0), Vector3(GRASS_PLAYER.x + 1.0, ground, GRASS_PLAYER.y), Vector3(POND.x, ground, POND.y)][view]
	var camera: Camera3D = Camera3D.new()
	camera.fov = 40.0
	camera.far = 500.0
	var direction: Vector3 = Vector3(0.0, sin(deg_to_rad(PITCH)), cos(deg_to_rad(PITCH)))
	camera.transform = Transform3D(Basis.looking_at(-direction, Vector3.UP), focus + direction * (FAR if view == 0 else NEAR))
	root.add_child(camera)
	var style: WorldStyle = WorldStyle.new()
	style.environment = environment.environment
	style.sun = sun
	style.world = world
	root.add_child(style)
	style.attach(camera)
	style.use_palettes(region.palettes.names)
	return root


func cell_title(seed_value: int) -> String:
	return "seed %d, %s" % [seed_value / VIEWS.size(), VIEWS[seed_value % VIEWS.size()]]


func sheet_title() -> String:
	return "Forest tiles: grass, dirt path, long grass, water"


## The made-up patch, using the forest set's tiles.
static func patch(tiles: TileRegistry) -> RegionMap:
	var map: RegionMap = RegionMap.new()
	map.size = SIZE
	map.chunks = Vector2i.ONE
	map.active = PackedByteArray([1])
	var ids: PackedStringArray = PackedStringArray(["forest.grass", "forest.dense_forest", "forest.dirt_path", "forest.long_grass", "forest.water"])
	map.tile_ids = ids
	for id: String in ids:
		var tile: TileRegistry.Tile = tiles.get_tile(id)
		map.walkable_codes.append(1 if tile.walkable else 0)
		map.low_codes.append(1 if not tile.walkable and not tile.blocks_sight else 0)
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var at: Vector2 = Vector2(x + 0.5, y + 0.5)
			var code: int = 1
			if x < BORDER or y < BORDER or x >= SIZE.x - BORDER or y >= SIZE.y - BORDER:
				code = 2
			elif _in_ellipse(at, POND, Vector2(7, 4)) or _in_ellipse(at, Vector2(45, 6), Vector2(4, 3)):
				code = 5
			elif y >= 18 and y < 21:
				code = 3
			elif _in_ellipse(at, Vector2(14, 10), Vector2(9, 5)):
				code = 4
			map.codes.append(code)
			map.heights.append(BASE_HEIGHT + clampi(x - SLOPE_X, 0, PLATEAU))
	return map


static func _in_ellipse(at: Vector2, centre: Vector2, radii: Vector2) -> bool:
	var d: Vector2 = (at - centre) / radii
	return d.length_squared() <= 1.0


func _player(world: CombatWorld, map: RegionMap, at: Vector2, facing: Vector3, color: Color) -> PlayerFighter:
	var fighter: PlayerFighter = PlayerFighter.new()
	fighter.setup(KNIGHT, 0)
	world.add_fighter(fighter, Vector3(at.x, map.ground_height(at.x, at.y), at.y))
	fighter.facing = facing
	var view: FighterView = FighterView.new()
	fighter.add_child(view)
	view.setup(fighter, color, false)
	return fighter


func _load() -> void:
	if _tiles != null:
		return
	_tiles = TileRegistry.load_dir()
	_kit = FeatureKit.load_set("forest", _tiles).kit
