class_name ActionTimeline
extends RefCounted
## Phase machine for one action at a time: wind-up, active, hit-stop (only after a hit),
## recovery, then idle. Pure state: the owner runs the action's effect through the
## callbacks given to advance(), so this is testable without a scene.

enum Phase { IDLE, WIND_UP, ACTIVE, HIT_STOP, RECOVERY }

## Absorbs float error from summing fixed steps (0.3 s is 18 steps of 1/60 s).
const EPSILON: float = 0.000001

var phase: Phase = Phase.IDLE
var spec: ActionSpec = null
## Seconds spent in the current phase.
var elapsed: float = 0.0
## Targets hit as the active phase ended.
var hits: int = 0
## How fast the action runs, from attack speed (Q37): 1.25 takes 80% of the time. The
## wind-up also runs at wind_up_rate; hit-stop always runs at 1. `elapsed` counts in
## the spec's own seconds, so clients show progress without knowing either rate.
var rate: float = 1.0
var wind_up_rate: float = 1.0


func is_idle() -> bool:
	return phase == Phase.IDLE


## With skip_wind_up the action goes straight to its active phase: the button was held
## through the previous action's recovery, which stood in for the wind-up.
func start(action: ActionSpec, skip_wind_up: bool = false) -> void:
	spec = action
	phase = Phase.WIND_UP
	elapsed = action.wind_up if skip_wind_up else 0.0
	hits = 0
	rate = 1.0
	wind_up_rate = 1.0


func cancel() -> void:
	phase = Phase.IDLE
	spec = null
	elapsed = 0.0


func phase_length() -> float:
	match phase:
		Phase.WIND_UP:
			return spec.wind_up
		Phase.ACTIVE:
			return spec.active
		Phase.HIT_STOP:
			return spec.hit_stop
		Phase.RECOVERY:
			return spec.recovery
	return 0.0


## 0..1 through the current phase.
func progress() -> float:
	var length: float = phase_length()
	return 1.0 if length <= 0.0 else clampf(elapsed / length, 0.0, 1.0)


## Advances by dt. on_begin() runs as the active phase starts; on_release() -> int runs
## as it ends and returns how many targets were hit. Returns the unused time if the
## action finished during this step (>= 0), otherwise -1.
func advance(dt: float, on_begin: Callable, on_release: Callable) -> float:
	if phase == Phase.IDLE:
		return -1.0
	var remaining: float = dt
	while phase != Phase.IDLE:
		var length: float = phase_length()
		var speed: float = _phase_rate()
		if elapsed + remaining * speed < length - EPSILON:
			elapsed += remaining * speed
			return -1.0
		remaining = maxf(remaining - (length - elapsed) / speed, 0.0)
		elapsed = 0.0
		_finish_phase(on_begin, on_release)
	return remaining


func _phase_rate() -> float:
	match phase:
		Phase.HIT_STOP:
			return 1.0
		Phase.WIND_UP:
			return maxf(rate * wind_up_rate, 0.001)
	return maxf(rate, 0.001)


func _finish_phase(on_begin: Callable, on_release: Callable) -> void:
	match phase:
		Phase.WIND_UP:
			phase = Phase.ACTIVE
			on_begin.call()
		Phase.ACTIVE:
			var landed: int = on_release.call()
			if phase != Phase.ACTIVE:
				return  # The callback cancelled the action.
			hits = landed
			phase = Phase.HIT_STOP if hits > 0 and spec.hit_stop > 0.0 else Phase.RECOVERY
		Phase.HIT_STOP:
			phase = Phase.RECOVERY
		Phase.RECOVERY:
			phase = Phase.IDLE
			spec = null
