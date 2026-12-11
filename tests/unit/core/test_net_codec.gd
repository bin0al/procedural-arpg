extends GutTest
## NetCodec: compact encodings for replicated state (E3).


func _round_trip(write: Callable, read: Callable) -> Variant:
	var buffer: StreamPeerBuffer = StreamPeerBuffer.new()
	write.call(buffer)
	buffer.seek(0)
	return read.call(buffer)


func test_coords_keep_4_mm_over_32_km() -> void:
	for value: float in [0.0, 1.2345, -7.777, 1000.5, -32000.0, 32000.0]:
		var back: float = _round_trip(
				func(out: StreamPeerBuffer) -> void: NetCodec.put_coord(out, value),
				func(data: StreamPeerBuffer) -> float: return NetCodec.get_coord(data))
		assert_almost_eq(back, value, 0.5 / NetCodec.POSITION_SCALE, str(value))
	var buffer: StreamPeerBuffer = StreamPeerBuffer.new()
	NetCodec.put_coord(buffer, 1.0)
	assert_eq(buffer.get_size(), 3)


func test_coords_clamp_past_the_range() -> void:
	var back: float = _round_trip(
			func(out: StreamPeerBuffer) -> void: NetCodec.put_coord(out, -1.0e9),
			func(data: StreamPeerBuffer) -> float: return NetCodec.get_coord(data))
	assert_lt(back, -32000.0)


func test_directions_keep_their_yaw() -> void:
	for degrees: float in [0.0, 45.0, 179.9, -90.0, -179.9, 270.0]:
		var direction: Vector3 = Vector3(sin(deg_to_rad(degrees)), 0.0, cos(deg_to_rad(degrees)))
		var back: Vector3 = _round_trip(
				func(out: StreamPeerBuffer) -> void: NetCodec.put_direction(out, direction),
				func(data: StreamPeerBuffer) -> Vector3: return NetCodec.get_direction(data))
		assert_lt(back.angle_to(direction), deg_to_rad(0.01), str(degrees))


func test_halves_keep_three_digits_and_clamp() -> void:
	var back: float = _round_trip(
			func(out: StreamPeerBuffer) -> void: NetCodec.put_half(out, 0.4567),
			func(data: StreamPeerBuffer) -> float: return NetCodec.get_half(data))
	assert_almost_eq(back, 0.4567, 0.001)
	var huge: float = _round_trip(
			func(out: StreamPeerBuffer) -> void: NetCodec.put_half(out, 1.0e9),
			func(data: StreamPeerBuffer) -> float: return NetCodec.get_half(data))
	assert_eq(huge, NetCodec.HALF_MAX, "finite")
