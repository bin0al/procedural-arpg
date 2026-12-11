class_name ReplicaMotion
extends RefCounted
## The last few replicated positions and facings of one entity, by host tick, so a
## client can show it smoothly between snapshots (GameSession interpolates a few ticks
## behind the newest one). Never extrapolates: past the newest sample it holds there.

const CAPACITY: int = 8

## Result of the last sample().
var position: Vector3 = Vector3.ZERO
var facing: Vector3 = Vector3.FORWARD

var _ticks: PackedInt64Array = PackedInt64Array()
var _positions: PackedVector3Array = PackedVector3Array()
var _angles: PackedFloat64Array = PackedFloat64Array()


## Samples must arrive in tick order; older or repeated ticks are ignored.
func push(tick: int, at: Vector3, facing_direction: Vector3) -> void:
	if not _ticks.is_empty() and tick <= _ticks[_ticks.size() - 1]:
		return
	_ticks.append(tick)
	_positions.append(at)
	_angles.append(atan2(facing_direction.x, facing_direction.z))
	if _ticks.size() > CAPACITY:
		_ticks.remove_at(0)
		_positions.remove_at(0)
		_angles.remove_at(0)


## Repeats the newest sample at `at_tick`, if that is later. The host leaves entities
## that haven't changed out of snapshots, so one that reappears stood still until then.
func hold_until(at_tick: int) -> void:
	if _ticks.is_empty() or at_tick <= _ticks[_ticks.size() - 1]:
		return
	var angle: float = _angles[_angles.size() - 1]
	push(at_tick, _positions[_positions.size() - 1], Vector3(sin(angle), 0.0, cos(angle)))


func is_empty() -> bool:
	return _ticks.is_empty()


## Sets position and facing for `at_tick`, a fractional host tick.
func sample(at_tick: float) -> void:
	if _ticks.is_empty():
		return
	var last: int = _ticks.size() - 1
	var index: int = 0
	if at_tick >= float(_ticks[last]):
		index = last
	else:
		while index < last and float(_ticks[index + 1]) <= at_tick:
			index += 1
	if index == last or at_tick <= float(_ticks[index]):
		_apply(index, index, 0.0)
		return
	var span: float = float(_ticks[index + 1] - _ticks[index])
	_apply(index, index + 1, (at_tick - float(_ticks[index])) / span)


func _apply(from: int, to: int, weight: float) -> void:
	position = _positions[from].lerp(_positions[to], weight)
	var angle: float = lerp_angle(_angles[from], _angles[to], weight)
	facing = Vector3(sin(angle), 0.0, cos(angle))
