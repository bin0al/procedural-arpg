class_name LayoutGenerator
extends RefCounted
## Builds a region's layout from its definition and room set (E5, mapgen.md). Pure:
## (region, rooms, seed, modifiers) -> Layout, with no scene tree.
##
## 1. Critical paths. The first exit's room goes in its zone, flush with its side and
##    opening inward. For each further exit, rooms grow from the open connector nearest
##    that exit's zone, steered toward it, until the exit's room fits inside the zone.
##    Each step tries its closest few candidates in an order weighted by room weight.
##    The search backtracks: a dead end removes the rooms it grew and tries the next
##    candidate, within a budget. If it fails, the attempt retries without weights.
## 2. Side branches grow from open connectors until the region's room target.
## 3. Loop closing: LoopCloser adds corridors between suitable open connectors.
## Every attempt has its own seed, derived from the layout seed, so a repaired layout
## reproduces exactly; after ATTEMPTS the layout fails with a reason.
##
## Rooms join when a connector of one, in an orientation its tags allow (Q23), has the
## same key as an open connector and faces it; the two overlay into one seam. Rooms may
## not overlap anywhere else, and stay inside the region. Heights are relative (each
## connector is level): a joined room is raised or lowered so the seam meets level.
##
## Modifiers (Q29, GenModifiers) scale room weights, which pick side branches and order
## critical path candidates; they never make a layout fail.

const ATTEMPTS: int = 8
## Rooms tried while growing one critical path, before the attempt gives up.
const PATH_BUDGET: int = 400
## The best-scoring candidates tried at each step of a critical path.
const PATH_CHOICES: int = 3
## Randomness in a candidate's distance to the target zone, so paths wander, as a
## fraction of the set's average room size.
const JITTER: float = 0.75
## The most rooms one side branch grows at a time.
const BRANCH_LENGTH: int = 3
## A room joining a copy of itself has its weight multiplied by this, so the same room
## side by side is rarer. On critical paths, which choose by distance, a repeat scores
## as if it led one jitter range further from the target.
const REPEAT_WEIGHT: float = 0.2
## On critical paths a room whose weight comes to 0 is tried last, as if it had this
## weight, rather than ruled out: modifiers must never make a path fail.
const PATH_WEIGHT_FLOOR: float = 0.001


class Candidate:
	var oriented: OrientedRoom
	var connector: int = 0
	var offset: Vector2i = Vector2i.ZERO
	var score: float = 0.0
	## Position in the candidate list, to break ties the same way every run.
	var order: int = 0


var _region: RegionDef
var _pool: Array[OrientedRoom] = []
## Destination -> that exit's rooms in every orientation.
var _exit_rooms: Dictionary[String, Array] = {}
## "<facing> <key>" -> [pool index, connector index] pairs.
var _index: Dictionary[String, Array] = {}
var _layout: Layout
var _counts: Dictionary[String, int] = {}
var _used: Dictionary[int, bool] = {}
var _rng: RandomNumberGenerator
var _modifiers: GenModifiers = GenModifiers.new()
var _budget: int = 0
## Whether the path being grown stopped at the room target, or ran out of budget: the
## failure message says so, since either means the region asks too much of its rooms.
var _capped: bool = false
var _exhausted: bool = false
## Metres: JITTER times the average room size.
var _jitter: float = 0.0
## Metres: the set's average room size.
var _room_size: float = 0.0
## Destination -> connector key -> the fewest rooms needed to get from a connector of
## that key to one the exit's room can join. Keys missing can't get there at all.
var _hops: Dictionary[String, Dictionary] = {}
## Whether critical paths try candidates in weighted order (see _weighted_order).
var _weighted_paths: bool = true


## `rooms` may hold every loaded room: only those of the region's set are used.
## `modifiers` (null for none) is the single extension point for anything that steers
## generation (Q29); the layout records them.
static func generate(region: RegionDef, rooms: Array[RoomDef], seed_value: int, modifiers: GenModifiers = null) -> Layout:
	return LayoutGenerator.new()._run(region, rooms, seed_value, modifiers)


func _run(region: RegionDef, rooms: Array[RoomDef], seed_value: int, modifiers: GenModifiers) -> Layout:
	_region = region
	if modifiers != null:
		_modifiers = modifiers
	var set_rooms: Array[RoomDef] = []
	for room: RoomDef in rooms:
		if room.set_name == region.room_set:
			set_rooms.append(room)
	set_rooms.sort_custom(func(a: RoomDef, b: RoomDef) -> bool: return a.id() < b.id())
	for room: RoomDef in set_rooms:
		if room.exit != "":
			if not _exit_rooms.has(room.exit):
				_exit_rooms[room.exit] = []
			_exit_rooms[room.exit].append_array(OrientedRoom.all_of(room))
		else:
			for oriented: OrientedRoom in OrientedRoom.all_of(room):
				for c: int in oriented.connectors.size():
					var key: String = _key(oriented.connectors[c].facing, oriented.connectors[c].key)
					if not _index.has(key):
						_index[key] = []
					_index[key].append(Vector2i(_pool.size(), c))
				_pool.append(oriented)

	var sizes: float = 0.0
	for oriented: OrientedRoom in _pool:
		sizes += (oriented.size.x + oriented.size.y) * 0.5
	_room_size = sizes / maxf(1.0, _pool.size())
	_jitter = JITTER * _room_size
	for destination: String in _exit_rooms:
		_hops[destination] = _hops_to(_exit_rooms[destination])

	var failed: Layout = Layout.new()
	failed.region = region
	failed.seed_value = seed_value
	failed.modifiers = _modifiers
	for exit: RegionDef.Exit in region.exits:
		if not _exit_rooms.has(exit.destination):
			failed.errors.append("no room in set \"%s\" is the exit to \"%s\"" % [region.room_set, exit.destination])
	if not failed.errors.is_empty():
		return failed

	var layout_seed: int = Seeds.derive_named(seed_value, "mapgen.layout")
	var reason: String = ""
	for attempt: int in ATTEMPTS:
		var attempt_seed: int = Seeds.derive(layout_seed, attempt)
		# Weights steer the paths, but never make them fail: if the weighted search
		# can't connect the exits, the attempt retries with weights ignored.
		for weighted: bool in [true, false]:
			_weighted_paths = weighted
			_reset_layout(seed_value)
			_rng = Seeds.make_rng(Seeds.derive_named(attempt_seed, "paths" if weighted else "paths.unweighted"))
			reason = _grow_paths()
			if reason == "":
				break
		if reason == "":
			_rng = Seeds.make_rng(Seeds.derive_named(attempt_seed, "branches"))
			_grow_branches()
			LoopCloser.close(_layout, _region, _jitter / JITTER, Seeds.make_rng(Seeds.derive_named(attempt_seed, "loops")))
			_layout.ok = true
			_layout.attempts = attempt + 1
			return _layout
	failed.attempts = ATTEMPTS
	failed.errors.append("%s, in all %d attempts" % [reason, ATTEMPTS])
	return failed


## A fresh, empty layout for an attempt.
func _reset_layout(seed_value: int) -> void:
	_layout = Layout.new()
	_layout.region = _region
	_layout.seed_value = seed_value
	_layout.modifiers = _modifiers
	_counts.clear()
	_used.clear()


# ---------------------------------------------------------------- critical paths

## Places every exit, joined by paths. Returns "" or why it failed.
func _grow_paths() -> String:
	var first: RegionDef.Exit = _region.exits[0]
	if not _place_first_exit(first):
		return "the exit room for \"%s\" doesn't fit its zone" % first.destination
	for i: int in range(1, _region.exits.size()):
		var exit: RegionDef.Exit = _region.exits[i]
		var zone: Rect2i = exit.zone(_region.size)
		var tips: Array[Vector2i] = _by_distance(_all_open(), zone)
		var connected: bool = false
		_budget = PATH_BUDGET
		_capped = false
		_exhausted = false
		for tip: Vector2i in tips.slice(0, 3):
			if _extend(tip, zone, exit.destination, 0):
				connected = true
				break
		if not connected:
			return _path_failure(first.destination, exit.destination)
	return ""


## Why a path between two exits couldn't be grown, from what stopped it.
func _path_failure(from: String, to: String) -> String:
	var failure: String = "couldn't grow a path from \"%s\" to \"%s\"" % [from, to]
	if _capped:
		return failure + ": it reached the region's room target (\"rooms\": %d) before the exit zone; raise it, add longer rooms, or make the region smaller" % _region.rooms
	if _exhausted:
		return failure + ": no route found within %d tries" % PATH_BUDGET
	return failure + ": every route ran into a dead end or out of room"


func _place_first_exit(exit: RegionDef.Exit) -> bool:
	var zone: Rect2i = exit.zone(_region.size)
	var inward: String = OrientedRoom.OPPOSITE[exit.side]
	var options: Array[OrientedRoom] = []
	for strict: bool in [true, false]:
		for value: Variant in _exit_rooms[exit.destination]:
			var oriented: OrientedRoom = value
			var fine: bool = not oriented.connectors.is_empty()
			for connector: OrientedRoom.Connector in oriented.connectors:
				if (strict and connector.facing != inward) or connector.facing == exit.side:
					fine = false
			if fine and oriented.size.x <= zone.size.x and oriented.size.y <= zone.size.y:
				options.append(oriented)
		if not options.is_empty():
			break
	if options.is_empty():
		return false
	var chosen: OrientedRoom = options[_rng.randi_range(0, options.size() - 1)]
	var free: Vector2i = zone.size - chosen.size
	var offset: Vector2i = zone.position + Vector2i(_rng.randi_range(0, free.x), _rng.randi_range(0, free.y))
	match exit.side:
		"n":
			offset.y = zone.position.y
		"s":
			offset.y = zone.end.y - chosen.size.y
		"w":
			offset.x = zone.position.x
		"e":
			offset.x = zone.end.x - chosen.size.x
	var candidate: Candidate = Candidate.new()
	candidate.oriented = chosen
	candidate.offset = offset
	_layout.exits[exit.destination] = _place(candidate, "exit", Vector2i(-1, -1))
	return true


## Grows rooms from `tip` until the exit to `destination` fits in `zone`, backtracking
## out of dead ends. Leaves the rooms in place only on success.
func _extend(tip: Vector2i, zone: Rect2i, destination: String, depth: int) -> bool:
	if _budget <= 0:
		_exhausted = true
		return false
	for candidate: Candidate in _matches(tip, destination):
		if zone.encloses(Rect2i(candidate.offset, candidate.oriented.size)) and _fits(candidate, tip.x):
			_layout.exits[destination] = _place(candidate, "exit", tip)
			return true
	if _layout.placements.size() >= _region.rooms + _region.exits.size() * 4 or depth > _region.rooms:
		_capped = true
		return false
	var candidates: Array[Candidate] = []
	for candidate: Candidate in _matches(tip, ""):
		var distance: float = _distance_onward(candidate, zone, destination)
		if distance >= INF or not _fits(candidate, tip.x):
			continue
		candidate.score = distance + _rng.randf() * _jitter + (_jitter if candidate.oriented.room == _layout.placements[tip.x].oriented.room else 0.0)
		candidates.append(candidate)
	candidates.sort_custom(func(a: Candidate, b: Candidate) -> bool: return a.score < b.score or (a.score == b.score and a.order < b.order))
	var ordered: Array[Candidate] = candidates.slice(0, PATH_CHOICES)
	if not _must_change_key(tip, zone, destination):
		ordered = _weighted_order(ordered, _layout.placements[tip.x].oriented.room)
	for candidate: Candidate in ordered:
		_budget -= 1
		var placed: int = _place(candidate, "path", tip)
		for next: Vector2i in _by_distance(_open_of(placed), zone):
			if _extend(next, zone, destination, depth + 1):
				return true
		_unplace()
		if _budget <= 0:
			_exhausted = true
			return false
	return false


## The distance from the zone to the nearest connector the candidate would leave open,
## or INF for a dead end. A connector that needs more rooms to reach a key the exit's
## room can join counts as at least that many average room sizes away, so a path near
## the exit doesn't keep growing rooms that can't end it. One that can't reach such a
## key at all doesn't count.
func _distance_onward(candidate: Candidate, zone: Rect2i, destination: String) -> float:
	var hops: Dictionary = _hops[destination]
	var best: float = INF
	for c: int in candidate.oriented.connectors.size():
		var connector: OrientedRoom.Connector = candidate.oriented.connectors[c]
		if c != candidate.connector and hops.has(connector.key):
			var distance: float = _distance(_centre(connector) + Vector2(candidate.offset), zone)
			best = minf(best, maxf(distance, int(hops[connector.key]) * _room_size))
	return best


## Whether open connector `tip` is so near the exit zone that the rooms it still needs
## to reach a key the exit's room joins should come next: then a path step tries its
## candidates by distance alone, which puts such a room first, whatever its weight.
func _must_change_key(tip: Vector2i, zone: Rect2i, destination: String) -> bool:
	var placed: Layout.Placement = _layout.placements[tip.x]
	var connector: OrientedRoom.Connector = placed.oriented.connectors[tip.y]
	var hops: int = int(_hops[destination].get(connector.key, 0))
	return hops > 0 and _distance(_centre(connector) + Vector2(placed.offset), zone) <= hops * _room_size


## Connector key -> the fewest pool rooms from a connector of that key to one of the
## keys `exit_rooms` have (0 for those). A room passes from any of its keys to any
## other; facings are ignored, since most rooms turn.
func _hops_to(exit_rooms: Array) -> Dictionary:
	var hops: Dictionary = {}
	for value: Variant in exit_rooms:
		for connector: OrientedRoom.Connector in (value as OrientedRoom).connectors:
			hops[connector.key] = 0
	var changed: bool = true
	while changed:
		changed = false
		for oriented: OrientedRoom in _pool:
			for a: OrientedRoom.Connector in oriented.connectors:
				for b: OrientedRoom.Connector in oriented.connectors:
					if hops.has(b.key) and (not hops.has(a.key) or int(hops[a.key]) > int(hops[b.key]) + 1):
						hops[a.key] = int(hops[b.key]) + 1
						changed = true
	return hops


# ---------------------------------------------------------------- branches

func _grow_branches() -> void:
	var tries: int = 0
	while _layout.placements.size() < _region.rooms and tries < _region.rooms * 6:
		tries += 1
		var open: Array[Vector2i] = _all_open()
		if open.is_empty():
			return
		var tip: Vector2i = open[_rng.randi_range(0, open.size() - 1)]
		for step: int in _rng.randi_range(1, BRANCH_LENGTH):
			if _layout.placements.size() >= _region.rooms:
				return
			var fitting: Array[Candidate] = []
			for candidate: Candidate in _matches(tip, ""):
				if _fits(candidate, tip.x):
					fitting.append(candidate)
			if fitting.is_empty():
				break
			var picked: Candidate = _pick_weighted(fitting, _layout.placements[tip.x].oriented.room)
			if picked == null:
				break
			var placed: int = _place(picked, "branch", tip)
			var next: Array[Vector2i] = _open_of(placed)
			if next.is_empty():
				break
			tip = next[_rng.randi_range(0, next.size() - 1)]


## Picks a room by weight (scaled by modifiers, lowered for a repeat of `parent`) among
## those with a fitting candidate, then one of that room's candidates evenly, so a
## room's weight doesn't grow with its connectors and orientations. Null when no
## fitting room has any weight.
func _pick_weighted(candidates: Array[Candidate], parent: RoomDef) -> Candidate:
	var by_room: Dictionary[String, Array] = {}
	for candidate: Candidate in candidates:
		var id: String = candidate.oriented.room.id()
		if not by_room.has(id):
			by_room[id] = []
		by_room[id].append(candidate)
	var weights: Dictionary[String, float] = {}
	var total: float = 0.0
	for id: String in by_room:
		var weight: float = _weight((by_room[id][0] as Candidate).oriented.room, parent)
		if weight > 0.0:
			weights[id] = weight
			total += weight
	if weights.is_empty():
		return null
	var roll: float = _rng.randf() * total
	var chosen: Array = by_room[weights.keys()[weights.size() - 1]]
	for id: String in weights:
		roll -= weights[id]
		if roll < 0.0:
			chosen = by_room[id]
			break
	return chosen[_rng.randi_range(0, chosen.size() - 1)]


## The best candidates of a critical path step, in the order to try them: a weighted
## shuffle (Efraimidis-Spirakis), so a heavy room usually goes first and a light one
## usually waits until the others dead-end. Weight only reorders: every candidate is
## still tried, though a light room tried last can leave a path too long; then the
## attempt retries unweighted, so no weight or modifier makes a layout fail. A weight of
## 0 counts as PATH_WEIGHT_FLOOR here: it puts a room last instead of ruling it out.
func _weighted_order(candidates: Array[Candidate], parent: RoomDef) -> Array[Candidate]:
	if not _weighted_paths:
		return candidates
	var keys: Dictionary[Candidate, float] = {}
	for candidate: Candidate in candidates:
		var weight: float = maxf(PATH_WEIGHT_FLOOR, _weight(candidate.oriented.room, parent))
		keys[candidate] = pow(_rng.randf(), 1.0 / weight)
	var ordered: Array[Candidate] = candidates.duplicate()
	ordered.sort_custom(func(a: Candidate, b: Candidate) -> bool: return keys[a] > keys[b] or (keys[a] == keys[b] and a.order < b.order))
	return ordered


func _weight(room: RoomDef, parent: RoomDef) -> float:
	return room.weight * _modifiers.room_weight(room) * (REPEAT_WEIGHT if room == parent else 1.0)


# ---------------------------------------------------------------- placing

static func _key(facing: String, key: String) -> String:
	return facing + " " + key


## Rooms that can join the open connector `tip`: exit rooms to `destination` if given,
## else the set's other rooms, within their max counts.
func _matches(tip: Vector2i, destination: String) -> Array[Candidate]:
	var placed: Layout.Placement = _layout.placements[tip.x]
	var connector: OrientedRoom.Connector = placed.oriented.connectors[tip.y]
	var want: String = _key(OrientedRoom.OPPOSITE[connector.facing], connector.key)
	var seam: Vector2i = connector.pixels[0] + placed.offset
	var out: Array[Candidate] = []
	var add: Callable = func(oriented: OrientedRoom, c: int) -> void:
		var room: RoomDef = oriented.room
		if room.max_count > 0 and _counts.get(room.id(), 0) >= room.max_count:
			return
		var candidate: Candidate = Candidate.new()
		candidate.oriented = oriented
		candidate.connector = c
		candidate.offset = seam - oriented.connectors[c].pixels[0]
		candidate.order = out.size()
		out.append(candidate)
	if destination != "":
		for value: Variant in _exit_rooms.get(destination, []):
			var oriented: OrientedRoom = value
			for c: int in oriented.connectors.size():
				if _key(oriented.connectors[c].facing, oriented.connectors[c].key) == want:
					add.call(oriented, c)
	else:
		for value: Variant in _index.get(want, []):
			var pair: Vector2i = value
			add.call(_pool[pair.x], pair.y)
	return out


## Whether the candidate stays in the region and overlaps nothing but the seam with
## the room it joins (`parent`).
func _fits(candidate: Candidate, parent: int) -> bool:
	var oriented: OrientedRoom = candidate.oriented
	var rect: Rect2i = Rect2i(candidate.offset, oriented.size)
	if not Rect2i(Vector2i.ZERO, _region.size).encloses(rect):
		return false
	for i: int in _layout.placements.size():
		var other: Layout.Placement = _layout.placements[i]
		if not rect.intersects(other.bounds()):
			continue
		if i == parent:
			# Only the seam may overlap: no solid pixel of either room, and no other
			# connector of either, may land inside the other room.
			if _overlap(oriented.solid_spans, candidate.offset, other.oriented.inside_spans, other.offset) or _overlap(oriented.inside_spans, candidate.offset, other.oriented.solid_spans, other.offset):
				return false
			var seam: int = _seam_connector(i, candidate)
			if _connectors_inside(oriented, candidate.offset, candidate.connector, other.oriented, other.offset) or _connectors_inside(other.oriented, other.offset, seam, oriented, candidate.offset):
				return false
		elif _overlap(oriented.inside_spans, candidate.offset, other.oriented.inside_spans, other.offset):
			return false
	return true


## The connector of placement `parent` that `candidate` joins: the one its seam pixel
## lies on.
func _seam_connector(parent: int, candidate: Candidate) -> int:
	var placed: Layout.Placement = _layout.placements[parent]
	var seam: Vector2i = candidate.oriented.connectors[candidate.connector].pixels[0] + candidate.offset - placed.offset
	for c: int in placed.oriented.connectors.size():
		if placed.oriented.connectors[c].pixels[0] == seam:
			return c
	return -1


## Whether a connector of `a` other than `skip` has a pixel inside `b`.
static func _connectors_inside(a: OrientedRoom, a_offset: Vector2i, skip: int, b: OrientedRoom, b_offset: Vector2i) -> bool:
	for c: int in a.connectors.size():
		if c == skip:
			continue
		for p: Vector2i in a.connectors[c].pixels:
			if b.is_inside(p + a_offset - b_offset):
				return true
	return false


static func _overlap(a: Array[PackedInt32Array], a_offset: Vector2i, b: Array[PackedInt32Array], b_offset: Vector2i) -> bool:
	var top: int = maxi(a_offset.y, b_offset.y)
	var bottom: int = mini(a_offset.y + a.size(), b_offset.y + b.size())
	for y: int in range(top, bottom):
		var row_a: PackedInt32Array = a[y - a_offset.y]
		var row_b: PackedInt32Array = b[y - b_offset.y]
		var i: int = 0
		var j: int = 0
		while i < row_a.size() and j < row_b.size():
			var a_end: int = row_a[i + 1] + a_offset.x
			var b_end: int = row_b[j + 1] + b_offset.x
			if row_a[i] + a_offset.x < b_end and row_b[j] + b_offset.x < a_end:
				return true
			if a_end <= b_end:
				i += 2
			else:
				j += 2
	return false


func _place(candidate: Candidate, role: String, tip: Vector2i) -> int:
	var placed: Layout.Placement = Layout.Placement.new()
	placed.oriented = candidate.oriented
	placed.offset = candidate.offset
	placed.role = role
	placed.parent = tip.x
	if tip.x >= 0:
		# Heights are relative: the new room sits so its connector meets the parent's level.
		var parent: Layout.Placement = _layout.placements[tip.x]
		placed.height = parent.height + parent.oriented.connectors[tip.y].height - candidate.oriented.connectors[candidate.connector].height
	var index: int = _layout.placements.size()
	_layout.placements.append(placed)
	var id: String = candidate.oriented.room.id()
	_counts[id] = _counts.get(id, 0) + 1
	if tip.x >= 0:
		var link: Layout.Link = Layout.Link.new()
		link.a = tip.x
		link.a_connector = tip.y
		link.b = index
		link.b_connector = candidate.connector
		_layout.links.append(link)
		_used[_slot(tip.x, tip.y)] = true
		_used[_slot(index, candidate.connector)] = true
	return index


## Removes the last placement and its link.
func _unplace() -> void:
	var index: int = _layout.placements.size() - 1
	var placed: Layout.Placement = _layout.placements.pop_back()
	_counts[placed.oriented.room.id()] -= 1
	if placed.parent >= 0:
		var link: Layout.Link = _layout.links.pop_back()
		_used.erase(_slot(link.a, link.a_connector))
		_used.erase(_slot(link.b, link.b_connector))
	for c: int in placed.oriented.connectors.size():
		_used.erase(_slot(index, c))


static func _slot(placement: int, connector: int) -> int:
	return placement * 4096 + connector


func _open_of(placement: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: int in _layout.placements[placement].oriented.connectors.size():
		if not _used.has(_slot(placement, c)):
			out.append(Vector2i(placement, c))
	return out


func _all_open() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p: int in _layout.placements.size():
		out.append_array(_open_of(p))
	return out


## Open connectors sorted by distance to `zone`, nearest first.
func _by_distance(connectors: Array[Vector2i], zone: Rect2i) -> Array[Vector2i]:
	var distances: Dictionary[Vector2i, float] = {}
	for slot: Vector2i in connectors:
		var placed: Layout.Placement = _layout.placements[slot.x]
		distances[slot] = _distance(_centre(placed.oriented.connectors[slot.y]) + Vector2(placed.offset), zone)
	var sorted: Array[Vector2i] = connectors.duplicate()
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return distances[a] < distances[b] or (distances[a] == distances[b] and (a.x < b.x or (a.x == b.x and a.y < b.y))))
	return sorted


static func _centre(connector: OrientedRoom.Connector) -> Vector2:
	return Vector2(connector.bounds.position) + Vector2(connector.bounds.size) * 0.5


static func _distance(point: Vector2, zone: Rect2i) -> float:
	var dx: float = maxf(0.0, maxf(zone.position.x - point.x, point.x - zone.end.x))
	var dy: float = maxf(0.0, maxf(zone.position.y - point.y, point.y - zone.end.y))
	return sqrt(dx * dx + dy * dy)
