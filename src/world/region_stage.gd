class_name RegionStage
extends Node3D
## Builds the region a RegionTicket names (E6, E13): layout, RegionMap, RegionView and
## navigation, as its children, replacing whatever region it held before. Tiles, rooms
## and feature kits are read once and kept. Generation is the same on every machine for
## one ticket.

var tiles: TileRegistry
var rooms: Array[RoomDef] = []
var ticket: RegionTicket = null
var region: RegionDef = null
var layout: Layout = null
var map: RegionMap = null
var view: RegionView = null
var navigation: RegionNavigation = null
var fade: WallFade = null
## One per way out of the region, where the party leaves.
var markers: Array[ExitMarker] = []
var _kits: Dictionary[String, FeatureKit] = {}


func _init() -> void:
	tiles = TileRegistry.load_dir()
	for result: RoomLoader.Result in RoomLoader.load_all(tiles):
		if result.room != null:
			rooms.append(result.room)


## Whether a region `region_id` exists to build.
static func has_region(region_id: String) -> bool:
	return JsonCheck.is_snake_case(region_id) and FileAccess.file_exists(RegionDef.ROOT.path_join(region_id + ".json"))


## Builds `next` in place of the current region; `world` is the CombatWorld it serves
## (its fade and terrain). Returns errors; on errors the old region is gone and none
## replaces it.
func build(next: RegionTicket, world: CombatWorld) -> PackedStringArray:
	clear()
	var loaded: RegionDef.Result = RegionDef.load_file(next.path())
	if loaded.region == null:
		return loaded.errors
	ticket = next
	region = loaded.region
	layout = LayoutGenerator.generate(region, rooms, next.seed_value, next.modifiers)
	if not layout.ok:
		push_warning("Region %s seed %d: %s" % [next.region_id, next.seed_value, "; ".join(layout.errors)])
	map = RegionMap.build(layout, tiles)
	fade = WallFade.new()
	fade.world = world
	add_child(fade)
	if not _kits.has(region.room_set):
		var kit: FeatureKit.Result = FeatureKit.load_set(region.room_set, tiles)
		if not kit.errors.is_empty():
			push_error("Feature kit %s: %s" % [region.room_set, kit.errors])
		_kits[region.room_set] = kit.kit
	view = RegionView.build(map, tiles, fade.materials, _kits[region.room_set], next.seed_value)
	add_child(view)
	for destination: String in map.arrivals:
		markers.append(ExitMarker.create(map.arrivals[destination], destination))
		add_child(markers.back())
	navigation = RegionNavigation.create(view)
	add_child(navigation)
	# Bake the enemies' navmeshes now rather than when the first one gives chase.
	for enemy_id: String in region.mob_pool:
		var def: EnemyDef = EnemyDef.load_id(enemy_id)
		if def != null:
			navigation.prepare(def.size_class)
	return PackedStringArray()


## Where the party arrives: the exit toward the ticket's arrival, or the first exit.
func arrival_point() -> Vector3:
	if map.arrivals.has(ticket.arrival):
		return map.arrivals[ticket.arrival]
	return map.arrivals.values()[0] if not map.arrivals.is_empty() else Vector3.ZERO


func clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	markers.clear()
	ticket = null
	region = null
	layout = null
	map = null
	view = null
	navigation = null
	fade = null
