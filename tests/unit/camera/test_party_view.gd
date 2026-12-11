extends GutTest
## PartyView: pointer rays go through the pane that shows the player, in single view and
## once split.

var view: PartyView


func before_each() -> void:
	view = PartyView.new()
	add_child_autofree(view)


func _player(at: Vector3, id: int) -> Node3D:
	var player: Node3D = Node3D.new()
	add_child_autofree(player)
	player.global_position = at
	view.add_local(player, id)
	return player


func _ground_hit(ray: PackedVector3Array) -> Vector3:
	assert_eq(ray.size(), 2, "the player is in a pane")
	if ray.size() != 2:
		return Vector3.INF
	return Plane(Vector3.UP, 0.0).intersects_ray(ray[0], ray[1]) as Vector3


func _screen() -> Vector2:
	return view.get_viewport().get_visible_rect().size


func test_the_middle_of_a_single_view_is_the_player() -> void:
	var player: Node3D = _player(Vector3(5.0, 0.0, 3.0), 0)
	view._process(0.016)
	var hit: Vector3 = _ground_hit(view.ray_for(player, _screen() * 0.5))
	assert_lt(hit.distance_to(player.global_position), 0.05)


func test_once_split_each_half_aims_for_its_own_player() -> void:
	var left: Node3D = _player(Vector3(-40.0, 0.0, 0.0), 0)
	var right: Node3D = _player(Vector3(40.0, 0.0, 0.0), 1)
	for i: int in 90:
		view._process(1.0 / 30.0)
	assert_eq(view.framing.mode, PartyFraming.Mode.TURNING)
	var size: Vector2 = _screen()
	var hit: Vector3 = _ground_hit(view.ray_for(left, Vector2(size.x * 0.25, size.y * 0.5)))
	assert_lt(hit.distance_to(left.global_position), 0.05, "left player at the middle of the left half")
	hit = _ground_hit(view.ray_for(right, Vector2(size.x * 0.75, size.y * 0.5)))
	assert_lt(hit.distance_to(right.global_position), 0.05)


func test_layout_panes_aim_through_their_own_rect() -> void:
	var players: Array[Node3D] = [
		_player(Vector3(-60.0, 0.0, -40.0), 0), _player(Vector3(60.0, 0.0, -40.0), 1),
		_player(Vector3(-60.0, 0.0, 40.0), 2), _player(Vector3(60.0, 0.0, 40.0), 3),
	]
	for i: int in 120:
		view._process(1.0 / 30.0)
	assert_eq(view.framing.mode, PartyFraming.Mode.LAYOUT)
	var size: Vector2 = _screen()
	var centres: Array[Vector2] = [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]
	for i: int in players.size():
		var hit: Vector3 = _ground_hit(view.ray_for(players[i], centres[i] * size))
		assert_lt(hit.distance_to(players[i].global_position), 0.05, "player %d at the middle of their quarter" % i)


func test_a_player_nobody_frames_has_no_ray() -> void:
	var stranger: Node3D = Node3D.new()
	add_child_autofree(stranger)
	_player(Vector3.ZERO, 0)
	view._process(0.016)
	assert_eq(view.ray_for(stranger, Vector2.ZERO).size(), 0)


func _other(at: Vector3) -> Node3D:
	var other: Node3D = Node3D.new()
	add_child_autofree(other)
	other.global_position = at
	view.add_other(other, Color.MAGENTA)
	return other


func test_an_other_player_on_screen_gets_no_arrow() -> void:
	_player(Vector3.ZERO, 0)
	_other(Vector3(4.0, 0.0, 0.0))
	view._process(0.016)
	assert_eq(view.arrows().size(), 0)


func test_an_other_player_off_screen_gets_an_arrow_at_the_edge_pointing_their_way() -> void:
	_player(Vector3.ZERO, 0)
	_other(Vector3(200.0, 0.0, 0.0))
	view._process(0.016)
	var arrows: Array[PartyView.Arrow] = view.arrows()
	assert_eq(arrows.size(), 1)
	var size: Vector2 = _screen()
	assert_almost_eq(arrows[0].direction.x, 1.0, 0.01, "to the right")
	assert_almost_eq(arrows[0].tip.x, size.x - PartyView.ARROW_MARGIN, 1.0, "at the right edge")
	assert_eq(arrows[0].color, Color.MAGENTA)


func test_far_behind_the_camera_still_points_down() -> void:
	_player(Vector3.ZERO, 0)
	_other(Vector3(0.0, 0.0, 400.0))  # Far "below" the screen: behind the camera plane.
	view._process(0.016)
	var arrows: Array[PartyView.Arrow] = view.arrows()
	assert_eq(arrows.size(), 1)
	assert_gt(arrows[0].direction.y, 0.99, "down the screen")
	assert_almost_eq(arrows[0].tip.y, _screen().y - PartyView.ARROW_MARGIN, 1.0)


func test_each_split_pane_gets_its_own_arrow_inside_its_side() -> void:
	_player(Vector3(-40.0, 0.0, 0.0), 0)
	_player(Vector3(40.0, 0.0, 0.0), 1)
	_other(Vector3(0.0, 0.0, -300.0))
	for i: int in 90:
		view._process(1.0 / 30.0)
	var arrows: Array[PartyView.Arrow] = view.arrows()
	assert_eq(arrows.size(), 2)
	var middle: float = _screen().x * 0.5
	for arrow: PartyView.Arrow in arrows:
		assert_lt(arrow.direction.y, -0.9, "up the screen")
		if arrow.pane == 0:
			assert_lt(arrow.tip.x, middle)
		else:
			assert_gt(arrow.tip.x, middle)
