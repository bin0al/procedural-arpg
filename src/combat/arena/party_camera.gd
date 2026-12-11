class_name PartyCamera
extends Camera3D
## Fixed 3/4 top-down camera framing every local player (docs/systems/combat.md,
## Camera). Zooms out as players spread, up to a limit. The split screen past that
## limit, and edge arrows for other machines' players (Q16), come later.

## Closer to straight down than a classic 3/4 view, so rooms read the same whichever
## way they're placed.
@export_range(30.0, 85.0, 1.0, "suffix:°") var pitch_degrees: float = 68.0
## About 31 m across at 16:9 with a 40° vertical field of view, for awareness of
## approaching groups.
@export var min_distance: float = 24.0
@export var max_distance: float = 38.0
## Extra distance per metre of spread between players.
@export var spread_zoom: float = 0.6
@export var follow_rate: float = 6.0

var targets: Array[Node3D] = []

var _focus: Vector3 = Vector3.ZERO
var _distance: float = 24.0


func _ready() -> void:
	fov = 40.0
	_distance = min_distance
	_apply()


func _process(delta: float) -> void:
	var centre: Vector3 = Vector3.ZERO
	var count: int = 0
	for target: Node3D in targets:
		if is_instance_valid(target):
			centre += target.global_position
			count += 1
	if count > 0:
		centre /= float(count)
		var spread: float = 0.0
		for target: Node3D in targets:
			if is_instance_valid(target):
				spread = maxf(spread, target.global_position.distance_to(centre))
		var blend: float = clampf(follow_rate * delta, 0.0, 1.0)
		_focus = _focus.lerp(centre, blend)
		_distance = lerpf(_distance, clampf(min_distance + spread * spread_zoom, min_distance, max_distance), blend)
	_apply()


func _apply() -> void:
	var pitch: float = deg_to_rad(pitch_degrees)
	position = _focus + Vector3(0.0, sin(pitch), cos(pitch)) * _distance
	basis = Basis.looking_at(_focus - position, Vector3.UP)
