class_name PartyFraming
extends RefCounted
## How one machine frames its local players (Q16, docs/systems/combat.md#camera). Pure
## logic with no nodes, so it runs in tests: each frame it takes the players' positions
## and decides the panes and where each pane's camera looks. PartyView renders it.
##
## - **Single:** every player fits on one screen. The camera zooms out as they spread, up
##   to max_distance.
## - **Turning:** two groups that no longer fit together. Both panes start as exact
##   copies of the single view, cut along the line halfway between the two groups on
##   screen, so the split appears without a jump. Over TURN_TIME each group slides to the
##   centre of its half and the cut turns vertical. Merging plays it backwards.
## - **Layout:** three or four groups, tiled in two columns of one or two panes each. A
##   finished vertical split is two columns of one pane, so it hands over to a layout
##   without a jump. Groups only split or merge: a group that splits keeps its pane and
##   a new pane grows beside it from nothing; groups that merge first shrink all but one
##   of their panes away. Panes always tile the screen.
##
## Players share a group (and a pane) while they fit in it together. Thresholds with a
## gap between them (SPLIT_AT, MERGE_AT) keep the grouping from flickering. Screen "up"
## is world -z: the cameras never yaw.

enum Mode {SINGLE, TURNING, LAYOUT}

## A pane frames its players within this fraction of its half-size, leaving a margin.
const FIT_LIMIT: float = 0.8
## A group splits once a player would pass this at max_distance...
const SPLIT_AT: float = 0.9
## ...and groups merge again once everyone would be inside this.
const MERGE_AT: float = 0.65
const TURN_TIME: float = 0.5
## Layout cuts move at this rate (per second, exponential)...
const CUT_RATE: float = 9.0
## ...and snap once this close.
const CUT_SNAP: float = 0.01


class Pane:
	## The lowest player id in the pane.
	var anchor: int = 0
	var ids: Array[int] = []
	## The ground point at the centre of the pane's view, and the camera's distance.
	var focus: Vector3 = Vector3.ZERO
	var distance: float = 0.0
	## Normalised screen rect (0..1) the pane's view fills. Full screen while turning:
	## the divider decides which part of each view shows.
	var rect: Rect2 = Rect2(0.0, 0.0, 1.0, 1.0)
	## Layout panes: the width / height the camera frames for, once the pane has
	## finished growing or shrinking. Their width never changes, so a camera that keeps
	## its horizontal view reveals or crops while the height moves, without distorting.
	## 0 elsewhere: those keep the vertical view.
	var settled_aspect: float = 0.0
	## A finished vertical split: the pane shows only its half of the camera's full
	## view, whose centre is this far off the pane's centre (in tan units, x right).
	var view_shift: Vector2 = Vector2.ZERO


## One group's place on screen, with its smoothed camera.
class Cell:
	var group: Array[int] = []
	var centre: Vector3 = Vector3.ZERO
	var distance: float = 0.0
	var smoothed: bool = false
	## Being shrunk away before its group merges...
	var leaving: bool = false
	## ...into this one, which then takes this group.
	var merged: Array[int] = []

	func _init(ids: Array[int], from: Cell = null) -> void:
		group = ids
		if from != null and from.smoothed:
			centre = from.centre
			distance = from.distance
			smoothed = true


var pitch_degrees: float = 68.0
var fov_degrees: float = 40.0
var min_distance: float = 24.0
## The furthest the camera zooms out before splitting (a menu setting, later).
var max_distance: float = 38.0
## Extra distance per metre of spread, before fitting.
var spread_zoom: float = 0.6
var follow_rate: float = 6.0

var mode: Mode = Mode.SINGLE
## Turning: panes[0] is the left one. Layout: the left column top to bottom, then the
## right one.
var panes: Array[Pane] = []
## The turning cut, in screen space scaled so x runs 0..aspect and y 0..1 (down).
## Points with dot(p - divider_point, divider_normal) > 0 show panes[0].
var divider_point: Vector2 = Vector2.ZERO
var divider_normal: Vector2 = Vector2.LEFT
## 0 while the turning panes are still copies of one view, 1 once fully split.
var split: float = 0.0

var _started: bool = false
var _single_focus: Vector3 = Vector3.ZERO
var _single_distance: float = 0.0
## Turning and layout: the left and right columns, each one or two cells (top first).
var _columns: Array[Array] = []
## Per column with two cells: where the top cell ends, as a fraction of the height.
var _cuts: Array[float] = [1.0, 1.0]
## This frame's players, for laying out afresh.
var _last_where: Dictionary[int, Vector3] = {}


## `ids[i]` names the player at `points[i]`; `aspect` is the screen's width / height.
func update(ids: Array[int], points: Array[Vector3], aspect: float, dt: float) -> void:
	var where: Dictionary[int, Vector3] = {}
	for i: int in mini(ids.size(), points.size()):
		where[ids[i]] = Vector3(points[i].x, 0.0, points[i].z)
	if where.is_empty():
		# Nobody to frame (before anyone joins): hold one view where it was.
		mode = Mode.SINGLE
		_columns.clear()
		var pane: Pane = Pane.new()
		pane.focus = _single_focus
		pane.distance = _single_distance if _started else min_distance
		panes.clear()
		panes.append(pane)
		return
	var blend: float = clampf(follow_rate * dt, 0.0, 1.0) if _started else 1.0
	var everyone: Array[int] = _sorted(where.keys())
	var centre: Vector3 = _centroid(everyone, where)
	_single_focus = _single_focus.lerp(centre, blend)
	_single_distance = lerpf(_single_distance, fit_distance(_points(everyone, where), centre, aspect), blend)
	_started = true
	_prune(where)

	var wanted: Array[Array] = _choose_groups(where, aspect)
	var turn_step: float = dt / TURN_TIME
	var none: Array[Array] = []
	match mode:
		Mode.SINGLE:
			if wanted.size() >= 2:
				# More than two go through two halves first, so the split still starts
				# as the single view.
				var pair: Array[Array] = wanted if wanted.size() == 2 else _best_partition(where, 2, aspect, INF, wanted, none, true)
				_start_turning(pair, where, aspect)
		Mode.TURNING:
			if wanted.size() == 2:
				_keep_sides(wanted, where, aspect)
			if wanted.size() >= 2:
				split = minf(split + turn_step, 1.0)
				if wanted.size() >= 3 and split >= 1.0:
					mode = Mode.LAYOUT
			else:
				split = maxf(split - turn_step, 0.0)
				if split <= 0.0:
					mode = Mode.SINGLE
					_columns.clear()
	if mode == Mode.LAYOUT:
		_arrange(wanted, where, aspect, dt)
	_build_panes(where, aspect, blend)


## Whether two full views are being blended along a moving cut (else every pane shows
## its own rect).
func blending() -> bool:
	return mode == Mode.TURNING and split < 1.0


## The pane's view width / height, for a screen of `aspect`.
func pane_aspect(pane: Pane, aspect: float) -> float:
	return aspect * pane.rect.size.x / maxf(pane.rect.size.y, 0.0001)


## Where `point` lands in a camera's view, in normalised device coordinates (x right,
## y up, -1..1 across the view). Far outside means behind the camera.
func project(point: Vector3, focus: Vector3, distance: float, aspect: float) -> Vector2:
	var local: Vector3 = camera_transform(focus, distance).affine_inverse() * point
	if local.z > -0.001:
		return Vector2(INF, INF)
	var half: float = tan(deg_to_rad(fov_degrees) * 0.5)
	return Vector2(local.x / -local.z / (half * aspect), local.y / -local.z / half)


## The ground point (y = 0) at `ndc` in a camera's view.
func ground_under(ndc: Vector2, focus: Vector3, distance: float, aspect: float) -> Vector3:
	var xform: Transform3D = camera_transform(focus, distance)
	var half: float = tan(deg_to_rad(fov_degrees) * 0.5)
	var direction: Vector3 = xform.basis * Vector3(ndc.x * half * aspect, ndc.y * half, -1.0)
	return xform.origin + direction * (-xform.origin.y / direction.y)


func camera_transform(focus: Vector3, distance: float) -> Transform3D:
	var pitch: float = deg_to_rad(pitch_degrees)
	var origin: Vector3 = focus + Vector3(0.0, sin(pitch), cos(pitch)) * distance
	return Transform3D(Basis.looking_at(focus - origin, Vector3.UP), origin)


## The distance that frames `points` around `centre` within FIT_LIMIT: the spread-based
## zoom, pushed out further if needed, never past max_distance.
func fit_distance(points: Array[Vector3], centre: Vector3, aspect: float) -> float:
	var spread: float = 0.0
	for point: Vector3 in points:
		spread = maxf(spread, point.distance_to(centre))
	var near: float = clampf(min_distance + spread * spread_zoom, min_distance, max_distance)
	if fits(points, centre, near, aspect, FIT_LIMIT):
		return near
	if not fits(points, centre, max_distance, aspect, FIT_LIMIT):
		return max_distance
	var low: float = near
	var high: float = max_distance
	for i: int in 12:
		var middle: float = (low + high) * 0.5
		if fits(points, centre, middle, aspect, FIT_LIMIT):
			high = middle
		else:
			low = middle
	return high


func fits(points: Array[Vector3], centre: Vector3, distance: float, aspect: float, limit: float) -> bool:
	for point: Vector3 in points:
		var ndc: Vector2 = project(point, centre, distance, aspect)
		if absf(ndc.x) > limit or absf(ndc.y) > limit:
			return false
	return true


# --- Grouping ----------------------------------------------------------------------------

## Groups only split or merge: a player never moves straight from one pane into
## another, which would make both panes jump.
func _choose_groups(where: Dictionary[int, Vector3], aspect: float) -> Array[Array]:
	var none: Array[Array] = []
	var current: Array[Array] = _current_groups(where)
	if not _covers(current, where):
		# Players joined: start over from the tightest grouping that fits.
		for count: int in range(1, where.size() + 1):
			var any: Array[Array] = _best_partition(where, count, aspect, SPLIT_AT, none, none, true)
			if not any.is_empty():
				return any
		return _best_partition(where, where.size(), aspect, INF, none, none, true)
	# Fewer panes, once everyone is comfortably inside them.
	for fewer: int in range(1, current.size()):
		var coarser: Array[Array] = _best_partition(where, fewer, aspect, MERGE_AT, none, current, true)
		if not coarser.is_empty():
			return coarser
	if _partition_fits(current, where, aspect, SPLIT_AT):
		return current
	for more: int in range(current.size() + 1, where.size() + 1):
		var finer: Array[Array] = _best_partition(where, more, aspect, SPLIT_AT, current, none, false)
		if not finer.is_empty():
			return finer
	return _best_partition(where, where.size(), aspect, INF, none, none, true)


func _current_groups(where: Dictionary[int, Vector3]) -> Array[Array]:
	var groups: Array[Array] = []
	if mode == Mode.SINGLE:
		if not panes.is_empty():
			groups.append(panes[0].ids)
		return groups
	for column: Array in _columns:
		for cell: Cell in column:
			groups.append(cell.group)
	return groups


## The tightest way to put the players into `count` groups that each fit their pane
## within `limit`, or [] if none does (INF accepts any). `joining` keeps only merges
## of those groups; `within` is the other way round when `coarser` is false (only
## splits of those groups) and, when true, keeps only groupings that `within` splits.
func _best_partition(where: Dictionary[int, Vector3], count: int, aspect: float, limit: float, within: Array[Array], joining: Array[Array], coarser: bool) -> Array[Array]:
	var best: Array[Array] = []
	var best_score: float = INF
	for groups: Array[Array] in _partitions(_sorted(where.keys()), count):
		if not within.is_empty() and not (_refines(within, groups) if coarser else _refines(groups, within)):
			continue
		if not joining.is_empty() and not _refines(joining, groups):
			continue
		if limit < INF and not _partition_fits(groups, where, aspect, limit):
			continue
		var score: float = 0.0
		for group: Array in groups:
			score += _spread(group, where)
		if score < best_score:
			best_score = score
			best = groups
	return best


## Whether each group fits its pane: halves for two groups, quarters for more (a
## three-way layout's tall pane is a bonus). A quarter has the screen's aspect, so it
## frames as much ground as the full screen, only smaller; a half frames half as wide.
func _partition_fits(groups: Array[Array], where: Dictionary[int, Vector3], aspect: float, limit: float) -> bool:
	var pane: float = aspect * 0.5 if groups.size() == 2 else aspect
	for group: Array in groups:
		if not fits(_points(group, where), _centroid(group, where), max_distance, pane, limit):
			return false
	return true


## Every way to split `ids` into exactly `count` non-empty groups (at most 4 players, so
## at most 15 ways in all).
static func _partitions(ids: Array[int], count: int) -> Array[Array]:
	var out: Array[Array] = []
	var groups: Array[Array] = []
	_partition_into(ids, 0, groups, count, out)
	return out


static func _partition_into(ids: Array[int], index: int, groups: Array[Array], count: int, out: Array[Array]) -> void:
	if index == ids.size():
		if groups.size() == count:
			var copy: Array[Array] = []
			for group: Array in groups:
				copy.append(group.duplicate())
			out.append(copy)
		return
	if groups.size() + (ids.size() - index) < count:
		return
	for group: Array in groups:
		group.append(ids[index])
		_partition_into(ids, index + 1, groups, count, out)
		group.pop_back()
	if groups.size() < count:
		groups.append([ids[index]])
		_partition_into(ids, index + 1, groups, count, out)
		groups.pop_back()


# --- Turning -----------------------------------------------------------------------------

func _start_turning(groups: Array[Array], where: Dictionary[int, Vector3], aspect: float) -> void:
	var a: Vector2 = project(_centroid(groups[0], where), _single_focus, _single_distance, aspect)
	var b: Vector2 = project(_centroid(groups[1], where), _single_focus, _single_distance, aspect)
	var left: int = 0 if a.x <= b.x else 1
	_columns = [[Cell.new(_sorted(groups[left]))], [Cell.new(_sorted(groups[1 - left]))]]
	_cuts = [1.0, 1.0]
	split = 0.0
	mode = Mode.TURNING


## Two groups onto the two turning cells, each keeping the side it had.
func _keep_sides(groups: Array[Array], where: Dictionary[int, Vector3], aspect: float) -> void:
	var left: Cell = _columns[0][0]
	var first: int = 0
	if groups[1].has(left.group[0]):
		first = 1
	elif not groups[0].has(left.group[0]):
		var a: Vector2 = project(_centroid(groups[0], where), _single_focus, _single_distance, aspect)
		var b: Vector2 = project(_centroid(groups[1], where), _single_focus, _single_distance, aspect)
		first = 0 if a.x <= b.x else 1
	left.group = _sorted(groups[first])
	(_columns[1][0] as Cell).group = _sorted(groups[1 - first])


# --- Layout ------------------------------------------------------------------------------

## Moves the layout towards `wanted`: splits at once (new panes grow from nothing),
## merges once the panes being merged away have shrunk.
func _arrange(wanted: Array[Array], where: Dictionary[int, Vector3], aspect: float, dt: float) -> void:
	var none: Array[Array] = []
	var current: Array[Array] = _current_groups(where)
	for column: Array in _columns:
		for cell: Cell in column:
			cell.leaving = false
			cell.merged = []
	if _same(wanted, current):
		pass
	elif _refines(wanted, current):
		_split_cells(wanted, where)
	elif _refines(current, wanted):
		# Merge in steps the tiling allows: every column keeps a pane.
		var planned: bool = false
		for count: int in range(wanted.size(), current.size()):
			var step: Array[Array] = wanted if count == wanted.size() else _best_partition(where, count, aspect, INF, wanted, current, false)
			if not step.is_empty() and _merge_plan(step):
				planned = true
				break
		if not planned and _cell_count() == 2:
			_to_turning()
			return
	else:
		_rebuild(wanted)
	_move_cuts(dt)
	_finish_merges()
	if _cell_count() <= 2:
		_to_turning()


## Gives each group that splits its pane to one part and new zero-size panes to the
## rest, beside it in its column or in the other column.
func _split_cells(wanted: Array[Array], where: Dictionary[int, Vector3]) -> void:
	var extras: Array[Cell] = []
	var homes: Array[int] = []
	for c: int in _columns.size():
		for cell: Cell in _columns[c].duplicate():
			var parts: Array[Array] = []
			for group: Array in wanted:
				if cell.group.has(group[0]):
					parts.append(group)
			if parts.size() < 2:
				continue
			parts.sort_custom(func(a: Array, b: Array) -> bool: return _centroid(a, where).z < _centroid(b, where).z)
			cell.group = _sorted(parts[0])
			for i: int in range(1, parts.size()):
				extras.append(Cell.new(_sorted(parts[i]), cell))
				homes.append(c)
	for i: int in extras.size():
		var placed: bool = false
		for c: int in [homes[i], 1 - homes[i]]:
			if _columns[c].size() == 1:
				_insert(c, extras[i], where)
				placed = true
				break
		if not placed:
			_rebuild(wanted)
			return


## Puts `cell` into column `c` above or below the cell there, at zero size.
func _insert(c: int, cell: Cell, where: Dictionary[int, Vector3]) -> void:
	var other: Cell = _columns[c][0]
	if _centroid(cell.group, where).z < _centroid(other.group, where).z:
		_columns[c].push_front(cell)
		_cuts[c] = 0.0
	else:
		_columns[c].append(cell)
		_cuts[c] = 1.0


## Marks the cells that shrink away so each merging group keeps one. False if that
## would empty a column.
func _merge_plan(target: Array[Array]) -> bool:
	var merges: Array[Array] = []
	for group: Array in target:
		var parts: Array[Cell] = []
		for column: Array in _columns:
			for cell: Cell in column:
				if group.has(cell.group[0]):
					parts.append(cell)
		if parts.size() >= 2:
			merges.append(parts)
	var choice: Array[Cell] = []
	if not _choose_survivors(merges, 0, choice):
		return false
	for i: int in merges.size():
		for cell: Cell in merges[i]:
			cell.leaving = cell != choice[i]
	for i: int in merges.size():
		var merged: Array[int] = []
		for cell: Cell in merges[i]:
			merged.append_array(cell.group)
		choice[i].merged = _sorted(merged)
	return true


func _choose_survivors(merges: Array[Array], index: int, choice: Array[Cell]) -> bool:
	if index == merges.size():
		for c: int in _columns.size():
			var gone: int = 0
			for cell: Cell in _columns[c]:
				for i: int in merges.size():
					if merges[i].has(cell) and cell != choice[i]:
						gone += 1
			if gone >= _columns[c].size():
				return false
		return true
	# Prefer a pane that has a column to itself: it is the biggest.
	var parts: Array = merges[index].duplicate()
	parts.sort_custom(func(a: Cell, b: Cell) -> bool: return _column_of(a).size() < _column_of(b).size())
	for cell: Cell in parts:
		choice.append(cell)
		if _choose_survivors(merges, index + 1, choice):
			return true
		choice.pop_back()
	return false


## Once the leaving cells have shrunk to nothing, joins their groups to the survivor.
func _finish_merges() -> void:
	for c: int in _columns.size():
		for cell: Cell in _columns[c]:
			if cell.leaving and _cell_height(c, cell) > 0.0:
				return
	for c: int in _columns.size():
		var kept: Array = []
		for cell: Cell in _columns[c]:
			if cell.leaving:
				continue
			kept.append(cell)
			if not cell.merged.is_empty():
				cell.group = cell.merged
				cell.merged = []
		_columns[c] = kept
		if kept.size() == 1:
			_cuts[c] = 1.0


func _move_cuts(dt: float) -> void:
	var step: float = 1.0 - exp(-CUT_RATE * dt)
	for c: int in _columns.size():
		var target: float = 1.0
		if _columns[c].size() == 2:
			var top: Cell = _columns[c][0]
			var bottom: Cell = _columns[c][1]
			target = 0.0 if top.leaving else (1.0 if bottom.leaving else 0.5)
		_cuts[c] = lerpf(_cuts[c], target, step)
		if absf(_cuts[c] - target) < CUT_SNAP:
			_cuts[c] = target


## Lays the groups out afresh (players joined or left): left to right by x, then top
## to bottom.
func _rebuild(wanted: Array[Array]) -> void:
	var where: Dictionary[int, Vector3] = _last_where
	var groups: Array[Array] = wanted.duplicate()
	groups.sort_custom(func(a: Array, b: Array) -> bool: return _centroid(a, where).x < _centroid(b, where).x)
	var left_count: int = 1 if groups.size() <= 3 else 2
	_columns = [[], []]
	for i: int in groups.size():
		_columns[0 if i < left_count else 1].append(Cell.new(_sorted(groups[i])))
	for c: int in 2:
		_columns[c].sort_custom(func(a: Cell, b: Cell) -> bool: return _centroid(a.group, where).z < _centroid(b.group, where).z)
	_cuts = [0.5, 0.5]


func _to_turning() -> void:
	var cells: Array[Cell] = []
	for column: Array in _columns:
		for cell: Cell in column:
			cells.append(cell)
	if cells.size() < 2:
		mode = Mode.SINGLE
		_columns.clear()
		return
	_columns = [[cells[0]], [cells[1]]]
	_cuts = [1.0, 1.0]
	split = 1.0
	mode = Mode.TURNING


## Drops players who are gone from their cells, and cells left empty.
func _prune(where: Dictionary[int, Vector3]) -> void:
	_last_where = where
	if mode == Mode.SINGLE:
		return
	for c: int in _columns.size():
		var kept: Array = []
		for cell: Cell in _columns[c]:
			cell.group = cell.group.filter(func(id: int) -> bool: return where.has(id))
			if not cell.group.is_empty():
				kept.append(cell)
		_columns[c] = kept
	if _columns[0].is_empty() and _columns[1].size() == 2:
		_columns[0].append(_columns[1].pop_back())
	elif _columns[1].is_empty() and _columns[0].size() == 2:
		_columns[1].append(_columns[0].pop_back())
	if _cell_count() < 2:
		mode = Mode.SINGLE
		_columns.clear()
	elif _cell_count() == 2 and mode == Mode.LAYOUT:
		_to_turning()


func _cell_count() -> int:
	var count: int = 0
	for column: Array in _columns:
		count += column.size()
	return count


func _column_of(cell: Cell) -> Array:
	for column: Array in _columns:
		if column.has(cell):
			return column
	return []


## The fraction of the screen height `cell` in column `c` takes now.
func _cell_height(c: int, cell: Cell) -> float:
	if _columns[c].size() == 1:
		return 1.0
	return _cuts[c] if _columns[c][0] == cell else 1.0 - _cuts[c]


# --- Panes -------------------------------------------------------------------------------

func _build_panes(where: Dictionary[int, Vector3], aspect: float, blend: float) -> void:
	panes.clear()
	match mode:
		Mode.SINGLE:
			var pane: Pane = Pane.new()
			pane.ids = _sorted(where.keys())
			pane.anchor = pane.ids[0]
			pane.focus = _single_focus
			pane.distance = _single_distance
			panes.append(pane)
		Mode.TURNING:
			_build_turning(where, aspect, blend)
		Mode.LAYOUT:
			_build_layout(where, aspect, blend)


func _build_turning(where: Dictionary[int, Vector3], aspect: float, blend: float) -> void:
	var eased: float = smoothstep(0.0, 1.0, split)
	var anchors: Array[Vector2] = []
	for side: int in 2:
		var cell: Cell = _columns[side][0]
		_smooth(cell, where, aspect * 0.5, blend)
		var pane: Pane = Pane.new()
		pane.ids = cell.group
		pane.anchor = cell.group[0]
		pane.distance = lerpf(_single_distance, cell.distance, eased)
		var start: Vector2 = project(cell.centre, _single_focus, _single_distance, aspect)
		var anchor: Vector2 = start.lerp(Vector2(-0.5 if side == 0 else 0.5, 0.0), eased)
		# Move the camera so the group's centre lands at `anchor` on screen.
		pane.focus = cell.centre + (cell.centre - ground_under(anchor, cell.centre, pane.distance, aspect))
		if split >= 1.0:
			# Fully split: only this half of the view needs rendering.
			var half: float = tan(deg_to_rad(fov_degrees) * 0.5) * aspect * 0.5
			pane.rect = Rect2(0.5 * side, 0.0, 0.5, 1.0)
			pane.view_shift = Vector2(-half if side == 0 else half, 0.0)
		panes.append(pane)
		anchors.append(Vector2((anchor.x + 1.0) * 0.5 * aspect, (1.0 - anchor.y) * 0.5))
	var across: Vector2 = anchors[0] - anchors[1]
	divider_normal = across.normalized() if across.length() > 0.0001 else Vector2.LEFT
	divider_point = (anchors[0] + anchors[1]) * 0.5


func _build_layout(where: Dictionary[int, Vector3], aspect: float, blend: float) -> void:
	for c: int in _columns.size():
		var top: float = 0.0
		for cell: Cell in _columns[c]:
			var height: float = _cell_height(c, cell)
			# Frame for the size the pane is heading to, not the size it is passing.
			var settled: float = 1.0 if _columns[c].size() == 1 else 0.5
			_smooth(cell, where, aspect * 0.5 / settled, blend)
			var pane: Pane = Pane.new()
			pane.settled_aspect = aspect * 0.5 / settled
			pane.ids = cell.group
			pane.anchor = cell.group[0]
			pane.rect = Rect2(0.5 * c, top, 0.5, height)
			pane.focus = cell.centre
			pane.distance = cell.distance
			panes.append(pane)
			top += height


func _smooth(cell: Cell, where: Dictionary[int, Vector3], pane_aspect_ratio: float, blend: float) -> void:
	var centre: Vector3 = _centroid(cell.group, where)
	var distance: float = fit_distance(_points(cell.group, where), centre, pane_aspect_ratio)
	if cell.smoothed:
		cell.centre = cell.centre.lerp(centre, blend)
		cell.distance = lerpf(cell.distance, distance, blend)
	else:
		cell.centre = centre
		cell.distance = distance
		cell.smoothed = true


# --- Helpers -----------------------------------------------------------------------------

static func _sorted(ids: Array) -> Array[int]:
	var out: Array[int] = []
	for id: Variant in ids:
		out.append(int(id))
	out.sort()
	return out


## Whether every group of `fine` lies inside one group of `coarse`.
static func _refines(fine: Array[Array], coarse: Array[Array]) -> bool:
	for group: Array in fine:
		var inside: bool = false
		for outer: Array in coarse:
			if group.all(func(id: Variant) -> bool: return outer.has(id)):
				inside = true
				break
		if not inside:
			return false
	return true


static func _same(a: Array[Array], b: Array[Array]) -> bool:
	return a.size() == b.size() and _refines(a, b)


static func _covers(groups: Array[Array], where: Dictionary[int, Vector3]) -> bool:
	var seen: int = 0
	for group: Array in groups:
		for id: Variant in group:
			if not where.has(int(id)):
				return false
			seen += 1
	return seen == where.size() and not groups.is_empty()


static func _points(group: Array, where: Dictionary[int, Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for id: Variant in group:
		out.append(where[int(id)])
	return out


static func _centroid(group: Array, where: Dictionary[int, Vector3]) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	for id: Variant in group:
		sum += where[int(id)]
	return sum / float(maxi(group.size(), 1))


static func _spread(group: Array, where: Dictionary[int, Vector3]) -> float:
	var centre: Vector3 = _centroid(group, where)
	var spread: float = 0.0
	for id: Variant in group:
		spread = maxf(spread, where[int(id)].distance_to(centre))
	return spread
