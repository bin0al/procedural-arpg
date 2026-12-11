class_name RegionNavigation
extends Node
## Navigation for one realized region (E6): a navmesh per size class (mapgen.md), each
## on its own navigation map, baked with Recast from RegionView's floor triangles the
## first time that class asks for a path. Paths are for the host's AI (E7).
##
## - A gap N pixels wide passes class N: agents are inset (N - 1) / 2 metres from the
##   floor's edges, so an N-pixel gap keeps a channel open.
## - Slopes up to RegionMap.STEP_LIMIT between pixels are walkable; anything steeper is a
##   ledge, which paths don't cross (dropping off one is for players for now).

## Recast's voxel size. 0.5 m bakes a forest region in about 0.4 s per class on desktop;
## 0.25 m takes five times longer.
const CELL_SIZE: float = 0.5
const CELL_HEIGHT: float = 0.25
const AGENT_HEIGHT: float = 2.0

var _source: NavigationMeshSourceGeometryData3D
## Size class -> [map RID, region RID].
var _maps: Dictionary[int, Array] = {}


static func create(view: RegionView) -> RegionNavigation:
	var navigation: RegionNavigation = RegionNavigation.new()
	navigation.name = "RegionNavigation"
	navigation._source = view.nav_source
	return navigation


## Bakes size class `size_class` now if it hasn't been (to keep the cost out of play).
func prepare(size_class: int) -> void:
	_map_for(size_class)


## A walkable path from `from` to `to` for a creature of `size_class`, or the closest
## the navmesh gets to it. Empty if `from` is nowhere near walkable floor.
func path(size_class: int, from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(_map_for(size_class), from, to, true)


## The nearest point on size class `size_class`'s navmesh to `at`.
func closest_point(size_class: int, at: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(_map_for(size_class), at)


func _map_for(size_class: int) -> RID:
	if _maps.has(size_class):
		return _maps[size_class][0]
	var mesh: NavigationMesh = NavigationMesh.new()
	mesh.cell_size = CELL_SIZE
	mesh.cell_height = CELL_HEIGHT
	mesh.agent_radius = maxf(0.0, (size_class - 1) * 0.5)
	mesh.agent_height = AGENT_HEIGHT
	mesh.agent_max_climb = RegionMap.STEP_LIMIT * RoomDef.HEIGHT_STEP
	mesh.agent_max_slope = 60.0
	NavigationServer3D.bake_from_source_geometry_data(mesh, _source)
	var map: RID = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, CELL_SIZE)
	NavigationServer3D.map_set_cell_height(map, CELL_HEIGHT)
	# Synchronous, so a map answers queries as soon as it is baked.
	NavigationServer3D.map_set_use_async_iterations(map, false)
	var region: RID = NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(region, false)
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, mesh)
	NavigationServer3D.map_set_active(map, true)
	NavigationServer3D.map_force_update(map)
	_maps[size_class] = [map, region]
	return map


func _exit_tree() -> void:
	for entry: Array in _maps.values():
		NavigationServer3D.free_rid(entry[1])
		NavigationServer3D.free_rid(entry[0])
	_maps.clear()
