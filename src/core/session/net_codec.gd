class_name NetCodec
extends RefCounted
## Compact encodings for replicated state (E3). Snapshots go out 30 times a second to
## every client, so each field gets only the precision presentation and prediction need:
## positions to 1/256 m in 3 bytes (±32 km), angles in 2 bytes, speeds and timers as
## half floats (2 bytes, 3 significant digits).

const POSITION_SCALE: float = 256.0
const POSITION_LIMIT: int = 0x7FFFFF
const ANGLE_STEPS: int = 65536
const HALF_MAX: float = 65504.0


## A world coordinate, as a 24-bit signed fixed-point number.
static func put_coord(out: StreamPeerBuffer, value: float) -> void:
	var fixed: int = clampi(roundi(value * POSITION_SCALE), -POSITION_LIMIT, POSITION_LIMIT) & 0xFFFFFF
	out.put_u8(fixed & 0xFF)
	out.put_u16(fixed >> 8)


static func get_coord(data: StreamPeerBuffer) -> float:
	var fixed: int = data.get_u8() | (data.get_u16() << 8)
	if fixed & 0x800000:
		fixed -= 0x1000000
	return float(fixed) / POSITION_SCALE


## A yaw angle in radians.
static func put_angle(out: StreamPeerBuffer, angle: float) -> void:
	out.put_u16(posmod(roundi(angle / TAU * ANGLE_STEPS), ANGLE_STEPS))


static func get_angle(data: StreamPeerBuffer) -> float:
	return float(data.get_u16()) / ANGLE_STEPS * TAU


## A horizontal direction, as its yaw.
static func put_direction(out: StreamPeerBuffer, direction: Vector3) -> void:
	put_angle(out, atan2(direction.x, direction.z))


static func get_direction(data: StreamPeerBuffer) -> Vector3:
	var angle: float = get_angle(data)
	return Vector3(sin(angle), 0.0, cos(angle))


## A speed, amount or timer.
static func put_half(out: StreamPeerBuffer, value: float) -> void:
	out.put_half(clampf(value, -HALF_MAX, HALF_MAX))


static func get_half(data: StreamPeerBuffer) -> float:
	return data.get_half()
