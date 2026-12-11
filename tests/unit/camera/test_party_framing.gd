extends GutTest
## PartyFraming (Q16): one screen while local players fit, then a split that turns
## vertical, and layouts for three or four.

const ASPECT: float = 16.0 / 9.0
const DT: float = 1.0 / 60.0

var framing: PartyFraming
## Frames where some player was in no pane.
var unframed: int = 0


func before_each() -> void:
	framing = PartyFraming.new()
	unframed = 0


func after_each() -> void:
	assert_eq(unframed, 0, "every player is in a pane on every frame")


## Runs `seconds` with the players at `points` (ids 0, 1, ...).
func _hold(points: Array[Vector3], seconds: float) -> void:
	var ids: Array[int] = []
	for i: int in points.size():
		ids.append(i)
	for i: int in roundi(seconds / DT):
		framing.update(ids, points, ASPECT, DT)
		var seen: Array[int] = []
		for pane: PartyFraming.Pane in framing.panes:
			seen.append_array(pane.ids)
		seen.sort()
		if seen != ids:
			unframed += 1


func _pair(gap: Vector3) -> Array[Vector3]:
	var points: Array[Vector3] = [-gap * 0.5, gap * 0.5]
	return points


func _pane_of(id: int) -> PartyFraming.Pane:
	for pane: PartyFraming.Pane in framing.panes:
		if pane.ids.has(id):
			return pane
	return null


## Where `point` shows inside the pane that frames it.
func _in_pane(point: Vector3, pane: PartyFraming.Pane) -> Vector2:
	return framing.project(point, pane.focus, pane.distance, ASPECT if framing.mode != PartyFraming.Mode.LAYOUT else framing.pane_aspect(pane, ASPECT))


func test_close_players_share_one_screen() -> void:
	var points: Array[Vector3] = _pair(Vector3(6.0, 0.0, 0.0))
	_hold(points, 2.0)
	assert_eq(framing.mode, PartyFraming.Mode.SINGLE)
	assert_eq(framing.panes.size(), 1)
	assert_almost_eq(framing.panes[0].distance, framing.min_distance + 3.0 * framing.spread_zoom, 0.01)
	for point: Vector3 in points:
		assert_lt(absf(_in_pane(point, framing.panes[0]).x), PartyFraming.FIT_LIMIT)


func test_the_camera_zooms_out_before_splitting() -> void:
	_hold(_pair(Vector3(40.0, 0.0, 0.0)), 2.0)
	assert_eq(framing.mode, PartyFraming.Mode.SINGLE)
	assert_gt(framing.panes[0].distance, 30.0)
	assert_lte(framing.panes[0].distance, framing.max_distance)


func test_too_far_apart_splits_seamlessly_then_turns_vertical() -> void:
	var points: Array[Vector3] = _pair(Vector3(16.0, 0.0, 16.0))  # Diagonal on screen.
	_hold(points, 2.0)
	assert_eq(framing.mode, PartyFraming.Mode.SINGLE)
	var single: PartyFraming.Pane = framing.panes[0]
	var focus: Vector3 = single.focus
	points = _pair(Vector3(48.0, 0.0, 48.0))
	_hold(points, 0.2)
	assert_eq(framing.mode, PartyFraming.Mode.TURNING)
	assert_eq(framing.panes.size(), 2)
	# Moments into the split, the cut still follows the players' line on screen...
	assert_lt(absf(framing.divider_normal.x), 0.99, "not vertical yet")
	assert_gt(framing.split, 0.0)
	_hold(points, PartyFraming.TURN_TIME + 1.0)
	assert_eq(framing.split, 1.0)
	assert_almost_eq(absf(framing.divider_normal.x), 1.0, 0.001, "then the split is vertical")
	assert_almost_eq(framing.divider_point.x, ASPECT * 0.5, 0.001, "down the middle")
	var left: PartyFraming.Pane = framing.panes[0]
	var right: PartyFraming.Pane = framing.panes[1]
	assert_almost_eq(_in_pane(points[left.ids[0]], left).x, -0.5, 0.02, "each player centred in their half")
	assert_almost_eq(_in_pane(points[right.ids[0]], right).x, 0.5, 0.02)
	assert_almost_eq(_in_pane(points[left.ids[0]], left).y, 0.0, 0.02)
	assert_ne(focus, left.focus)


func test_the_split_starts_as_two_copies_of_the_single_view() -> void:
	_hold(_pair(Vector3(0.0, 0.0, 16.0)), 2.0)
	var before: PartyFraming.Pane = framing.panes[0]
	var focus: Vector3 = before.focus
	var distance: float = before.distance
	# One frame past the threshold.
	framing.update([0, 1], _pair(Vector3(0.0, 0.0, 60.0)), ASPECT, 0.0)
	assert_eq(framing.mode, PartyFraming.Mode.TURNING)
	assert_eq(framing.split, 0.0)
	for pane: PartyFraming.Pane in framing.panes:
		assert_almost_eq(pane.distance, distance, 0.001, "both panes are the single view")
		assert_lt(pane.focus.distance_to(focus), 0.001)
	assert_gt(absf(framing.divider_normal.y), 0.99, "players one above the other: the cut starts horizontal")


func test_players_coming_back_together_merge_the_panes() -> void:
	_hold(_pair(Vector3(60.0, 0.0, 0.0)), 2.0)
	assert_eq(framing.mode, PartyFraming.Mode.TURNING)
	_hold(_pair(Vector3(10.0, 0.0, 0.0)), 0.1)
	assert_eq(framing.mode, PartyFraming.Mode.TURNING, "merging takes a moment")
	_hold(_pair(Vector3(10.0, 0.0, 0.0)), 2.0)
	assert_eq(framing.mode, PartyFraming.Mode.SINGLE)
	assert_eq(framing.panes.size(), 1)


func test_hovering_at_the_threshold_doesnt_flicker() -> void:
	# Find a gap that splits, then step back to one between the two thresholds.
	_hold(_pair(Vector3(60.0, 0.0, 0.0)), 2.0)
	var gap: float = 60.0
	while gap > 0.0:
		var points: Array[Vector3] = _pair(Vector3(gap, 0.0, 0.0))
		var centre: Vector3 = Vector3.ZERO
		if framing.fits(points, centre, framing.max_distance, ASPECT, PartyFraming.MERGE_AT * 1.1):
			break
		gap -= 0.5
	_hold(_pair(Vector3(gap, 0.0, 0.0)), 2.0)
	assert_eq(framing.mode, PartyFraming.Mode.TURNING, "between the thresholds the split holds")


func test_a_pair_and_a_straggler_make_two_panes() -> void:
	var points: Array[Vector3] = [Vector3(0.0, 0.0, 0.0), Vector3(3.0, 0.0, 0.0), Vector3(70.0, 0.0, 0.0)]
	_hold(points, 2.0)
	assert_eq(framing.mode, PartyFraming.Mode.TURNING)
	assert_eq(_pane_of(0), _pane_of(1), "the two together share a pane")
	assert_ne(_pane_of(0), _pane_of(2))
	assert_eq(framing.panes[0].ids, [0, 1], "on the left, where they are")


func test_three_apart_get_a_half_and_two_quarters() -> void:
	var points: Array[Vector3] = [Vector3(-60.0, 0.0, 0.0), Vector3(60.0, 0.0, -40.0), Vector3(60.0, 0.0, 40.0)]
	_hold(points, 3.0)
	assert_eq(framing.mode, PartyFraming.Mode.LAYOUT)
	assert_eq(framing.panes.size(), 3)
	assert_eq(framing.panes[0].ids, [0], "the left player takes the tall half")
	assert_true(framing.panes[0].rect.is_equal_approx(Rect2(0.0, 0.0, 0.5, 1.0)) or framing.panes[0].rect.position.distance_to(Vector2.ZERO) < 0.01)
	assert_eq(framing.panes[1].ids, [1], "the one further up the screen on top")
	assert_almost_eq(framing.panes[1].rect.size.y, 0.5, 0.01)
	assert_almost_eq(framing.panes[2].rect.position.y, 0.5, 0.01)
	for pane: PartyFraming.Pane in framing.panes:
		var ndc: Vector2 = _in_pane(points[pane.ids[0]], pane)
		assert_lt(ndc.length(), 0.05, "each centred in its pane")


func test_four_apart_get_quarters_and_come_back_to_one() -> void:
	var points: Array[Vector3] = [Vector3(-60.0, 0.0, -40.0), Vector3(60.0, 0.0, -40.0), Vector3(-60.0, 0.0, 40.0), Vector3(60.0, 0.0, 40.0)]
	_hold(points, 3.0)
	assert_eq(framing.mode, PartyFraming.Mode.LAYOUT)
	assert_eq(framing.panes.size(), 4)
	for pane: PartyFraming.Pane in framing.panes:
		assert_almost_eq(pane.rect.size.x, 0.5, 0.01)
		assert_almost_eq(pane.rect.size.y, 0.5, 0.01)
	assert_eq(framing.panes[0].ids, [0], "top left is the one up and left")
	var together: Array[Vector3] = [Vector3(-2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), Vector3(0.0, 0.0, 2.0), Vector3(0.0, 0.0, -2.0)]
	_hold(together, 4.0)
	assert_eq(framing.mode, PartyFraming.Mode.SINGLE, "via halves and the turning split")
	assert_eq(framing.panes[0].ids.size(), 4)


func test_a_lone_player_never_splits() -> void:
	var points: Array[Vector3] = [Vector3(500.0, 0.0, -300.0)]
	_hold(points, 1.0)
	assert_eq(framing.mode, PartyFraming.Mode.SINGLE)
	assert_lt(_in_pane(points[0], framing.panes[0]).length(), 0.01)


func test_with_nobody_to_frame_one_view_stays() -> void:
	var none: Array[Vector3] = []
	_hold(none, 0.1)
	assert_eq(framing.panes.size(), 1, "the world still shows before anyone joins")
	assert_eq(framing.panes[0].distance, framing.min_distance)
	_hold(_pair(Vector3(60.0, 0.0, 0.0)), 2.0)
	_hold(none, 0.1)
	assert_eq(framing.mode, PartyFraming.Mode.SINGLE)
	assert_eq(framing.panes.size(), 1)
