class_name SpawnPlan
extends RefCounted
## Which enemies wait where (E7): a group at every spawn marker of a region map, its
## members drawn from the region's mob pool. A marker can fix its group's size and make
## every member one enemy; otherwise the region's group size and pool decide. A pure function of (map, region, seed);
## realization adds the fighters. Positions are pixel centres, so the plan is
## integer-based and the same on every platform.

## A group spreads over at least this radius, in metres, even at a smaller marker.
const MIN_GROUP_RADIUS: int = 3
## Tries per member to find a free walkable pixel before standing on the marker.
const TRIES: int = 8


class Member:
	var enemy_id: String = ""
	var position: Vector3 = Vector3.ZERO
	## Index of its spawn marker in the map.
	var group: int = 0


## Every member of every group, group by group. `_modifiers` (Q29) is the hook point for
## modifiers that steer spawns; no kind does yet (GenModifier gains a hook when one does).
static func plan(map: RegionMap, region: RegionDef, seed_value: int, _modifiers: GenModifiers = null) -> Array[Member]:
	var members: Array[Member] = []
	if region.mob_pool.is_empty():
		return members
	var taken: Dictionary[Vector2i, bool] = {}
	for group: int in map.spawns.size():
		var spawn: RegionMap.Spawn = map.spawns[group]
		var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive(seed_value, group))
		# A fixed count or enemy skips its draw, so markers that set neither plan as before.
		var count: int = spawn.count if spawn.count > 0 else rng.randi_range(region.group_size.x, region.group_size.y)
		var radius: int = maxi(MIN_GROUP_RADIUS, floori(spawn.radius))
		var centre: Vector2i = Vector2i(floori(spawn.position.x), floori(spawn.position.z))
		for i: int in count:
			var member: Member = Member.new()
			member.enemy_id = spawn.enemy if spawn.enemy != "" else roll(region.mob_pool, rng)
			member.group = group
			var pixel: Vector2i = _free_pixel(map, centre, radius, taken, rng)
			taken[pixel] = true
			member.position = Vector3(pixel.x + 0.5, map.ground_height(pixel.x + 0.5, pixel.y + 0.5), pixel.y + 0.5)
			members.append(member)
	return members


## An enemy ID from `pool` (ID -> weight), by weight. IDs are taken in sorted order, so
## the file's key order doesn't matter.
static func roll(pool: Dictionary[String, int], rng: RandomNumberGenerator) -> String:
	var ids: Array[String] = Array(pool.keys(), TYPE_STRING, &"", null)
	ids.sort()
	var total: int = 0
	for id: String in ids:
		total += pool[id]
	var pick: int = rng.randi_range(0, total - 1)
	for id: String in ids:
		pick -= pool[id]
		if pick < 0:
			return id
	return ids[-1]


## Bytes describing the plan, for golden tests.
static func to_bytes(members: Array[Member]) -> PackedByteArray:
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	for member: Member in members:
		out.put_utf8_string(member.enemy_id)
		out.put_32(member.group)
		out.put_32(roundi(member.position.x * 4.0))
		out.put_32(roundi(member.position.y * 4.0))
		out.put_32(roundi(member.position.z * 4.0))
	return out.data_array


## A random free walkable pixel in the square of `radius` around `centre`; failing that,
## the nearest free one in it, then the nearest walkable one even if taken. The centre
## itself may not be walkable (a group around a stand of trees).
static func _free_pixel(map: RegionMap, centre: Vector2i, radius: int, taken: Dictionary[Vector2i, bool], rng: RandomNumberGenerator) -> Vector2i:
	for attempt: int in TRIES:
		var pixel: Vector2i = centre + Vector2i(rng.randi_range(-radius, radius), rng.randi_range(-radius, radius))
		if map.is_walkable(pixel) and not taken.has(pixel):
			return pixel
	var best: Vector2i = centre
	var best_distance: int = -1
	for y: int in range(-radius, radius + 1):
		for x: int in range(-radius, radius + 1):
			var pixel: Vector2i = centre + Vector2i(x, y)
			var distance: int = x * x + y * y
			if (best_distance < 0 or distance < best_distance) and map.is_walkable(pixel) and not taken.has(pixel):
				best = pixel
				best_distance = distance
	if best_distance >= 0:
		return best
	var nearest: Variant = map.nearest_walkable(centre, radius)
	return nearest if nearest != null else centre
